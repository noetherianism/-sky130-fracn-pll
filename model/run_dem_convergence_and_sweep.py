#!/usr/bin/env python3
"""
Stage 2 (Steps 5 & 6):
  Step 5: FFT Convergence Study (N_FFT = 32768, 65536, 131072, 262144),
          Hann window normalization check, and MASH-LFSR relative initial phase sweep
          for static, mod-8 barrel, 5-bit LFSR, and 15-bit LFSR.
  Step 6: 200-Chip Multi-Channel Statistical Spur Sweep (TT 8:1)
          Comparing static, mod-8 barrel, 5-bit LFSR (and 15-bit LFSR reference)
          on identical Pelgrom mismatch samples (sigma = 3.89% from 200-run BSIM4 MC)
          with realistic V_ctrl-dependent TT systematic offset from Step 1 DC compliance sweep.
          Channels: K = 1/256, 3/256, 7/256, 32/256, 85/256, 127/256.
          Two separate bands reported:
            (a) In-band:          10 kHz -- 422 kHz (within 8:1 loop bandwidth)
            (b) Full sub-ref:     10 kHz -- 12.5 MHz
"""
import ctypes
import json
import math
import os
import random
import subprocess
import tempfile

OUT_DIR = "sim/journal/results"
os.makedirs(OUT_DIR, exist_ok=True)

# ----------------------------------------------------------------------------
# Compile tiny C radix-2 real-input Hann-FFT + dual-band peak extractor
# ----------------------------------------------------------------------------
C_SRC = r"""
#include <math.h>
#include <stdlib.h>

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

static void fft_radix2(double *re, double *im, int n) {
    int j = 0;
    for (int i = 1; i < n; i++) {
        int bit = n >> 1;
        while (j & bit) { j ^= bit; bit >>= 1; }
        j ^= bit;
        if (i < j) {
            double tr = re[i]; re[i] = re[j]; re[j] = tr;
            double ti = im[i]; im[i] = im[j]; im[j] = ti;
        }
    }
    for (int len = 2; len <= n; len <<= 1) {
        double ang = -2.0 * M_PI / (double)len;
        double wlen_r = cos(ang), wlen_i = sin(ang);
        int half = len >> 1;
        for (int i = 0; i < n; i += len) {
            double wr = 1.0, wi = 0.0;
            for (int k = 0; k < half; k++) {
                double ur = re[i + k], ui = im[i + k];
                double vr = re[i + k + half] * wr - im[i + k + half] * wi;
                double vi = re[i + k + half] * wi + im[i + k + half] * wr;
                re[i + k]        = ur + vr;
                im[i + k]        = ui + vi;
                re[i + k + half] = ur - vr;
                im[i + k + half] = ui - vi;
                double nwr = wr * wlen_r - wi * wlen_i;
                wi = wr * wlen_i + wi * wlen_r;
                wr = nwr;
            }
        }
    }
}

/*
 * Computes single-sideband discrete spur peaks in TWO bands:
 *   Band 1 (in-band):      [k_lo, k_inband_hi]
 *   Band 2 (full sub-ref): [k_lo, k_subref_hi]
 * Also computes folded RMS jitter over [k_lo, k_subref_hi].
 * out[0]=inband_peak_dbc, out[1]=inband_peak_hz,
 * out[2]=subref_peak_dbc, out[3]=subref_peak_hz,
 * out[4]=folded_jit_ps
 */
void eval_chip_spectrum(
    int n,
    const int *idx_seq,
    const double *dt_seq,
    const double *iup_b,
    const double *idn_b,
    const double *win,
    double w_sum,
    double w_sq,
    const double *H_arr,
    double i_nom,
    double f_ref,
    double f0,
    double t_rst,
    int k_lo,
    int k_inband_hi,
    int k_subref_hi,
    double *out,
    double *re_buf,
    double *im_buf
) {
    double q_scale = 2.0 * M_PI / (i_nom / f_ref);
    double sum = 0.0;
    for (int i = 0; i < n; i++) {
        int k = idx_seq[i];
        double dt = dt_seq[i];
        double iu = iup_b[k];
        double idn = idn_b[k];
        double dp = dt > 0.0 ? dt : 0.0;
        double dn = dt < 0.0 ? -dt : 0.0;
        double q_act = iu * (t_rst + dp) - idn * (t_rst + dn);
        double q_id  = i_nom * dt;
        double ph = q_scale * (q_act - q_id);
        re_buf[i] = ph;
        sum += ph;
    }
    double mean = sum / (double)n;
    for (int i = 0; i < n; i++) {
        re_buf[i] = (re_buf[i] - mean) * win[i];
        im_buf[i] = 0.0;
    }
    fft_radix2(re_buf, im_buf, n);

    double df = f_ref / (double)n;
    double pk_in = -400.0, fk_in = 0.0;
    double pk_sub = -400.0, fk_sub = 0.0;
    double jit_int = 0.0;
    double inv_wsum = 1.0 / w_sum;
    double inv_fwsq = 1.0 / (f_ref * w_sq);

    for (int k = k_lo; k <= k_subref_hi; k++) {
        double mag = hypot(re_buf[k], im_buf[k]);
        double h = H_arr[k];
        double amp = mag * inv_wsum * h;
        double dbc = 20.0 * log10(amp > 1e-15 ? amp : 1e-15);
        if (k <= k_inband_hi && dbc > pk_in) {
            pk_in = dbc;
            fk_in = k * df;
        }
        if (dbc > pk_sub) {
            pk_sub = dbc;
            fk_sub = k * df;
        }
        double mh = mag * h;
        jit_int += (mh * mh) * inv_fwsq * df;
    }
    out[0] = pk_in;
    out[1] = fk_in;
    out[2] = pk_sub;
    out[3] = fk_sub;
    out[4] = sqrt(2.0 * jit_int) / (2.0 * M_PI * f0) * 1e12;
}
"""

