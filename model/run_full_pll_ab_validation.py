#!/usr/bin/env python3
"""
Step 2 (Final Patch): Paired A/B Full-PLL Time-Domain Behavioral Spectrum Validation
Validates the isolated CP-mismatch spur model (Q_actual - Q_ideal through H_cl)
against a full closed-loop cycle-by-cycle behavioral PLL simulation (f_s = 25 MHz,
N_FFT = 65,536, df = 381.47 Hz, ENBW = 572.2 Hz) that simultaneously includes ALL
physical PLL output components:
  1. Bit-exact laid-out DSM quantization sequence (dsm_mash111_8b.spice, Eq. 5)
  2. Ring VCO phase noise (thermal L_white(1M) = -92.07 dBc/Hz + 1/f corner fc = 600 kHz)
  3. 3rd-order passive LPF thermal noise (4kTR1, 4kTR3) & exact 3-state LPF ODE dynamics
  4. BSIM4 CP current noise (noise_cp_lo.txt, duty = 0.048)
  5. Real BSIM4 Pelgrom 8-slice CP branch currents (a p95/high-mismatch chip from the
     200-run BSIM4 MC distribution at V_ctrl = 0.744 V)

Paired A/B comparison (identical random noise waveforms + identical chip mismatch):
  - Run A: Static slice (dem_en = 0)
  - Run B: 5-bit LFSR-DEM (dem_en = 1, x^5 + x^2 + 1)
Evaluated on two channels:
  - K = 1/256  (near-integer boundary where 5-bit LFSR helps most)
  - K = 32/256 (primary channel where static often wins median / sub-ref)
"""
import cmath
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

# ----------------------------------------------------------------------------
# Compile fast C helper: exact 3-state LPF closed-loop time-domain PLL + radix-2 FFT
# ----------------------------------------------------------------------------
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
 * Exact discrete-time closed-loop 3rd-order Type-II PLL simulator (Gear-LO 8:1).
 * Uses sub-stepping (M_SUB = 8 sub-steps per 40-ns T_ref, dt_sub = 5 ns) with exact
 * backward-Euler implicit solve on the 3-node LPF (v_c1, v_cp, v_ctrl) so stiff pole
 * R3*C3 = 22.9 ns is resolved smoothly and matches continuous-time H_cl(f) tightly.
 * Charge packet q_cp[n] is injected as an impulse onto C2 (v_cp) at the start of each
 * reference cycle, matching a narrow PFD/CP pulse!
 */
