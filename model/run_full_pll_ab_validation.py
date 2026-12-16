#!/usr/bin/env python3
"""
Population-Scale Paired A/B Full-PLL Time-Domain Behavioral Validation
Runs ALL 200 genuine BSIM4 MC chips (V_ctrl = 0.744 V) x 6 fractional channels x
2 independent noise realizations (= 2,400 paired static vs. 5-bit LFSR-DEM pairs)
through an exact 3-state LPF closed-loop 3rd-order Type-II PLL simulator
(f_ref = 25 MHz, N_FFT = 65,536, df = 381.47 Hz, ENBW = 572.20 Hz) combining:
  1. Bit-exact laid-out DSM quantization sequence (dsm_mash111_8b.spice, Eq. 5)
  2. Ring VCO phase noise (L_white(1M) = -92.07 dBc/Hz, f_c = 600 kHz)
  3. 3rd-order passive LPF thermal noise (4kTR1, 4kTR3)
  4. BSIM4 C+CC PEX CP current noise directly from cp_dem_array_rc @ 0.744 V
  5. Genuine 8-slice BSIM4 Pelgrom branch currents (200 trials @ V_ctrl = 0.744 V)

Static baseline freezes hardware reset slice 1 (matching LFSR reset seed 00001 -> en1).
Also computes the isolated CP-mismatch component (Q_actual - Q_ideal through H_cl)
on the exact same 200 BSIM4 chips and logs chip #49 (p95 static mismatch) separately.
"""
import ctypes
import json
import math
import os
import random
import subprocess
import sys

sys.path.insert(0, os.path.abspath("model"))
import analyze_rev3_dem_noise as mod_pn

OUT_DIR = "sim/journal/results"
os.makedirs(OUT_DIR, exist_ok=True)