so_path = "/tmp/libfft_dem.so"
c_path = "/tmp/libfft_dem.c"
with open(c_path, "w") as f:
    f.write(C_SRC)
subprocess.run(["gcc", "-O3", "-shared", "-fPIC", c_path, "-o", so_path, "-lm"], check=True)
lib = ctypes.CDLL(so_path)
lib.eval_chip_spectrum.argtypes = [
    ctypes.c_int,
    ctypes.POINTER(ctypes.c_int),
    ctypes.POINTER(ctypes.c_double),
    ctypes.POINTER(ctypes.c_double),
    ctypes.POINTER(ctypes.c_double),
    ctypes.POINTER(ctypes.c_double),
    ctypes.c_double,
    ctypes.c_double,
    ctypes.POINTER(ctypes.c_double),
    ctypes.c_double,
    ctypes.c_double,
    ctypes.c_double,
    ctypes.c_double,
    ctypes.c_int,
    ctypes.c_int,
    ctypes.c_int,
    ctypes.POINTER(ctypes.c_double),
    ctypes.POINTER(ctypes.c_double),
    ctypes.POINTER(ctypes.c_double),
]

# ----------------------------------------------------------------------------
# Load calibrated SKY130 PEX parameters + Step 1 CP DC Compliance curve
# ----------------------------------------------------------------------------
pvt = json.load(open(f"{OUT_DIR}/pvt_rc_rev3.json"))
mc  = json.load(open(f"{OUT_DIR}/mc_cp_dem_200runs.json"))
cp_comp = json.load(open(f"{OUT_DIR}/cp_dc_compliance_rc.json"))

FREF      = 25.0e6
T_RST     = 260e-12
KV_TT     = pvt["vco_pvt_rc"]["TT_27C_1p80V"]["kvco_400_mhz_v"] * 1e6
I8_TT     = 0.5 * (pvt["cp_pvt_rc"]["TT_27C_1p80V"]["iup_8_uA"] + pvt["cp_pvt_rc"]["TT_27C_1p80V"]["idn_8_uA"]) * 1e-6
SIG_SLICE = mc["mis_pct"]["8to1_static"][1] / 100.0  # 0.03888
SYS_TT_400 = pvt["cp_pvt_rc"]["TT_27C_1p80V"]["mis_8_pct"] / 100.0  # +0.007374
F_BW_8TO1 = 422.0e3

