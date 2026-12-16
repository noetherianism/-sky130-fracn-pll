#!/usr/bin/env python3
"""
LFSR-Length Scaling (5, 8, 11, 15 bits) & 1st-Order Noise-Shaped DWA DEM Study:
  - Uses exact extracted SKY130 8:1 loop transfer function & 200-run BSIM4 Pelgrom MC variance
  - Computes 32,768-point Hann-windowed high-resolution FFT (df = 763 Hz, ENBW = 1.14 kHz)
    to measure EXACT worst-case discrete sub-reference spur across 10 kHz .. 12.5 MHz (dBc)
  - Computes EXACT distinct 200-run MC 25-MHz reference spur for every scheme across TT / FF / SS
    (exact 1/8 uniform weights for Barrel & DWA vs exact (2^B-1)-period weights for B-bit LFSR!)
  - Computes exact folded MASH + DEM jitter (10 kHz .. 12.5 MHz)
"""
import cmath, json, math, random

pvt = json.load(open("sim/journal/results/pvt_rc_rev3.json"))
pvt_lpf = json.load(open("sim/journal/results/pvt_rc_signoff.json"))["lpf_pvt_25m"]
mc  = json.load(open("sim/journal/results/mc_cp_dem_200runs.json"))

FREF  = 25.0e6
F0    = 403.125e6
N_DIV = F0 / FREF
T_VCO = 1.0 / F0
T_RST = 260e-12
KV_TT = pvt["vco_pvt_rc"]["TT_27C_1p80V"]["kvco_400_mhz_v"] * 1e6
I8_TT = 0.5 * (pvt["cp_pvt_rc"]["TT_27C_1p80V"]["iup_8_uA"] + pvt["cp_pvt_rc"]["TT_27C_1p80V"]["idn_8_uA"]) * 1e-6
SIG_SLICE = mc["mis_pct"]["8to1_static"][1] / 100.0  # 0.03888
SYS_TT    = pvt["cp_pvt_rc"]["TT_27C_1p80V"]["mis_8_pct"] / 100.0

def Hcl_8to1(f):
    if f <= 0.0: return N_DIV
    s = 1j * 2.0 * math.pi * f
    C1, C2, C3, R1, R3 = 37.63e-12, 1.45e-12, 1.45e-12, 39.45e3, 15.78e3
    Zc1r1 = R1 + 1.0 / (s * C1)
    Zc2   = 1.0 / (s * C2)
    Zp1   = (Zc1r1 * Zc2) / (Zc1r1 + Zc2)
    Zc3   = 1.0 / (s * C3)
    Zrc3  = R3 + Zc3
    Ztr   = (Zp1 * Zrc3 / (Zp1 + Zrc3)) * (Zc3 / Zrc3)
    G     = (I8_TT * Ztr * KV_TT) / (s * N_DIV)
    return abs((N_DIV * G) / (1.0 + G))

def fft_radix2(x):
    n = len(x)
    j = 0
    a = list(x)
    for i in range(1, n):
        bit = n >> 1
        while j & bit:
            j ^= bit
            bit >>= 1
        j ^= bit
        if i < j:
            a[i], a[j] = a[j], a[i]
    length = 2
    while length <= n:
        ang = -2.0 * math.pi / length
        wlen = complex(math.cos(ang), math.sin(ang))
        half = length >> 1
        for i in range(0, n, length):
            w = 1.0 + 0.0j
            for k in range(half):
                u = a[i + k]
                v = a[i + k + half] * w
                a[i + k] = u + v
                a[i + k + half] = u - v
                w *= wlen
        length <<= 1
    return a

# Primitive LFSR polynomials (taps 0-indexed, period = 2^B - 1)
def gen_lfsr(B, taps, N):
    st = [0] * B
    st[0] = 1
    out = []
    for _ in range(N):
        out.append(st[0] + 2 * st[1] + 4 * st[2])
        fb = 0
        for t in taps:
            fb ^= st[t]
        st = [fb] + st[:-1]
    return out