C_SRC = r"""
#include <math.h>
#include <stdlib.h>

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

void fft_radix2_c(double *re, double *im, int n, int inverse) {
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
    double sign = inverse ? 1.0 : -1.0;
    for (int len = 2; len <= n; len <<= 1) {
        double ang = sign * 2.0 * M_PI / (double)len;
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
    if (inverse) {
        double inv_n = 1.0 / (double)n;
        for (int i = 0; i < n; i++) { re[i] *= inv_n; im[i] *= inv_n; }
    }
}

/*
 * Closed-loop 3rd-order Type-II PLL + Hann FFT peak & jitter evaluator.
 * out[0]=inband_pk_dbc, out[1]=inband_pk_hz,
 * out[2]=subref_pk_dbc, out[3]=subref_pk_hz,
 * out[4]=tone_806p5k_dbc, out[5]=jit_10k_12p5M_ps
 */
void eval_closed_loop_pll(
    int n_total, int n_burn, int n_fft,
    const int *idx_seq,
    const double *e_dsm_vco_cyc,
    const double *iup_b,
    const double *idn_b,
    const double *q_noise_cp,
    const double *v_noise_lpf,
    const double *dphi_noise_vco,
    const double *win,
    double w_sum, double w_sq,
    double kvco_hz_v, double f_ref, double f0, double t_rst,
    double C1, double C2, double C3, double R1, double R3,
    int k_lo, int k_in, int k_hi, int kc_806,
    double *re, double *im, double *out
) {
    double T_ref = 1.0 / f_ref;
    double T_vco = 1.0 / f0;
    const int M_SUB = 16;
    double h = T_ref / (double)M_SUB;

    double a11 = 1.0 + h / (R1 * C1);
    double a12 = -h / (R1 * C1);
    double a21 = -h / (R1 * C2);
    double a22 = 1.0 + h * (1.0 / R1 + 1.0 / R3) / C2;
    double a23 = -h / (R3 * C2);
    double a32 = -h / (R3 * C3);
    double a33 = 1.0 + h / (R3 * C3);

    double det = a11 * (a22 * a33 - a23 * a32) - a12 * (a21 * a33);
    double inv11 = (a22 * a33 - a23 * a32) / det;
    double inv12 = -(a12 * a33) / det;
    double inv13 = (a12 * a23) / det;
    double inv21 = -(a21 * a33) / det;
    double inv22 = (a11 * a33) / det;
    double inv23 = -(a11 * a23) / det;
    double inv31 = (a21 * a32) / det;
    double inv32 = -(a11 * a32) / det;
    double inv33 = (a11 * a22 - a12 * a21) / det;

    double v1 = 0.0, v2 = 0.0, v3 = 0.0;
    double theta_vco = 0.0;
    double two_pi_kv = 2.0 * M_PI * kvco_hz_v;
    double inv_two_pi_f0 = 1.0 / (2.0 * M_PI * f0);
    double sum_th = 0.0;

    for (int n = 0; n < n_total; n++) {
        double dt = -theta_vco * inv_two_pi_f0 + e_dsm_vco_cyc[n] * T_vco;
        if (dt > 0.5 * T_ref) dt = 0.5 * T_ref;
        if (dt < -0.5 * T_ref) dt = -0.5 * T_ref;

        int k = idx_seq[n];
        double iu = iup_b[k];
        double idn = idn_b[k];
        double dp = dt > 0.0 ? dt : 0.0;
        double dn = dt < 0.0 ? -dt : 0.0;
        double q_cp = iu * (t_rst + dp) - idn * (t_rst + dn) + q_noise_cp[n];
        v2 += q_cp / C2;

        double v3_avg = 0.0;
        for (int s = 0; s < M_SUB; s++) {
            double nv1 = inv11 * v1 + inv12 * v2 + inv13 * v3;
            double nv2 = inv21 * v1 + inv22 * v2 + inv23 * v3;
            double nv3 = inv31 * v1 + inv32 * v2 + inv33 * v3;
            v1 = nv1; v2 = nv2; v3 = nv3;
            v3_avg += v3;
        }
        v3_avg /= (double)M_SUB;

        theta_vco += two_pi_kv * (v3_avg + v_noise_lpf[n]) * T_ref + dphi_noise_vco[n];
        if (n >= n_burn) {
            re[n - n_burn] = theta_vco;
            sum_th += theta_vco;
        }
    }

    double mu = sum_th / (double)n_fft;
    for (int i = 0; i < n_fft; i++) {
        re[i] = (re[i] - mu) * win[i];
        im[i] = 0.0;
    }
    fft_radix2_c(re, im, n_fft, 0);

    double df = f_ref / (double)n_fft;
    double inv_wsum = 1.0 / w_sum;
    double inv_fs_wsq = 1.0 / (f_ref * w_sq);
    double pk_in = -400.0, pk_in_f = 0.0;
    double pk_sub = -400.0, pk_sub_f = 0.0;
    double pk_806 = -400.0;
    double jit_int = 0.0;

    for (int k = k_lo; k <= k_hi; k++) {
        double mag2 = re[k] * re[k] + im[k] * im[k];
        double mag = sqrt(mag2);
        double amp = mag * inv_wsum;
        double db = 20.0 * log10(amp > 1e-15 ? amp : 1e-15);
        if (k <= k_in && db > pk_in) { pk_in = db; pk_in_f = k * df; }
        if (db > pk_sub) { pk_sub = db; pk_sub_f = k * df; }
        if (k >= kc_806 - 4 && k <= kc_806 + 4 && db > pk_806) pk_806 = db;
        jit_int += mag2 * inv_fs_wsq * df;
    }

    out[0] = pk_in;
    out[1] = pk_in_f;
    out[2] = pk_sub;
    out[3] = pk_sub_f;
    out[4] = pk_806;
    out[5] = sqrt(2.0 * jit_int) / (2.0 * M_PI * f0) * 1e12;
}

void eval_isolated_mismatch_c(
    int n_fft,
    const int *idx_seq,
    const double *dt_seq,
    const double *iup_b,
    const double *idn_b,
    const double *win,
    double w_sum,
    const double *H_mag,
    double i_nom, double f_ref, double t_rst,
    int k_lo, int k_in, int k_hi, int kc_806,
    double *re, double *im, double *out
) {
    double q_scale = 2.0 * M_PI / (i_nom / f_ref);
    double sum_s = 0.0;
    for (int n = 0; n < n_fft; n++) {
        int k = idx_seq[n];
        double dt = dt_seq[n];
        double dp = dt > 0.0 ? dt : 0.0;
        double dn = dt < 0.0 ? -dt : 0.0;
        double q_act = iup_b[k] * (t_rst + dp) - idn_b[k] * (t_rst + dn);
        double q_id  = i_nom * dt;
        double val = q_scale * (q_act - q_id);
        re[n] = val;
        sum_s += val;
    }
    double mu = sum_s / (double)n_fft;
    for (int n = 0; n < n_fft; n++) {
        re[n] = (re[n] - mu) * win[n];
        im[n] = 0.0;
    }
    fft_radix2_c(re, im, n_fft, 0);

    double df = f_ref / (double)n_fft;
    double inv_wsum = 1.0 / w_sum;
    double pk_in = -400.0, pk_in_f = 0.0;
    double pk_sub = -400.0, pk_sub_f = 0.0;
    double pk_806 = -400.0;

    for (int k = k_lo; k <= k_hi; k++) {
        double amp = hypot(re[k], im[k]) * inv_wsum * H_mag[k];
        double db = 20.0 * log10(amp > 1e-15 ? amp : 1e-15);
        if (k <= k_in && db > pk_in) { pk_in = db; pk_in_f = k * df; }
        if (db > pk_sub) { pk_sub = db; pk_sub_f = k * df; }
        if (k >= kc_806 - 4 && k <= kc_806 + 4 && db > pk_806) pk_806 = db;
    }
    out[0] = pk_in; out[1] = pk_in_f;
    out[2] = pk_sub; out[3] = pk_sub_f;
    out[4] = pk_806;
}
"""