def interp_xy(xs, ys, xq):
    if xq <= xs[0]: return ys[0]
    if xq >= xs[-1]: return ys[-1]
    for i in range(len(xs) - 1):
        if xs[i] <= xq <= xs[i + 1]:
            t = (xq - xs[i]) / (xs[i + 1] - xs[i])
            return ys[i] + t * (ys[i + 1] - ys[i])
    return ys[-1]

# Map channel frequency -> TT Vctrl -> TT signed systematic mismatch from Step 1
vco_tt = pvt["vco_pvt_rc"]["TT_27C_1p80V"]["sweep"]
vco_vs = sorted(float(k) for k in vco_tt.keys())
vco_fs = [vco_tt[str(v)]["f_mhz"] for v in vco_vs]
cp_tt_vs  = cp_comp["corners"]["TT"]["vctrl_V"]
cp_tt_mis = cp_comp["corners"]["TT"]["mis_8_signed_pct"]

def tt_sys_offset_for_freq(f_mhz):
    vc = interp_xy(vco_fs, vco_vs, f_mhz)
    mis_pct = interp_xy(cp_tt_vs, cp_tt_mis, vc)
    return vc, mis_pct / 100.0

def Hcl_8to1(f, n_div):
    if f <= 0.0: return n_div
    s = 1j * 2.0 * math.pi * f
    C1, C2, C3, R1, R3 = 37.63e-12, 1.45e-12, 1.45e-12, 39.45e3, 15.78e3
    Zc1r1 = R1 + 1.0 / (s * C1)
    Zc2   = 1.0 / (s * C2)
    Zp1   = (Zc1r1 * Zc2) / (Zc1r1 + Zc2)
    Zc3   = 1.0 / (s * C3)
    Zrc3  = R3 + Zc3
    Ztr   = (Zp1 * Zrc3 / (Zp1 + Zrc3)) * (Zc3 / Zrc3)
    G     = (I8_TT * Ztr * KV_TT) / (s * n_div)
    return abs((n_div * G) / (1.0 + G))

def gen_mash111_dt(K_num, N_len, f0, burn_in=0):
    """Bit-exact SPICE netlist dsm_mash111_8b.spice (registered q1->Xacc2, q2->Xacc3)."""
    t_vco = 1.0 / f0
    q1, q2, q3, c2d1, c3d1, c3d2 = 1, 0, 0, 0, 0, 0
    acc = 0.0
    ep = []
    for i in range(N_len + burn_in):
        s1 = q1 + K_num; c1 = s1 >> 8
        s2 = q2 + q1;    c2 = s2 >> 8
        s3 = q3 + q2;    c3 = s3 >> 8
        dm = c1 + (c2 - c2d1) + (c3 - 2 * c3d1 + c3d2)
        q1, q2, q3 = s1 & 0xFF, s2 & 0xFF, s3 & 0xFF
        c2d1, c3d2, c3d1 = c2, c3d1, c3
        acc += (dm - K_num / 256.0)
        if i >= burn_in:
            ep.append(acc)
    mep = sum(ep) / N_len
    return [(x - mep) * t_vco for x in ep]

def gen_lfsr(B, taps, N_len, init_shift=0):
    st = [0] * B
    st[0] = 1
    for _ in range(init_shift):
        fb = 0
        for t in taps: fb ^= st[t]
        st = [fb] + st[:-1]
    out = []
    for _ in range(N_len):
        out.append(st[0] + 2 * st[1] + 4 * st[2])
        fb = 0
        for t in taps: fb ^= st[t]
        st = [fb] + st[:-1]
    return out

def make_c_arr_d(py_list):
    return (ctypes.c_double * len(py_list))(*py_list)

def make_c_arr_i(py_list):
    return (ctypes.c_int * len(py_list))(*py_list)