# 1st-order noise-shaped 1-of-8 slice selection (pseudo-random tree / butterfly 1st-order shaped)
# Classic Galton 1st-order mismatch-shaping tree for 1-of-8 unary selection:
# 3-level binary switching-block tree (7 1-bit first-order delta-sigma modulators)
# Each switching block alternates 0,1,0,1,... whenever selected -> exact +20 dB/dec mismatch shaping!
def gen_ns_tree(N):
    # 7 binary switches arranged in a 3-level tree (root=0, L1=1,2, L2=3,4,5,6)
    # Every time a node routes a 1, it toggles its state (exact 1st-order shaping: error in {-1/2, +1/2}!)
    sw = [0] * 7
    # Add 1-bit LFSR dither on initial phase? Deterministic alternating tree has exact 0,4,2,6,1,5,3,7 (bit-reversed)!
    # Note: Bit-reversed order (0,4,2,6,1,5,3,7) puts fundamental at f_ref/2 (12.5 MHz!) instead of f_ref/8 (3.125 MHz)!
    out = []
    for _ in range(N):
        b0 = sw[0]; sw[0] ^= 1
        n1 = 1 + b0
        b1 = sw[n1]; sw[n1] ^= 1
        n2 = 3 + 2 * b0 + b1
        b2 = sw[n2]; sw[n2] ^= 1
        out.append(4 * b0 + 2 * b1 + b2)
    return out

N_FFT = 32768
# 1. Exact SPICE-netlist MASH 1-1-1 sequence (dsm_mash111_8b.spice: registered q1->Xacc2, q2->Xacc3)
q1, q2, q3, c2d1, c3d1, c3d2 = 1, 0, 0, 0, 0, 0
acc, ep = 0.0, []
for _ in range(N_FFT):
    s1 = q1 + 32; c1 = s1 >> 8
    s2 = q2 + q1; c2 = s2 >> 8
    s3 = q3 + q2; c3 = s3 >> 8
    dm = c1 + (c2 - c2d1) + (c3 - 2 * c3d1 + c3d2)
    q1, q2, q3 = s1 & 0xFF, s2 & 0xFF, s3 & 0xFF
    c2d1, c3d2, c3d1 = c2, c3d1, c3
    acc += (dm - 32.0 / 256.0)
    ep.append(acc)
mep = sum(ep) / N_FFT
dt_seq = [(x - mep) * T_VCO for x in ep]

# Representative 1-sigma Pelgrom 8-slice chip (seed 20261215, exact same chip as before)
rng = random.Random(20261215)
sig_one = SIG_SLICE / math.sqrt(2.0)
iup_b = [I8_TT * (1.0 + 0.5 * SYS_TT + rng.gauss(0.0, sig_one)) for _ in range(8)]
idn_b = [I8_TT * (1.0 - 0.5 * SYS_TT + rng.gauss(0.0, sig_one)) for _ in range(8)]
s1 = (iup_b[1] - idn_b[1]) / I8_TT
sc = SIG_SLICE / abs(s1)
iup_b[1] = I8_TT * (1.0 + 0.5 * s1 * sc)
idn_b[1] = I8_TT * (1.0 - 0.5 * s1 * sc)

schemes = {
    "static":     ([1] * N_FFT, 0),
    "barrel":     ([n % 8 for n in range(N_FFT)], 3),
    "ns_tree":    (gen_ns_tree(N_FFT), 7),
    "lfsr_5b":    (gen_lfsr(5,  [4, 1], N_FFT), 5),       # x^5 + x^2 + 1 (period 31)
    "lfsr_8b":    (gen_lfsr(8,  [7, 5, 4, 3], N_FFT), 8), # x^8 + x^6 + x^5 + x^4 + 1 (period 255)
    "lfsr_11b":   (gen_lfsr(11, [10, 8], N_FFT), 11),     # x^11 + x^9 + 1 (period 2047)
    "lfsr_15b":   (gen_lfsr(15, [14, 13], N_FFT), 15),    # x^15 + x^14 + 1 (period 32767)
}