void run_closed_loop_pll(
    int n_total,
    int n_burn,
    const int *idx_seq,
    const double *e_dsm_vco_cyc,
    const double *iup_b,
    const double *idn_b,
    const double *q_noise_cp,
    const double *v_noise_lpf,
    const double *dphi_noise_vco,
    double kvco_hz_v,
    double f_ref,
    double f0,
    double t_rst,
    double C1, double C2, double C3, double R1, double R3,
    double *theta_vco_out
) {
    double T_ref = 1.0 / f_ref;
    double T_vco = 1.0 / f0;
    const int M_SUB = 16;
    double h = T_ref / (double)M_SUB;

    // Backward-Euler matrix (I - h*A) for state x = [v1 (cap C1), v2 (vcp on C2), v3 (vctrl on C3)]:
    //   C1 dv1/dt = (v2 - v1)/R1
    //   C2 dv2/dt = (v1 - v2)/R1 + (v3 - v2)/R3
    //   C3 dv3/dt = (v2 - v3)/R3
    double a11 = 1.0 + h / (R1 * C1);
    double a12 = -h / (R1 * C1);
    double a21 = -h / (R1 * C2);
    double a22 = 1.0 + h * (1.0 / R1 + 1.0 / R3) / C2;
    double a23 = -h / (R3 * C2);
    double a32 = -h / (R3 * C3);
    double a33 = 1.0 + h / (R3 * C3);

    // Precompute exact inverse of 3x3 tridiagonal matrix via determinant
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

    for (int n = 0; n < n_total; n++) {
        // PFD timing error at start of cycle n: dt = -theta_vco/(2*pi*f0) + e_dsm * T_vco
        double dt = -theta_vco * inv_two_pi_f0 + e_dsm_vco_cyc[n] * T_vco;
        // Clamp physical PFD range to +/- T_ref/2
        if (dt > 0.5 * T_ref) dt = 0.5 * T_ref;
        if (dt < -0.5 * T_ref) dt = -0.5 * T_ref;

        int k = idx_seq[n];
        double iu = iup_b[k];
        double idn = idn_b[k];
        double dp = dt > 0.0 ? dt : 0.0;
        double dn = dt < 0.0 ? -dt : 0.0;
        double q_cp = iu * (t_rst + dp) - idn * (t_rst + dn) + q_noise_cp[n];

        // Inject CP charge packet onto C2 (vcp)
        v2 += q_cp / C2;

        // Integrate LPF + VCO excess phase across T_ref
        double v3_avg = 0.0;
        for (int s = 0; s < M_SUB; s++) {
            double nv1 = inv11 * v1 + inv12 * v2 + inv13 * v3;
            double nv2 = inv21 * v1 + inv22 * v2 + inv23 * v3;
            double nv3 = inv31 * v1 + inv32 * v2 + inv33 * v3;
            v1 = nv1; v2 = nv2; v3 = nv3;
            v3_avg += v3;
        }
        v3_avg /= (double)M_SUB;

        // Advance VCO excess phase with LPF output + LPF thermal noise + open-loop VCO phase noise
        theta_vco += two_pi_kv * (v3_avg + v_noise_lpf[n]) * T_ref + dphi_noise_vco[n];

        if (n >= n_burn) {
            theta_vco_out[n - n_burn] = theta_vco;
        }
    }
}
"""

c_path = "/tmp/libpll_ab.c"
so_path = "/tmp/libpll_ab.so"
with open(c_path, "w") as f:
    f.write(C_SRC)
subprocess.run(["gcc", "-O3", "-shared", "-fPIC", c_path, "-o", so_path, "-lm"], check=True)
lib = ctypes.CDLL(so_path)
lib.fft_radix2_c.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.c_int, ctypes.c_int]
lib.run_closed_loop_pll.argtypes = [
    ctypes.c_int, ctypes.c_int,
    ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_double),
    ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double),
    ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double), ctypes.POINTER(ctypes.c_double),
    ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_double,
    ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_double, ctypes.c_double,
    ctypes.POINTER(ctypes.c_double),
]

def c_arr_d(lst): return (ctypes.c_double * len(lst))(*lst)
def c_arr_i(lst): return (ctypes.c_int * len(lst))(*lst)

# ----------------------------------------------------------------------------
# Load calibrated SKY130 parameters & genuine BSIM4 200-run MC chips @ 0.744 V
# ----------------------------------------------------------------------------
pvt = json.load(open(f"{OUT_DIR}/pvt_rc_rev3.json"))
mc  = json.load(open(f"{OUT_DIR}/mc_cp_dem_200runs.json"))
tr  = json.load(open(f"{OUT_DIR}/vco_trnoise_psrr.json"))

FREF = 25.0e6
T_RST = 260e-12
KV_TT = pvt["vco_pvt_rc"]["TT_27C_1p80V"]["kvco_400_mhz_v"] * 1e6  # 513.82e6
I8_TT = 0.5 * (pvt["cp_pvt_rc"]["TT_27C_1p80V"]["iup_8_uA"] + pvt["cp_pvt_rc"]["TT_27C_1p80V"]["idn_8_uA"]) * 1e-6
L_WHITE_1M = 10.0 ** (tr["vco_trnoise"]["L_white_1M_dbc_hz"] / 10.0)  # -92.07 dBc/Hz
FC_VCO = 600e3

C1, C2, C3, R1, R3 = 37.63e-12, 1.45e-12, 1.45e-12, 39.45e3, 15.78e3
N_BURN = 4096
N_FFT  = 65536
N_TOT  = N_BURN + N_FFT
DF     = FREF / N_FFT       # 381.47 Hz
ENBW   = 1.5 * DF           # 572.20 Hz

# Pick the genuine ~95th-percentile static-mismatch chip from the 200-run BSIM4 MC @ 0.744 V!
chips_raw = mc["raw_branch_uA"]
scored = []
for idx, ch in enumerate(chips_raw):
    u1, d1 = ch["ups"][1], ch["dns"][1]
    mis_abs = abs(100.0 * (u1 - d1) / (0.5 * (u1 + d1)))
    scored.append((mis_abs, idx, ch))
scored.sort(key=lambda x: x[0])
p95_rank = int(round(0.95 * (len(scored) - 1)))  # 190th out of 200
p95_mis, p95_idx, p95_chip = scored[p95_rank]
iup_chip = [u * 1e-6 for u in p95_chip["ups"]]
idn_chip = [d * 1e-6 for d in p95_chip["dns"]]
# Also compute slice-1 signed mismatch and 8-slice LFSR-weighted effective mismatch
w_lfsr = mc["lfsr_weights"]
u1_s, d1_s = p95_chip["ups"][1], p95_chip["dns"][1]
chip_stat_mis_pct = 100.0 * (u1_s - d1_s) / (0.5 * (u1_s + d1_s))
u_dem = sum(w * u for w, u in zip(w_lfsr, p95_chip["ups"]))
d_dem = sum(w * d for w, d in zip(w_lfsr, p95_chip["dns"]))
chip_dem_mis_pct = 100.0 * (u_dem - d_dem) / (0.5 * (u_dem + d_dem))
print(f"Selected genuine BSIM4 p95 chip (trial #{p95_idx}, rank {p95_rank+1}/200 @ Vctrl=0.744V):")
print(f"  Static slice-1 UP/DN mismatch = {chip_stat_mis_pct:+.2f}%, 5-bit LFSR avg mismatch = {chip_dem_mis_pct:+.2f}%")

def gen_mash_spice_ephi(K_num, n_len):
    """Bit-exact laid-out dsm_mash111_8b.spice cumulative divider phase error [VCO cycles]."""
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
    """Synthesize real time-domain Gaussian sequence with exact 1-sided PSD S_1(f) [unit^2/Hz]."""
    rng = random.Random(seed)
    re = (ctypes.c_double * n_pow2)()
    im = (ctypes.c_double * n_pow2)()
    df_s = fs / n_pow2
    re[0] = 0.0; im[0] = 0.0
    for k in range(1, n_pow2 // 2):
        f = k * df_s
        # For real inverse DFT x[n] = (1/N) sum X[k] e^{j2pi kn/N}:
        # Var(x) = (1/N^2) * 2 * sum_{k=1}^{N/2-1} E[|X[k]|^2] = sum S_1(f) df
        # => E[|X[k]|^2] = 0.5 * N^2 * S_1(f) * df = 0.5 * N * fs * S_1(f)
        # With Re, Im ~ N(0, sigma^2), E[|X|^2] = 2 * sigma^2 => sigma = sqrt(0.25 * N * fs * S_1(f))
        s1 = psd_one_sided_fn(f)
        sig = math.sqrt(max(0.0, 0.25 * n_pow2 * fs * s1))
        a = rng.gauss(0.0, sig)
        b = rng.gauss(0.0, sig)
        re[k] = a; im[k] = b
        re[n_pow2 - k] = a; im[n_pow2 - k] = -b
    # Nyquist bin
    s_nyq = psd_one_sided_fn(0.5 * fs)
    re[n_pow2 // 2] = rng.gauss(0.0, math.sqrt(max(0.0, 0.5 * n_pow2 * fs * s_nyq)))
    im[n_pow2 // 2] = 0.0
    lib.fft_radix2_c(re, im, n_pow2, 1)
    return [re[i] for i in range(n_pow2)]

# Synthesize paired time-domain noise waveforms (length N_NOISE = 131072 > N_TOT = 69632)
N_NOISE = 131072
# 1) Open-loop VCO phase increment noise per T_ref:
#    If theta_vco has 1-sided PSD S_phi_1(f) = 2 * L_vco(f) = 2 * L_white(1M) * (1M/f)^2 * (1 + fc/f),
#    then increment dphi[n] = theta[n] - theta[n-1] has PSD S_dphi_1(f) = |1 - e^{-j2pi f/fs}|^2 * S_phi_1(f)
#    = 4*sin^2(pi*f/fs) * 2 * L_vco(f)! (Exact & stationary!)
def psd_dphi_vco(f):
    L_vco = L_WHITE_1M * ((1e6 / f) ** 2) * (1.0 + FC_VCO / f)
    return 4.0 * (math.sin(math.pi * f / FREF) ** 2) * (2.0 * L_vco)

# 2) LPF thermal voltage noise at vctrl (1-sided Sv(f) from analyze_rev3_dem_noise.py)
def psd_v_lpf(f):
    _, Sv = mod_pn.lpf_tf(f, order=3, gear_hi=False)
    return Sv

# 3) CP charge-packet noise per cycle: q_n = i_n * sqrt(duty) * T_ref -> 1-sided PSD S_q(f) = Si_cp(f) * T_ref^2
def psd_q_cp(f):
    in_cp = mod_pn.interp_log(mod_pn.cp_lo_raw, f)
    Si_cp = (in_cp ** 2) * 0.048  # 1 active branch, frac-N duty = 0.048
    return Si_cp * ((1.0 / FREF) ** 2)

print("Synthesizing paired time-domain VCO, LPF, and CP noise waveforms...", flush=True)
dphi_vco_arr = synth_colored_noise(N_NOISE, psd_dphi_vco, FREF, 1001)[:N_TOT]
v_lpf_arr    = synth_colored_noise(N_NOISE, psd_v_lpf,    FREF, 1002)[:N_TOT]
q_cp_arr     = synth_colored_noise(N_NOISE, psd_q_cp,     FREF, 1003)[:N_TOT]
zeros_tot    = [0.0] * N_TOT

c_dphi_vco = c_arr_d(dphi_vco_arr)
c_v_lpf    = c_arr_d(v_lpf_arr)
c_q_cp     = c_arr_d(q_cp_arr)
c_zeros    = c_arr_d(zeros_tot)
c_iup      = c_arr_d(iup_chip)
c_idn      = c_arr_d(idn_chip)
c_seq_stat = c_arr_i([1] * N_TOT)      # Static slice 1 (matching reset seed 00001)
c_seq_lfsr = c_arr_i(gen_lfsr5(N_TOT)) # Active 5-bit LFSR-DEM

win = [0.5 * (1.0 - math.cos(2.0 * math.pi * n / N_FFT)) for n in range(N_FFT)]
w_sum = sum(win)
w_sq  = sum(w * w for w in win)

def analyze_output_phase(theta_arr, f0):
    mu = sum(theta_arr) / N_FFT
    re = (ctypes.c_double * N_FFT)(*[(theta_arr[n] - mu) * win[n] for n in range(N_FFT)])
    im = (ctypes.c_double * N_FFT)()
    lib.fft_radix2_c(re, im, N_FFT, 0)

    k_lo = max(1, int(math.ceil(10e3 / DF)))
    k_in = int(math.floor(422e3 / DF))
    k_hi = N_FFT // 2

    # Discrete SSB spur per bin: 20*log10(|X[k]| / w_sum)
    # SSB phase noise PSD per bin: L[k] = |X[k]|^2 / (FREF * w_sq)
    mags = [math.hypot(re[k], im[k]) for k in range(k_hi + 1)]
    spurs = [20.0 * math.log10(max(mags[k] / w_sum, 1e-15)) for k in range(k_hi + 1)]
    L_lin = [(mags[k] ** 2) / (FREF * w_sq) for k in range(k_hi + 1)]

    # Peaks in in-band (10..422 kHz) and full sub-reference (10 kHz..12.5 MHz)
    k_pk_in = max(range(k_lo, k_in + 1), key=lambda k: spurs[k])
    k_pk_sub = max(range(k_lo, k_hi + 1), key=lambda k: spurs[k])

    # Local noise floor around a peak (median of +/-40 bins excluding +/-3 bins around peak)
    def local_floor_dbc(kp):
        nbr = [spurs[k] for k in range(max(k_lo, kp - 40), min(k_hi, kp + 40) + 1) if abs(k - kp) > 3]
        nbr.sort()
        return nbr[len(nbr) // 2]

    # Integrated RMS jitter 10 kHz..12.5 MHz
    jit_int = sum(L_lin[k] * DF for k in range(k_lo, k_hi + 1))
    jit_ps = math.sqrt(2.0 * jit_int) / (2.0 * math.pi * f0) * 1e12

    # Also measure specific key tones (f_frac, 195.3 kHz, 806.5 kHz)
    def peak_near(f_hz, half_bins=4):
        kc = int(round(f_hz / DF))
        kbest = max(range(max(k_lo, kc - half_bins), min(k_hi, kc + half_bins) + 1), key=lambda k: spurs[k])
        return round(spurs[kbest], 2), round(kbest * DF / 1e3, 2), round(local_floor_dbc(kbest), 2)

    return {
        "inband_pk_dbc": round(spurs[k_pk_in], 2),
        "inband_pk_khz": round(k_pk_in * DF / 1e3, 2),
        "inband_local_floor_dbc": round(local_floor_dbc(k_pk_in), 2),
        "inband_snr_db": round(spurs[k_pk_in] - local_floor_dbc(k_pk_in), 2),
        "subref_pk_dbc": round(spurs[k_pk_sub], 2),
        "subref_pk_khz": round(k_pk_sub * DF / 1e3, 2),
        "subref_local_floor_dbc": round(local_floor_dbc(k_pk_sub), 2),
        "subref_snr_db": round(spurs[k_pk_sub] - local_floor_dbc(k_pk_sub), 2),
        "tone_97p7k": peak_near(FREF / 256.0),
        "tone_195p3k": peak_near(FREF / 128.0),
        "tone_806p5k": peak_near(FREF / 31.0),
        "jit_10k_12p5M_ps": round(jit_ps, 2),
    }

# Isolated mismatch model prediction on the EXACT same chip & channel (for direct comparison!)
def eval_isolated_mismatch(K_num, f0, seq_py, e_dsm):
    n_div = f0 / FREF
    t_vco = 1.0 / f0
    dt_seq = [x * t_vco for x in e_dsm[N_BURN:]]
    idx_s = seq_py[N_BURN:]
    seq_ph = []
    q_scale = 2.0 * math.pi / (I8_TT / FREF)
    for n in range(N_FFT):
        k = idx_s[n]
        dt = dt_seq[n]
        iu, idn = iup_chip[k], idn_chip[k]
        q_act = iu * (T_RST + max(dt, 0.0)) - idn * (T_RST + max(-dt, 0.0))
        q_id  = I8_TT * dt
        seq_ph.append(q_scale * (q_act - q_id))
    mu = sum(seq_ph) / N_FFT
    re = (ctypes.c_double * N_FFT)(*[(seq_ph[n] - mu) * win[n] for n in range(N_FFT)])
    im = (ctypes.c_double * N_FFT)()
    lib.fft_radix2_c(re, im, N_FFT, 0)

    k_lo = max(1, int(math.ceil(10e3 / DF)))
    k_in = int(math.floor(422e3 / DF))
    k_hi = N_FFT // 2
    spurs = [-300.0] * (k_hi + 1)
    for k in range(k_lo, k_hi + 1):
        f = k * DF
        Z, _ = mod_pn.lpf_tf(f, order=3, gear_hi=False)
        G = (I8_TT * Z * KV_TT) / (1j * 2.0 * math.pi * f * n_div)
        h = abs((n_div * G) / (1.0 + G))
        amp = (math.hypot(re[k], im[k]) / w_sum) * h
        spurs[k] = 20.0 * math.log10(max(amp, 1e-15))
    k_pk_in = max(range(k_lo, k_in + 1), key=lambda k: spurs[k])
    k_pk_sub = max(range(k_lo, k_hi + 1), key=lambda k: spurs[k])
    kc806 = int(round((FREF / 31.0) / DF))
    k806 = max(range(kc806 - 4, kc806 + 5), key=lambda k: spurs[k])
    return {
        "inband_pk_dbc": round(spurs[k_pk_in], 2),
        "inband_pk_khz": round(k_pk_in * DF / 1e3, 2),
        "subref_pk_dbc": round(spurs[k_pk_sub], 2),
        "subref_pk_khz": round(k_pk_sub * DF / 1e3, 2),
        "tone_806p5k_dbc": round(spurs[k806], 2),
    }

results = {
    "meta": {
        "n_fft": N_FFT,
        "df_hz": round(DF, 2),
        "enbw_hz": round(ENBW, 2),
        "chip_trial_idx": p95_idx,
        "chip_rank": f"{p95_rank+1}/200 (p95 @ Vctrl=0.744V)",
        "chip_static_mis_pct": round(chip_stat_mis_pct, 2),
        "chip_lfsr5_avg_mis_pct": round(chip_dem_mis_pct, 2),
    },
    "channels": {},
}

seq_stat_py = [1] * N_TOT
seq_lfsr_py = gen_lfsr5(N_TOT)
theta_buf = (ctypes.c_double * N_FFT)()

for ch_name, K_num in [("K=1/256", 1), ("K=32/256", 32)]:
    f0 = (16.0 + K_num / 256.0) * FREF
    e_dsm = gen_mash_spice_ephi(K_num, N_TOT)
    c_edsm = c_arr_d(e_dsm)

    ch_res = {}
    for mode_nm, c_seq, py_seq in [("static", c_seq_stat, seq_stat_py), ("lfsr_5b", c_seq_lfsr, seq_lfsr_py)]:
        # 1) Full closed-loop PLL with ALL noise sources (DSM + VCO + LPF + CP noise + CP mismatch)
        lib.run_closed_loop_pll(
            N_TOT, N_BURN, c_seq, c_edsm, c_iup, c_idn,
            c_q_cp, c_v_lpf, c_dphi_vco,
            KV_TT, FREF, f0, T_RST, C1, C2, C3, R1, R3, theta_buf
        )
        full_all = analyze_output_phase(list(theta_buf), f0)

        # 2) Full closed-loop PLL noiseless (DSM + CP mismatch only, no VCO/LPF/CP random noise)
        lib.run_closed_loop_pll(
            N_TOT, N_BURN, c_seq, c_edsm, c_iup, c_idn,
            c_zeros, c_zeros, c_zeros,
            KV_TT, FREF, f0, T_RST, C1, C2, C3, R1, R3, theta_buf
        )
        full_nonoise = analyze_output_phase(list(theta_buf), f0)

        # 3) Isolated linear mismatch-model prediction (Q_actual - Q_ideal through H_cl)
        iso = eval_isolated_mismatch(K_num, f0, py_seq, e_dsm)

        ch_res[mode_nm] = {
            "full_pll_all_noise": full_all,
            "full_pll_dsm_mis_only": full_nonoise,
            "isolated_mismatch_model": iso,
        }

    # Also run ideal matched-CP full-PLL control (zero mismatch, all noise + DSM, and noiseless DSM-only)
    c_i_id = c_arr_d([I8_TT] * 8)
    lib.run_closed_loop_pll(
        N_TOT, N_BURN, c_seq_stat, c_edsm, c_i_id, c_i_id,
        c_q_cp, c_v_lpf, c_dphi_vco,
        KV_TT, FREF, f0, T_RST, C1, C2, C3, R1, R3, theta_buf
    )
    ch_res["ideal_zero_mismatch_all_noise"] = analyze_output_phase(list(theta_buf), f0)
    lib.run_closed_loop_pll(
        N_TOT, N_BURN, c_seq_stat, c_edsm, c_i_id, c_i_id,
        c_zeros, c_zeros, c_zeros,
        KV_TT, FREF, f0, T_RST, C1, C2, C3, R1, R3, theta_buf
    )
    ch_res["ideal_zero_mismatch_noiseless"] = analyze_output_phase(list(theta_buf), f0)
    results["channels"][ch_name] = ch_res

    print(f"\n================ {ch_name} (f0 = {f0/1e6:.3f} MHz, df = {DF:.1f} Hz, ENBW = {ENBW:.1f} Hz) ================")
    for mode_nm in ("static", "lfsr_5b"):
        fa = ch_res[mode_nm]["full_pll_all_noise"]
        fn = ch_res[mode_nm]["full_pll_dsm_mis_only"]
        is_ = ch_res[mode_nm]["isolated_mismatch_model"]
        print(f"  [{mode_nm:<7s}]")
        print(f"    Isolated mismatch model : in-band {is_['inband_pk_dbc']:6.2f} dBc @{is_['inband_pk_khz']:5.1f}k | sub-ref {is_['subref_pk_dbc']:6.2f} dBc @{is_['subref_pk_khz']:5.1f}k | 806.5k={is_['tone_806p5k_dbc']:6.2f} dBc")
        print(f"    Closed-loop (DSM+mis)   : in-band {fn['inband_pk_dbc']:6.2f} dBc @{fn['inband_pk_khz']:5.1f}k | sub-ref {fn['subref_pk_dbc']:6.2f} dBc @{fn['subref_pk_khz']:5.1f}k | 806.5k={fn['tone_806p5k'][0]:6.2f} dBc")
        print(f"    Full PLL (ALL noise)    : in-band {fa['inband_pk_dbc']:6.2f} dBc @{fa['inband_pk_khz']:5.1f}k (floor {fa['inband_local_floor_dbc']:.1f}, +{fa['inband_snr_db']:.1f} dB above floor)")
        print(f"                              sub-ref {fa['subref_pk_dbc']:6.2f} dBc @{fa['subref_pk_khz']:5.1f}k (floor {fa['subref_local_floor_dbc']:.1f}, +{fa['subref_snr_db']:.1f} dB) | 806.5k={fa['tone_806p5k'][0]:6.2f} (floor {fa['tone_806p5k'][2]:.1f}) | jit={fa['jit_10k_12p5M_ps']:.2f} ps")
    id0 = ch_res["ideal_zero_mismatch_all_noise"]
    print(f"  [ideal 0-mis ALL noise]   : in-band pk {id0['inband_pk_dbc']:.2f} dBc (floor {id0['inband_local_floor_dbc']:.1f}) | jit={id0['jit_10k_12p5M_ps']:.2f} ps")

out_path = f"{OUT_DIR}/full_pll_ab_validation.json"
with open(out_path, "w") as f:
    json.dump(results, f, indent=2)
print(f"\nSaved {out_path}")