c_path = "/tmp/libpll_ab_pop.c"
so_path = "/tmp/libpll_ab_pop.so"
with open(c_path, "w") as f:
    f.write(C_SRC)
subprocess.run(["gcc", "-O3", "-shared", "-fPIC", c_path, "-o", so_path, "-lm"], check=True)
lib = ctypes.CDLL(so_path)
lib.fft_radix2_c.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int, ctypes.c_int]
lib.eval_closed_loop_pll.argtypes = [
    ctypes.c_int, ctypes.c_int, ctypes.c_int,
    ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double),
    ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double),
    ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double),
    ctypes.POINTER(ctypes.c_double),
    ctypes.c_double, ctypes.c_double,
    ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_double,
    ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_double,
    ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_int,
    ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double),
]
lib.eval_isolated_mismatch_c.argtypes = [
    ctypes.c_int,
    ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double),
    ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double),
    ctypes.POINTER(ctypes.c_double), ctypes.c_double,
    ctypes.POINTER(ctypes.c_double),
    ctypes.c_double, ctypes.c_double, ctypes.c_double,
    ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_int,
    ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double),
]

def c_arr_d(lst): return (ctypes.c_double * len(lst))(*lst)
def c_arr_i(lst): return (ctypes.c_int * len(lst))(*lst)
def pctile(vals, p):
    s = sorted(vals)
    idx = (p / 100.0) * (len(s) - 1)
    lo = int(math.floor(idx)); hi = min(len(s) - 1, lo + 1)
    return s[lo] + (idx - lo) * (s[hi] - s[lo])

# Load calibrated SKY130 parameters & all 200 genuine BSIM4 MC chips @ 0.744 V
pvt = json.load(open(f"{OUT_DIR}/pvt_rc_rev3.json"))
mc  = json.load(open(f"{OUT_DIR}/mc_cp_dem_200runs.json"))
tr  = json.load(open(f"{OUT_DIR}/vco_trnoise_psrr.json"))

FREF = 25.0e6
T_RST = 260e-12
KV_TT = pvt["vco_pvt_rc"]["TT_27C_1p80V"]["kvco_400_mhz_v"] * 1e6
I8_TT = 0.5 * (pvt["cp_pvt_rc"]["TT_27C_1p80V"]["iup_8_uA"] + pvt["cp_pvt_rc"]["TT_27C_1p80V"]["idn_8_uA"]) * 1e-6
L_WHITE_1M = 10.0 ** (tr["vco_trnoise"]["L_white_1M_dbc_hz"] / 10.0)
FC_VCO = 600e3
C1, C2, C3, R1, R3 = 37.63e-12, 1.45e-12, 1.45e-12, 39.45e3, 15.78e3

N_BURN = 4096
N_FFT  = 65536
N_TOT  = N_BURN + N_FFT
DF     = FREF / N_FFT
ENBW   = 1.5 * DF
K_LO   = max(1, int(math.ceil(10e3 / DF)))
K_IN   = int(math.floor(422e3 / DF))
K_HI   = N_FFT // 2
KC_806 = int(round((FREF / 31.0) / DF))

win = [0.5 * (1.0 - math.cos(2.0 * math.pi * n / N_FFT)) for n in range(N_FFT)]
w_sum = sum(win)
w_sq  = sum(w * w for w in win)
c_win = c_arr_d(win)