def prep_fft_tables(N_fft, n_div):
    win = [0.5 * (1.0 - math.cos(2.0 * math.pi * n / N_fft)) for n in range(N_fft)]
    w_sum = sum(win)
    w_sq  = sum(w * w for w in win)
    df = FREF / N_fft
    H = [Hcl_8to1(k * df, n_div) for k in range(N_fft // 2 + 1)]
    k_lo = max(1, int(math.ceil(10e3 / df)))
    k_in = min(N_fft // 2, int(math.floor(F_BW_8TO1 / df)))
    k_hi = N_fft // 2
    return (make_c_arr_d(win), w_sum, w_sq, make_c_arr_d(H), k_lo, k_in, k_hi, df)

def percentile(sorted_vals, p):
    n = len(sorted_vals)
    idx = (p / 100.0) * (n - 1)
    lo = int(math.floor(idx))
    hi = min(n - 1, lo + 1)
    frac = idx - lo
    return sorted_vals[lo] + frac * (sorted_vals[hi] - sorted_vals[lo])

# ============================================================================
# STEP 5: FFT CONVERGENCE & PHASE-ALIGNMENT STUDY
# ============================================================================
print("=== STEP 5: FFT Convergence & MASH-LFSR Phase-Alignment Study ===", flush=True)

# Same representative 1-sigma Pelgrom chip as run_lfsr_length_study.py
rng_rep = random.Random(20261215)
sig_one = SIG_SLICE / math.sqrt(2.0)
iup_rep = [I8_TT * (1.0 + 0.5 * SYS_TT_400 + rng_rep.gauss(0.0, sig_one)) for _ in range(8)]
idn_rep = [I8_TT * (1.0 - 0.5 * SYS_TT_400 + rng_rep.gauss(0.0, sig_one)) for _ in range(8)]
s0 = (iup_rep[0] - idn_rep[0]) / I8_TT
sc = SIG_SLICE / abs(s0)
iup_rep[0] = I8_TT * (1.0 + 0.5 * s0 * sc)
idn_rep[0] = I8_TT * (1.0 - 0.5 * s0 * sc)
c_iup_rep = make_c_arr_d(iup_rep)
c_idn_rep = make_c_arr_d(idn_rep)

F0_K32 = 403.125e6
N_K32  = F0_K32 / FREF

conv_results = {"record_lengths": {}, "phase_sensitivity": {}}
SCHEMES_CONV = ["static", "barrel", "lfsr_5b", "lfsr_15b"]

for N_fft in [32768, 65536, 131072, 262144]:
    c_win, w_sum, w_sq, c_H, k_lo, k_in, k_hi, df = prep_fft_tables(N_fft, N_K32)
    re_buf = (ctypes.c_double * N_fft)()
    im_buf = (ctypes.c_double * N_fft)()
    out_buf = (ctypes.c_double * 5)()

    c_dt_mash = make_c_arr_d(gen_mash111_dt(32, N_fft, F0_K32, burn_in=0))
    c_dt_zero = make_c_arr_d([0.0] * N_fft)

    seqs = {
        "static":   make_c_arr_i([0] * N_fft),
        "barrel":   make_c_arr_i([n % 8 for n in range(N_fft)]),
        "lfsr_5b":  make_c_arr_i(gen_lfsr(5,  [4, 1],   N_fft, 0)),
        "lfsr_15b": make_c_arr_i(gen_lfsr(15, [14, 13], N_fft, 0)),
    }

    row = {"df_hz": round(df, 2), "enbw_hz": round(1.5 * df, 2), "schemes": {}}
    print(f"\n  N_FFT = {N_fft} (df = {df:.2f} Hz, ENBW = {1.5*df:.2f} Hz):")
    for sc_name in SCHEMES_CONV:
        # MASH + DEM
        lib.eval_chip_spectrum(
            N_fft, seqs[sc_name], c_dt_mash, c_iup_rep, c_idn_rep,
            c_win, w_sum, w_sq, c_H, I8_TT, FREF, F0_K32, T_RST,
            k_lo, k_in, k_hi, out_buf, re_buf, im_buf
        )
        m_in, m_in_f, m_sub, m_sub_f, m_jit = [out_buf[i] for i in range(5)]

        # DEM-only (dt = 0)
        lib.eval_chip_spectrum(
            N_fft, seqs[sc_name], c_dt_zero, c_iup_rep, c_idn_rep,
            c_win, w_sum, w_sq, c_H, I8_TT, FREF, F0_K32, T_RST,
            k_lo, k_in, k_hi, out_buf, re_buf, im_buf
        )
        d_in, d_in_f, d_sub, d_sub_f, _ = [out_buf[i] for i in range(5)]

        row["schemes"][sc_name] = {
            "mash_inband_dbc": round(m_in, 2),
            "mash_inband_khz": round(m_in_f / 1e3, 2),
            "mash_subref_dbc": round(m_sub, 2),
            "mash_subref_khz": round(m_sub_f / 1e3, 2),
            "dem_only_subref_dbc": round(d_sub, 2),
            "dem_only_subref_khz": round(d_sub_f / 1e3, 2),
            "folded_jit_ps": round(m_jit, 2),
        }
        print(f"    {sc_name:<9s} | MASH in-band: {m_in:6.2f} dBc @ {m_in_f/1e3:6.1f} kHz | MASH sub-ref: {m_sub:6.2f} dBc @ {m_sub_f/1e3:7.1f} kHz | DEM-only: {d_sub:6.2f} dBc | jit: {m_jit:.2f} ps")
    conv_results["record_lengths"][str(N_fft)] = row

# Relative MASH-LFSR initial phase sweep at N_FFT = 65536 (16 distinct relative shifts)
print("\n  MASH-LFSR Relative Initial Phase Sensitivity (N_FFT = 65536, 16 phase shifts):")
N_PH = 65536
c_win, w_sum, w_sq, c_H, k_lo, k_in, k_hi, df = prep_fft_tables(N_PH, N_K32)
re_buf = (ctypes.c_double * N_PH)()
im_buf = (ctypes.c_double * N_PH)()
out_buf = (ctypes.c_double * 5)()
c_dt_mash = make_c_arr_d(gen_mash111_dt(32, N_PH, F0_K32, burn_in=0))

for sc_name in SCHEMES_CONV:
    in_vals, sub_vals = [], []
    shifts = [0, 1, 2, 3, 4, 5, 6, 7, 11, 15, 19, 23, 27, 30, 100, 500]
    for sh in shifts:
        if sc_name == "static":
            seq = [0] * N_PH
        elif sc_name == "barrel":
            seq = [(n + sh) % 8 for n in range(N_PH)]
        elif sc_name == "lfsr_5b":
            seq = gen_lfsr(5, [4, 1], N_PH, sh % 31)
        else:
            seq = gen_lfsr(15, [14, 13], N_PH, (sh * 137) % 32767)
        lib.eval_chip_spectrum(
            N_PH, make_c_arr_i(seq), c_dt_mash, c_iup_rep, c_idn_rep,
            c_win, w_sum, w_sq, c_H, I8_TT, FREF, F0_K32, T_RST,
            k_lo, k_in, k_hi, out_buf, re_buf, im_buf
        )
        in_vals.append(out_buf[0])
        sub_vals.append(out_buf[2])
    conv_results["phase_sensitivity"][sc_name] = {
        "inband_min_max_dbc": [round(min(in_vals), 2), round(max(in_vals), 2)],
        "inband_span_db": round(max(in_vals) - min(in_vals), 2),
        "subref_min_max_dbc": [round(min(sub_vals), 2), round(max(sub_vals), 2)],
        "subref_span_db": round(max(sub_vals) - min(sub_vals), 2),
    }
    print(f"    {sc_name:<9s} | in-band range: [{min(in_vals):.2f}, {max(in_vals):.2f}] (span {max(in_vals)-min(in_vals):.2f} dB) | sub-ref range: [{min(sub_vals):.2f}, {max(sub_vals):.2f}] (span {max(sub_vals)-min(sub_vals):.2f} dB)")

# ============================================================================
# STEP 6: 200-CHIP MULTI-CHANNEL STATISTICAL SPUR SWEEP (TT 8:1, N_FFT=65536)
# ============================================================================
print("\n=== STEP 6: 200-Chip Multi-Channel Statistical Spur Sweep (TT 8:1, N_FFT=65536) ===", flush=True)

N_CHIPS = 200
N_SWEEP_FFT = 65536
CHANNELS = [
    ("K=1/256",   1),    # 400.098 MHz (near integer boundary, f_frac = 97.7 kHz < f_BW)
    ("K=3/256",   3),    # 400.293 MHz (near integer boundary, f_frac = 293.0 kHz < f_BW)
    ("K=7/256",   7),    # 400.684 MHz (just outside f_BW, f_frac = 683.6 kHz)
    ("K=32/256",  32),   # 403.125 MHz (primary channel, f_frac = 3.125 MHz)
    ("K=85/256",  85),   # 408.301 MHz (non-power-of-two mid-band, f_frac = 8.301 MHz)
    ("K=127/256", 127),  # 412.402 MHz (near half-integer boundary, f_frac = 12.402 MHz)
]

# Pre-generate 200 identical random Pelgrom mismatch chips (zero-mean random fractional errors per branch,
# to which channel-exact Step-1 TT systematic offset is added!)
rng_mc = random.Random(20261216)
chips_du = [[rng_mc.gauss(0.0, sig_one) for _ in range(8)] for _ in range(N_CHIPS)]
chips_dd = [[rng_mc.gauss(0.0, sig_one) for _ in range(8)] for _ in range(N_CHIPS)]

# Pre-build rotation sequences (N_FFT = 65536)
seq_c = {
    "static":   make_c_arr_i([0] * N_SWEEP_FFT),
    "barrel":   make_c_arr_i([n % 8 for n in range(N_SWEEP_FFT)]),
    "lfsr_5b":  make_c_arr_i(gen_lfsr(5,  [4, 1],   N_SWEEP_FFT, 0)),
    "lfsr_15b": make_c_arr_i(gen_lfsr(15, [14, 13], N_SWEEP_FFT, 0)),
}
re_buf = (ctypes.c_double * N_SWEEP_FFT)()
im_buf = (ctypes.c_double * N_SWEEP_FFT)()
out_buf = (ctypes.c_double * 5)()

sweep_results = {
    "meta": {
        "n_chips": N_CHIPS,
        "n_fft": N_SWEEP_FFT,
        "df_hz": round(FREF / N_SWEEP_FFT, 2),
        "inband_hz": [10e3, F_BW_8TO1],
        "subref_hz": [10e3, 12.5e6],
        "sigma_slice_pct": round(SIG_SLICE * 100.0, 3),
        "bias_source": "Step 1 cp_dc_compliance_rc.json TT curve",
    },
    "channels": {},
    "pooled_all_channels": {},
}

pooled = {sc: {"inband": [], "subref": [], "jit": []} for sc in SCHEMES_CONV}

for ch_label, K_num in CHANNELS:
    n_div = 16.0 + K_num / 256.0
    f0 = n_div * FREF
    vc_ch, sys_ch = tt_sys_offset_for_freq(f0 / 1e6)
    c_win, w_sum, w_sq, c_H, k_lo, k_in, k_hi, df = prep_fft_tables(N_SWEEP_FFT, n_div)
    c_dt = make_c_arr_d(gen_mash111_dt(K_num, N_SWEEP_FFT, f0, burn_in=0))

    ch_data = {sc: {"inband": [], "inband_khz": [], "subref": [], "subref_khz": [], "jit": []} for sc in SCHEMES_CONV}

    for ci in range(N_CHIPS):
        iu = [I8_TT * (1.0 + 0.5 * sys_ch + chips_du[ci][b]) for b in range(8)]
        idn = [I8_TT * (1.0 - 0.5 * sys_ch + chips_dd[ci][b]) for b in range(8)]
        c_iu = make_c_arr_d(iu)
        c_id = make_c_arr_d(idn)
        for sc in SCHEMES_CONV:
            lib.eval_chip_spectrum(
                N_SWEEP_FFT, seq_c[sc], c_dt, c_iu, c_id,
                c_win, w_sum, w_sq, c_H, I8_TT, FREF, f0, T_RST,
                k_lo, k_in, k_hi, out_buf, re_buf, im_buf
            )
            ch_data[sc]["inband"].append(out_buf[0])
            ch_data[sc]["inband_khz"].append(out_buf[1] / 1e3)
            ch_data[sc]["subref"].append(out_buf[2])
            ch_data[sc]["subref_khz"].append(out_buf[3] / 1e3)
            ch_data[sc]["jit"].append(out_buf[4])
            pooled[sc]["inband"].append(out_buf[0])
            pooled[sc]["subref"].append(out_buf[2])
            pooled[sc]["jit"].append(out_buf[4])

    # Summarize channel statistics
    ch_summary = {
        "K_num": K_num,
        "f0_mhz": round(f0 / 1e6, 3),
        "f_frac_khz": round((K_num / 256.0) * FREF / 1e3, 2),
        "vctrl_tt_V": round(vc_ch, 4),
        "sys_offset_pct": round(sys_ch * 100.0, 3),
        "schemes": {},
        "win_rates_pct": {},
    }
    print(f"\n--- {ch_label} (f0={f0/1e6:.3f} MHz, f_frac={(K_num/256)*25e3:.1f} kHz, Vctrl={vc_ch:.3f}V, sys={sys_ch*100:+.2f}%) ---")
    for sc in SCHEMES_CONV:
        in_s  = sorted(ch_data[sc]["inband"])
        sub_s = sorted(ch_data[sc]["subref"])
        jit_s = sorted(ch_data[sc]["jit"])
        # Modal dominant frequency (rounded to 0.5 kHz) for sub-ref & in-band
        def modal_khz(arr):
            bins = {}
            for x in arr:
                k = round(x * 2.0) / 2.0
                bins[k] = bins.get(k, 0) + 1
            return max(bins.items(), key=lambda kv: kv[1])[0]

        ch_summary["schemes"][sc] = {
            "inband_median_dbc": round(percentile(in_s, 50), 2),
            "inband_p95_dbc":    round(percentile(in_s, 95), 2),
            "inband_max_dbc":    round(in_s[-1], 2),
            "inband_mode_khz":   modal_khz(ch_data[sc]["inband_khz"]),
            "subref_median_dbc": round(percentile(sub_s, 50), 2),
            "subref_p95_dbc":    round(percentile(sub_s, 95), 2),
            "subref_max_dbc":    round(sub_s[-1], 2),
            "subref_mode_khz":   modal_khz(ch_data[sc]["subref_khz"]),
            "jit_median_ps":     round(percentile(jit_s, 50), 2),
            "jit_p95_ps":        round(percentile(jit_s, 95), 2),
        }
        s = ch_summary["schemes"][sc]
        print(f"  {sc:<9s} | IN-BAND (10-422k): med={s['inband_median_dbc']:6.2f}, p95={s['inband_p95_dbc']:6.2f} (@{s['inband_mode_khz']:5.1f}k) | SUB-REF (10k-12.5M): med={s['subref_median_dbc']:6.2f}, p95={s['subref_p95_dbc']:6.2f} (@{s['subref_mode_khz']:6.1f}k)")

    # Win rates: % of chips where scheme A has strictly lower spur than scheme B
    for band in ("inband", "subref"):
        l5 = ch_data["lfsr_5b"][band]
        st = ch_data["static"][band]
        br = ch_data["barrel"][band]
        l15 = ch_data["lfsr_15b"][band]
        w_l5_vs_st  = 100.0 * sum(1 for a, b in zip(l5, st) if a < b) / N_CHIPS
        w_l5_vs_br  = 100.0 * sum(1 for a, b in zip(l5, br) if a < b) / N_CHIPS
        w_l5_vs_both = 100.0 * sum(1 for a, b, c in zip(l5, st, br) if a < b and a < c) / N_CHIPS
        w_l15_vs_st = 100.0 * sum(1 for a, b in zip(l15, st) if a < b) / N_CHIPS
        w_br_vs_st  = 100.0 * sum(1 for a, b in zip(br, st) if a < b) / N_CHIPS
        ch_summary["win_rates_pct"][band] = {
            "lfsr5_beats_static": round(w_l5_vs_st, 1),
            "lfsr5_beats_barrel": round(w_l5_vs_br, 1),
            "lfsr5_beats_both":   round(w_l5_vs_both, 1),
            "barrel_beats_static": round(w_br_vs_st, 1),
            "lfsr15_beats_static": round(w_l15_vs_st, 1),
        }
        print(f"  Win [{band:<6s}]: 5b-LFSR>static={w_l5_vs_st:5.1f}%, 5b-LFSR>barrel={w_l5_vs_br:5.1f}%, barrel>static={w_br_vs_st:5.1f}%, 15b-LFSR>static={w_l15_vs_st:5.1f}%")

    # Store raw arrays for plotting CDFs/boxplots for K=1/256, K=3/256, K=32/256, K=85/256
    ch_summary["raw_inband"] = {sc: [round(x, 2) for x in ch_data[sc]["inband"]] for sc in SCHEMES_CONV}
    ch_summary["raw_subref"] = {sc: [round(x, 2) for x in ch_data[sc]["subref"]] for sc in SCHEMES_CONV}
    sweep_results["channels"][ch_label] = ch_summary

# Pooled across all 6 channels x 200 chips = 1200 chip-channel cases
print("\n=== POOLED ACROSS ALL 6 CHANNELS (1,200 chip-channel trials) ===")
for sc in SCHEMES_CONV:
    in_s  = sorted(pooled[sc]["inband"])
    sub_s = sorted(pooled[sc]["subref"])
    sweep_results["pooled_all_channels"][sc] = {
        "inband_median_dbc": round(percentile(in_s, 50), 2),
        "inband_p95_dbc":    round(percentile(in_s, 95), 2),
        "subref_median_dbc": round(percentile(sub_s, 50), 2),
        "subref_p95_dbc":    round(percentile(sub_s, 95), 2),
    }
    p = sweep_results["pooled_all_channels"][sc]
    print(f"  {sc:<9s} | IN-BAND: med={p['inband_median_dbc']:6.2f}, p95={p['inband_p95_dbc']:6.2f} | SUB-REF: med={p['subref_median_dbc']:6.2f}, p95={p['subref_p95_dbc']:6.2f}")

for band in ("inband", "subref"):
    l5, st, br, l15 = pooled["lfsr_5b"][band], pooled["static"][band], pooled["barrel"][band], pooled["lfsr_15b"][band]
    n_tot = len(l5)
    sweep_results["pooled_all_channels"][f"win_rates_{band}_pct"] = {
        "lfsr5_beats_static":  round(100.0 * sum(a < b for a, b in zip(l5, st)) / n_tot, 1),
        "lfsr5_beats_barrel":  round(100.0 * sum(a < b for a, b in zip(l5, br)) / n_tot, 1),
        "barrel_beats_static": round(100.0 * sum(a < b for a, b in zip(br, st)) / n_tot, 1),
        "lfsr15_beats_static": round(100.0 * sum(a < b for a, b in zip(l15, st)) / n_tot, 1),
    }
    wr = sweep_results["pooled_all_channels"][f"win_rates_{band}_pct"]
    print(f"  Pooled Win [{band:<6s}]: 5b-LFSR>static={wr['lfsr5_beats_static']}%, 5b-LFSR>barrel={wr['lfsr5_beats_barrel']}%, barrel>static={wr['barrel_beats_static']}%, 15b>static={wr['lfsr15_beats_static']}%")

out_all = {
    "fft_convergence": conv_results,
    "multichannel_200chip_sweep": sweep_results,
}
out_path = f"{OUT_DIR}/dem_convergence_multichannel_200chip.json"
with open(out_path, "w") as f:
    json.dump(out_all, f, indent=2)
print(f"\nSaved {out_path}")