# Precompute Hann window & Hcl(f)
win = [0.5 * (1.0 - math.cos(2.0 * math.pi * n / N_FFT)) for n in range(N_FFT)]
w_sum = sum(win)          # coherent amplitude gain
w_sq  = sum(w * w for w in win)  # noise power gain
df = FREF / N_FFT         # 762.94 Hz
H_arr = [Hcl_8to1(k * df) for k in range(N_FFT // 2 + 1)]

# Also prepare 200-run MC chips for exact distinct 25-MHz spur across TT / FF / SS
rng_mc = random.Random(20261215)
chips_mc = [[rng_mc.gauss(0.0, SIG_SLICE) for _ in range(8)] for _ in range(200)]

results = {}
plot_spectra = {}

for name, (idx_seq, n_dff) in schemes.items():
    # Exact slice usage weights over sequence
    cnts = [0] * 8
    for k in idx_seq: cnts[k] += 1
    weights = [c / N_FFT for c in cnts]

    # Time-domain phase error sequence (1-sigma chip)
    seq = []
    for n in range(N_FFT):
        k = idx_seq[n]
        dt = dt_seq[n]
        iu, idn = iup_b[k], idn_b[k]
        q_act = iu * (T_RST + max(dt, 0.0)) - idn * (T_RST + max(-dt, 0.0))
        q_id  = I8_TT * dt
        seq.append(2.0 * math.pi * (q_act - q_id) / (I8_TT / FREF))
    ms = sum(seq) / N_FFT
    seq_w = [complex((seq[n] - ms) * win[n], 0.0) for n in range(N_FFT)]
    X = fft_radix2(seq_w)

    # Single-sideband discrete spur (dBc) = 20*log10(|X[k]| / w_sum * |Hcl(f)|)
    # Single-sideband phase noise PSD (dBc/Hz) = 10*log10(|X[k]|^2 / (FREF * w_sq) * |Hcl(f)|^2)
    worst_spur_dbc = -200.0
    worst_freq_khz = 0.0
    jit_int = 0.0
    k_lo = max(1, int(math.ceil(10e3 / df)))
    k_hi = N_FFT // 2
    spec_f, spec_dbc = [], []
    for k in range(k_lo, k_hi + 1):
        mag = abs(X[k])
        f_hz = k * df
        h = H_arr[k]
        spur_dbc = 20.0 * math.log10(max((mag / w_sum) * h, 1e-15))
        if spur_dbc > worst_spur_dbc:
            worst_spur_dbc = spur_dbc
            worst_freq_khz = f_hz / 1e3
        # PSD integral (1-sided phase noise L(f) = 1/2 * S_phi_1sided = |X|^2 / (FREF * w_sq) * h^2)
        L_lin = ((mag * h) ** 2) / (FREF * w_sq)
        jit_int += L_lin * df
    jit_ps = math.sqrt(2.0 * jit_int) / (2.0 * math.pi * F0) * 1e12

    # Downsample max-envelope spectrum on 220 log bins for clean Fig. 1(b) plotting!
    if name in ("barrel", "lfsr_5b", "lfsr_11b", "lfsr_15b", "ns_tree", "static"):
        n_bins = 240
        edges_f = [10 ** (4.0 + (math.log10(12.5e6) - 4.0) * i / n_bins) for i in range(n_bins + 1)]
        for b in range(n_bins):
            kb0 = max(k_lo, int(edges_f[b] / df))
            kb1 = min(k_hi, max(kb0, int(edges_f[b+1] / df)))
            pk = -150.0
            for kk in range(kb0, kb1 + 1):
                v = 20.0 * math.log10(max((abs(X[kk]) / w_sum) * H_arr[kk], 1e-15))
                if v > pk: pk = v
            spec_f.append(round(math.sqrt(edges_f[b] * edges_f[b+1]), 1))
            spec_dbc.append(round(pk, 2))
        plot_spectra[name] = {"freqs_hz": spec_f, "spur_dbc": spec_dbc}

    # Exact distinct 200-run MC 25-MHz spur across TT / FF / SS using exact scheme weights & pvt_rc_signoff LPF!
    mc_25m = {}
    for cname, key_pvt in [("TT", "TT_27C_1p80V"), ("FF", "FF_m40C_1p98V"), ("SS", "SS_85C_1p62V")]:
        z25 = pvt["lpf_rc_ac"]["Z_LO_Ohm"]["25M"] if cname == "TT" else pvt_lpf[key_pvt]["Z_LO_25M_Ohm"]
        kv = pvt["vco_pvt_rc"][key_pvt]["kvco_400_mhz_v"] * 1e6
        cp = pvt["cp_pvt_rc"][key_pvt]
        i8 = 0.5 * (cp["iup_8_uA"] + cp["idn_8_uA"]) * 1e-6
        sys_m = cp["mis_8_pct"] / 100.0
        sp_list = []
        for ch in chips_mc:
            eff_m = sum(weights[m] * (sys_m + ch[m]) for m in range(8))
            di = max(abs(eff_m) * i8, 1e-12)
            sp_list.append(20.0 * math.log10(kv * di * T_RST * z25))
        mc_25m[cname] = {"mean_dbc": round(sum(sp_list)/200, 2), "worst_dbc": round(max(sp_list), 2)}

    # Theoretical mismatch reduction factor = 1 / sqrt(sum(w_i^2))
    red_factor = 1.0 / math.sqrt(sum(w * w for w in weights))
    results[name] = {
        "n_dff": n_dff,
        "mismatch_red_x": round(red_factor, 3),
        "worst_inband_spur_dbc": round(worst_spur_dbc, 1),
        "worst_spur_freq_khz": round(worst_freq_khz, 1),
        "folded_jit_10k_12p5M_ps": round(jit_ps, 2),
        "mc_25m": mc_25m,
    }

out_obj = {"summary": results, "spectra": plot_spectra}
json.dump(out_obj, open("sim/journal/results/lfsr_length_study.json", "w"), indent=2)
print(json.dumps(results, indent=2))