def gen_mash_spice_ephi(K_num, n_len):
    q1, q2, q3, c2d1, c3d1, c3d2 = 1, 0, 0, 0, 0, 0
    acc = 0.0
    ep = []
    for _ in range(n_len):
        s1 = q1 + K_num; c1 = s1 >> 8
        s2 = q2 + q1;    c2 = s2 >> 8
        s3 = q3 + q2;    c3 = s3 >> 8
        dm = c1 + (c2 - c2d1) + (c3 - 2 * c3d1 + c3d2)
        q1, q2, q3 = s1 & 0xFF, s2 & 0xFF, s3 & 0xFF
        c2d1, c3d2, c3d1 = c2, c3d1, c3
        acc += (dm - K_num / 256.0)
        ep.append(acc)
    mu = sum(ep) / n_len
    return [x - mu for x in ep]

def gen_lfsr5(n_len):
    st = [1, 0, 0, 0, 0]
    out = []
    for _ in range(n_len):
        out.append(st[0] + 2 * st[1] + 4 * st[2])
        st = [st[4] ^ st[1]] + st[:-1]
    return out

def synth_colored_noise(n_pow2, psd_one_sided_fn, fs, seed):
    rng = random.Random(seed)
    re = (ctypes.c_double * n_pow2)()
    im = (ctypes.c_double * n_pow2)()
    df_s = fs / n_pow2
    re[0] = 0.0; im[0] = 0.0
    for k in range(1, n_pow2 // 2):
        f = k * df_s
        s1 = psd_one_sided_fn(f)
        sig = math.sqrt(max(0.0, 0.25 * n_pow2 * fs * s1))
        a = rng.gauss(0.0, sig)
        b = rng.gauss(0.0, sig)
        re[k] = a; im[k] = b
        re[n_pow2 - k] = a; im[n_pow2 - k] = -b
    s_nyq = psd_one_sided_fn(0.5 * fs)
    re[n_pow2 // 2] = rng.gauss(0.0, math.sqrt(max(0.0, 0.5 * n_pow2 * fs * s_nyq)))
    im[n_pow2 // 2] = 0.0
    lib.fft_radix2_c(re, im, n_pow2, 1)
    return [re[i] for i in range(n_pow2)]

def psd_dphi_vco(f):
    L_vco = L_WHITE_1M * ((1e6 / f) ** 2) * (1.0 + FC_VCO / f)
    return 4.0 * (math.sin(math.pi * f / FREF) ** 2) * (2.0 * L_vco)

def psd_v_lpf(f):
    _, Sv = mod_pn.lpf_tf(f, order=3, gear_hi=False)
    return Sv

def psd_q_cp(f):
    in_cp = mod_pn.interp_log(mod_pn.cp_lo_raw, f)  # directly from cp_dem_array_rc @ 0.744 V!
    return (in_cp ** 2) * 0.048 * ((1.0 / FREF) ** 2)

print("Synthesizing 2 independent paired noise realizations (cp_dem_array_rc @ 0.744 V)...", flush=True)
N_NOISE = 131072
NOISE_SEEDS = [
    ("seed1", 1001, 1002, 1003),
    ("seed2", 2001, 2002, 2003),
]
noise_bank = {}
for sname, s_v, s_l, s_c in NOISE_SEEDS:
    noise_bank[sname] = (
        c_arr_d(synth_colored_noise(N_NOISE, psd_dphi_vco, FREF, s_v)[:N_TOT]),
        c_arr_d(synth_colored_noise(N_NOISE, psd_v_lpf,    FREF, s_l)[:N_TOT]),
        c_arr_d(synth_colored_noise(N_NOISE, psd_q_cp,     FREF, s_c)[:N_TOT]),
    )
c_zeros = c_arr_d([0.0] * N_TOT)

chips_raw = mc["raw_branch_uA"]
N_CHIPS = len(chips_raw)
c_chips = [(c_arr_d([u * 1e-6 for u in ch["ups"]]), c_arr_d([d * 1e-6 for d in ch["dns"]])) for ch in chips_raw]
c_i_ideal = c_arr_d([I8_TT] * 8)

c_seq_stat = c_arr_i([1] * N_TOT)        # Hardware reset slice 1 (00001 -> en1)
c_seq_lfsr = c_arr_i(gen_lfsr5(N_TOT))
c_seq_stat_iso = c_arr_i([1] * N_FFT)
c_seq_lfsr_iso = c_arr_i(gen_lfsr5(N_TOT)[N_BURN:])

re_buf = (ctypes.c_double * N_FFT)()
im_buf = (ctypes.c_double * N_FFT)()
out_buf = (ctypes.c_double * 6)()

CHANNELS = [
    ("K=1/256",   1),
    ("K=3/256",   3),
    ("K=7/256",   7),
    ("K=32/256",  32),
    ("K=85/256",  85),
    ("K=127/256", 127),
]

out_json = {
    "meta": {
        "n_chips": N_CHIPS,
        "n_channels": len(CHANNELS),
        "n_seeds": len(NOISE_SEEDS),
        "total_paired_ab": N_CHIPS * len(CHANNELS) * len(NOISE_SEEDS),
        "static_slice": 1,
        "mc_bias_V": 0.744,
        "cp_noise_source": "cp_dem_array_rc @ 0.744 V",
        "n_fft": N_FFT,
        "df_hz": round(DF, 2),
        "enbw_hz": round(ENBW, 2),
    },
    "channels": {},
    "pooled_6ch": {},
}

pooled_iso = {m: {"in": [], "sub": []} for m in ("static", "lfsr_5b")}
pooled_full = {s: {m: {"in": [], "sub": [], "jit": []} for m in ("static", "lfsr_5b")} for s, _, _, _ in NOISE_SEEDS}

for ch_name, K_num in CHANNELS:
    n_div = 16.0 + K_num / 256.0
    f0 = n_div * FREF
    e_dsm = gen_mash_spice_ephi(K_num, N_TOT)
    c_edsm = c_arr_d(e_dsm)
    c_dt_iso = c_arr_d([x / f0 for x in e_dsm[N_BURN:]])

    H_mag = [0.0] * (K_HI + 1)
    for k in range(K_LO, K_HI + 1):
        f = k * DF
        Z, _ = mod_pn.lpf_tf(f, order=3, gear_hi=False)
        G = (I8_TT * Z * KV_TT) / (1j * 2.0 * math.pi * f * n_div)
        H_mag[k] = abs((n_div * G) / (1.0 + G))
    c_H = c_arr_d(H_mag)

    # 1) Isolated mismatch on all 200 genuine BSIM4 chips
    iso_res = {m: {"in": [], "sub": [], "t806": []} for m in ("static", "lfsr_5b")}
    for ci in range(N_CHIPS):
        c_iu, c_id = c_chips[ci]
        for m, cseq in (("static", c_seq_stat_iso), ("lfsr_5b", c_seq_lfsr_iso)):
            lib.eval_isolated_mismatch_c(
                N_FFT, cseq, c_dt_iso, c_iu, c_id, c_win, w_sum, c_H,
                I8_TT, FREF, T_RST, K_LO, K_IN, K_HI, KC_806, re_buf, im_buf, out_buf
            )
            iso_res[m]["in"].append(out_buf[0])
            iso_res[m]["sub"].append(out_buf[2])
            iso_res[m]["t806"].append(out_buf[4])
            pooled_iso[m]["in"].append(out_buf[0])
            pooled_iso[m]["sub"].append(out_buf[2])

    # 2) Full closed-loop PLL across all 200 chips x 2 noise seeds
    seed_summaries = {}
    for sname, _, _, _ in NOISE_SEEDS:
        c_dv, c_vl, c_qc = noise_bank[sname]
        # Ideal zero-mismatch baseline for this channel & seed
        lib.eval_closed_loop_pll(
            N_TOT, N_BURN, N_FFT, c_seq_stat, c_edsm, c_i_ideal, c_i_ideal,
            c_qc, c_vl, c_dv, c_win, w_sum, w_sq,
            KV_TT, FREF, f0, T_RST, C1, C2, C3, R1, R3,
            K_LO, K_IN, K_HI, KC_806, re_buf, im_buf, out_buf
        )
        ideal_in, ideal_sub, ideal_jit = out_buf[0], out_buf[2], out_buf[5]

        f_res = {m: {"in": [], "sub": [], "t806": [], "jit": []} for m in ("static", "lfsr_5b")}
        for ci in range(N_CHIPS):
            c_iu, c_id = c_chips[ci]
            for m, cseq in (("static", c_seq_stat), ("lfsr_5b", c_seq_lfsr)):
                lib.eval_closed_loop_pll(
                    N_TOT, N_BURN, N_FFT, cseq, c_edsm, c_iu, c_id,
                    c_qc, c_vl, c_dv, c_win, w_sum, w_sq,
                    KV_TT, FREF, f0, T_RST, C1, C2, C3, R1, R3,
                    K_LO, K_IN, K_HI, KC_806, re_buf, im_buf, out_buf
                )
                f_res[m]["in"].append(out_buf[0])
                f_res[m]["sub"].append(out_buf[2])
                f_res[m]["t806"].append(out_buf[4])
                f_res[m]["jit"].append(out_buf[5])
                pooled_full[sname][m]["in"].append(out_buf[0])
                pooled_full[sname][m]["sub"].append(out_buf[2])
                pooled_full[sname][m]["jit"].append(out_buf[5])

        st_in_med, st_in_p95 = pctile(f_res["static"]["in"], 50), pctile(f_res["static"]["in"], 95)
        l5_in_med, l5_in_p95 = pctile(f_res["lfsr_5b"]["in"], 50), pctile(f_res["lfsr_5b"]["in"], 95)
        st_sb_med, st_sb_p95 = pctile(f_res["static"]["sub"], 50), pctile(f_res["static"]["sub"], 95)
        l5_sb_med, l5_sb_p95 = pctile(f_res["lfsr_5b"]["sub"], 50), pctile(f_res["lfsr_5b"]["sub"], 95)
        win_in = 100.0 * sum(1 for a, b in zip(f_res["lfsr_5b"]["in"], f_res["static"]["in"]) if a < b) / N_CHIPS
        win_sb = 100.0 * sum(1 for a, b in zip(f_res["lfsr_5b"]["sub"], f_res["static"]["sub"]) if a < b) / N_CHIPS

        seed_summaries[sname] = {
            "ideal_inband_dbc": round(ideal_in, 2),
            "ideal_subref_dbc": round(ideal_sub, 2),
            "ideal_jit_ps": round(ideal_jit, 2),
            "static": {
                "inband_med_dbc": round(st_in_med, 2), "inband_p95_dbc": round(st_in_p95, 2),
                "subref_med_dbc": round(st_sb_med, 2), "subref_p95_dbc": round(st_sb_p95, 2),
                "jit_med_ps": round(pctile(f_res["static"]["jit"], 50), 2),
                "jit_p95_ps": round(pctile(f_res["static"]["jit"], 95), 2),
            },
            "lfsr_5b": {
                "inband_med_dbc": round(l5_in_med, 2), "inband_p95_dbc": round(l5_in_p95, 2),
                "subref_med_dbc": round(l5_sb_med, 2), "subref_p95_dbc": round(l5_sb_p95, 2),
                "tone806_med_dbc": round(pctile(f_res["lfsr_5b"]["t806"], 50), 2),
                "tone806_p95_dbc": round(pctile(f_res["lfsr_5b"]["t806"], 95), 2),
                "jit_med_ps": round(pctile(f_res["lfsr_5b"]["jit"], 50), 2),
                "jit_p95_ps": round(pctile(f_res["lfsr_5b"]["jit"], 95), 2),
            },
            "gain_inband_p95_db": round(st_in_p95 - l5_in_p95, 2),
            "gain_subref_p95_db": round(st_sb_p95 - l5_sb_p95, 2),
            "win_inband_pct": round(win_in, 1),
            "win_subref_pct": round(win_sb, 1),
            "chip49": {
                "static_in_dbc": round(f_res["static"]["in"][49], 2),
                "lfsr5_in_dbc": round(f_res["lfsr_5b"]["in"][49], 2),
                "static_jit_ps": round(f_res["static"]["jit"][49], 2),
                "lfsr5_jit_ps": round(f_res["lfsr_5b"]["jit"][49], 2),
            },
        }

    iso_st_p95 = pctile(iso_res["static"]["in"], 95)
    iso_l5_p95 = pctile(iso_res["lfsr_5b"]["in"], 95)
    iso_st_sb95 = pctile(iso_res["static"]["sub"], 95)
    iso_l5_sb95 = pctile(iso_res["lfsr_5b"]["sub"], 95)
    out_json["channels"][ch_name] = {
        "isolated_bsim4_200": {
            "static": {
                "inband_med_dbc": round(pctile(iso_res["static"]["in"], 50), 2),
                "inband_p95_dbc": round(iso_st_p95, 2),
                "subref_med_dbc": round(pctile(iso_res["static"]["sub"], 50), 2),
                "subref_p95_dbc": round(iso_st_sb95, 2),
            },
            "lfsr_5b": {
                "inband_med_dbc": round(pctile(iso_res["lfsr_5b"]["in"], 50), 2),
                "inband_p95_dbc": round(iso_l5_p95, 2),
                "subref_med_dbc": round(pctile(iso_res["lfsr_5b"]["sub"], 50), 2),
                "subref_p95_dbc": round(iso_l5_sb95, 2),
            },
            "gain_inband_p95_db": round(iso_st_p95 - iso_l5_p95, 2),
            "gain_subref_p95_db": round(iso_st_sb95 - iso_l5_sb95, 2),
        },
        "full_pll_seeds": seed_summaries,
    }
    s1, s2 = seed_summaries["seed1"], seed_summaries["seed2"]
    print(f"{ch_name:<9s} | ISO in p95 gain: {iso_st_p95 - iso_l5_p95:+5.2f} dB "
          f"| FULL in p95 gain: {s1['gain_inband_p95_db']:+5.2f} / {s2['gain_inband_p95_db']:+5.2f} dB "
          f"({s1['static']['inband_p95_dbc']:.1f}->{s1['lfsr_5b']['inband_p95_dbc']:.1f}) "
          f"| FULL sub p95 gain: {s1['gain_subref_p95_db']:+5.2f} / {s2['gain_subref_p95_db']:+5.2f} dB "
          f"| jit p95: {s1['static']['jit_p95_ps']:.1f}->{s1['lfsr_5b']['jit_p95_ps']:.1f} ps", flush=True)

# Pooled 6-channel summaries
p_iso_in = pctile(pooled_iso["static"]["in"], 95) - pctile(pooled_iso["lfsr_5b"]["in"], 95)
p_iso_sb = pctile(pooled_iso["static"]["sub"], 95) - pctile(pooled_iso["lfsr_5b"]["sub"], 95)
out_json["pooled_6ch"]["isolated_bsim4_1200"] = {
    "static_inband_med_p95": [round(pctile(pooled_iso["static"]["in"], 50), 2), round(pctile(pooled_iso["static"]["in"], 95), 2)],
    "lfsr5_inband_med_p95":  [round(pctile(pooled_iso["lfsr_5b"]["in"], 50), 2), round(pctile(pooled_iso["lfsr_5b"]["in"], 95), 2)],
    "gain_inband_p95_db": round(p_iso_in, 2),
    "gain_subref_p95_db": round(p_iso_sb, 2),
}
out_json["pooled_6ch"]["full_pll_seeds"] = {}
for sname, _, _, _ in NOISE_SEEDS:
    pf = pooled_full[sname]
    st_in95, l5_in95 = pctile(pf["static"]["in"], 95), pctile(pf["lfsr_5b"]["in"], 95)
    st_sb95, l5_sb95 = pctile(pf["static"]["sub"], 95), pctile(pf["lfsr_5b"]["sub"], 95)
    out_json["pooled_6ch"]["full_pll_seeds"][sname] = {
        "static_inband_med_p95": [round(pctile(pf["static"]["in"], 50), 2), round(st_in95, 2)],
        "lfsr5_inband_med_p95":  [round(pctile(pf["lfsr_5b"]["in"], 50), 2), round(l5_in95, 2)],
        "static_subref_med_p95": [round(pctile(pf["static"]["sub"], 50), 2), round(st_sb95, 2)],
        "lfsr5_subref_med_p95":  [round(pctile(pf["lfsr_5b"]["sub"], 50), 2), round(l5_sb95, 2)],
        "gain_inband_p95_db": round(st_in95 - l5_in95, 2),
        "gain_subref_p95_db": round(st_sb95 - l5_sb95, 2),
    }
    print(f"POOLED ({sname}) | ISO in p95 gain: {p_iso_in:+5.2f} dB | FULL in p95 gain: {st_in95-l5_in95:+5.2f} dB | FULL sub p95 gain: {st_sb95-l5_sb95:+5.2f} dB")

with open(f"{OUT_DIR}/full_pll_ab_validation.json", "w") as f:
    json.dump(out_json, f, indent=2)
print(f"\nSaved {OUT_DIR}/full_pll_ab_validation.json")
