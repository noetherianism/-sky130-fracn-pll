#!/usr/bin/env python3
"""
Rev-4 Complete Python Modeling, 200x6 Isolated CP-Mismatch Sweep, and
2,400-Run Paired Full-PLL Closed-Loop A/B Validation (Ideal 3rd-Order MASH +
15-Bit Spaced-Tap LFSR-DEM + Rev-4 Low-Noise VCO + True extresist R+C Parameters).
Uses a compiled C (-O3) FFT/time-domain engine via ctypes for exact speed.
Outputs: model/results/rev4_complete_analysis.json
"""
import cmath, ctypes, json, math, os, random, subprocess, tempfile

os.makedirs("model/results", exist_ok=True)
OUT_JSON = "model/results/rev4_complete_analysis.json"

# ============================================================================
# 1. Load Verified Rev-4 True extresist R+C SPICE Parameters
# ============================================================================
mc_rev4 = json.load(open("sim/journal/results/mc_cp_dem_rev4_200runs.json"))
lpf_rc  = json.load(open("sim/journal/results/rev4_lpf_rc.json"))
cp_dc   = json.load(open("sim/journal/results/cp_dc_compliance_rc.json"))

F0      = 403.125e6
FREF    = 25.0e6
N_DIV   = F0 / FREF
K_BOLTZ = 1.380649e-23
TEMP    = 300.15

# Verified Rev-4 True extresist R+C VCO parameters (vco_diff4_rc.spice, 1,407 R + 1,044 C)
KVCO_TT = 314.5e6   # TT cb=2 @ 403.125 MHz (Vctrl=0.913V)
KVCO_FF = 401.9e6   # FF cb=2 @ 403.125 MHz (Vctrl=0.923V)
KVCO_SS =  89.6e6   # SS cb=5 @ 403.125 MHz (Vctrl=0.806V)
L_WHITE_1M_DBC = -105.21  # Mean of 2 BSIM4-calibrated TRNOISE seeds @ cb=2, 0.913V (ISF LTV confirms -105.18 dBc/Hz, +0.03 dB!)
FC_VCO_NOM = 743.6e3      # Physical 16-phase LTV ISF flicker up-conversion corner: f_1/f*(Gamma_dc/Gamma_rms)^2 = 15.22M * 0.2210^2 = 743.6 kHz!
TRST = 260e-12

# Verified Rev-4 CP currents at locked R+C operating points (cp_dc_compliance_rc.json)
ICP_HI_TT = 18.95e-6  # TT cb=2 @ 0.913V: avg(19.28, 18.61) uA
ICP_4_TT  =  4.72e-6
ICP_8_TT  =  2.361e-6 # TT cb=2 @ 0.913V: avg(2.397, 2.326) uA
ICP_HI_FF = 20.83e-6  # FF cb=2 @ 0.923V: avg(20.88, 20.77) uA
ICP_4_FF  =  5.188e-6 # 2 * 2.594 uA
ICP_8_FF  =  2.594e-6
ICP_HI_SS = 16.33e-6  # SS cb=5 @ 0.806V: avg(16.83, 15.82) uA
ICP_4_SS  =  4.072e-6 # 2 * 2.036 uA
ICP_8_SS  =  2.036e-6
SYS_MIS_TT = 0.03035  # +3.035% systematic UP/DN mismatch @ 0.913V TT (used in sys-offset sensitivity check)

# Exact measured Rev-4 full-chip PEX steady-state powers (TT cb=3, FF cb=3, SS cb=6):
# Note: in dsm_mash111_8b.spice, dsm_en gates only the output MUX (clock/accumulators stay active),
# so Int-N uses measured 4:1 macro power (4.887 mW) without assuming unimplemented DSM clock-gating.
P_TT_HI_MW  = 4.851
P_TT_4_MW   = 4.887
P_TT_8_MW   = 4.869
P_TT_INT_MW = P_TT_4_MW
P_FF_8_MW   = 6.165
P_SS_8_MW   = 3.960
P_PLL_EST_MW = P_TT_8_MW

def load_noise(path):
    pts = []
    for l in open(path):
        p = l.split()
        if len(p) >= 2:
            try: pts.append((float(p[0]), float(p[1])))
            except ValueError: pass
    return pts

cp_hi_raw = load_noise("sim/journal/results/noise_cp_dem_hi_091.txt")
cp_4_raw  = load_noise("sim/journal/results/noise_cp_dem_4to1_091.txt")
cp_8_raw  = load_noise("sim/journal/results/noise_cp_dem_8to1_091.txt")

def interp_log(pts, f):
    if f <= pts[0][0]: return pts[0][1]
    if f >= pts[-1][0]: return pts[-1][1]
    lf = math.log10(f)
    for i in range(len(pts)-1):
        if pts[i][0] <= f <= pts[i+1][0]:
            lf0, lf1 = math.log10(pts[i][0]), math.log10(pts[i+1][0])
            lv0, lv1 = math.log10(pts[i][1]), math.log10(pts[i+1][1])
            return 10.0 ** (lv0 + (lf - lf0)/(lf1 - lf0)*(lv1 - lv0))
    return pts[-1][1]

def lpf_tf(f, order=3, gear_hi=False, r_scale=1.0):
    r1_lo = 39.45e3 * r_scale; r1_hi = 15.78e3 * r_scale; r3 = 15.78e3 * r_scale
    c1 = 37.63e-12; c2 = 1.45e-12; c3 = 1.45e-12
    s = 1j * 2.0 * math.pi * f
    if gear_hi and order == 2:
        Z1 = r1_hi + 1.0/(s*c1); Z2 = 1.0/(s*(c2+c3))
        Ztr = Z1*Z2/(Z1+Z2); Hr1 = Z2/(Z1+Z2)
        return Ztr, 4.0*K_BOLTZ*TEMP*r1_hi*abs(Hr1)**2
    R1 = r1_hi if gear_hi else r1_lo
    Zc1r1 = R1 + 1.0/(s*c1); Zc2 = 1.0/(s*c2); Zp1 = Zc1r1*Zc2/(Zc1r1+Zc2)
    Zc3 = 1.0/(s*c3); Zrc3 = r3 + Zc3; Zvcp = Zp1*Zrc3/(Zp1+Zrc3); Hdiv = Zc3/Zrc3
    Ztr = Zvcp*Hdiv; Zrest = Zc2*Zrc3/(Zc2+Zrc3)
    Hr1 = (Zrest/(Zc1r1+Zrest))*Hdiv; Hr3 = Zc3/(Zp1+r3+Zc3)
    return Ztr, 4.0*K_BOLTZ*TEMP*(R1*abs(Hr1)**2 + r3*abs(Hr3)**2)

def find_bw_pm(icp, kvco, order=3, gear_hi=False, r_scale=1.0, n_div=N_DIV):
    prev = None
    for i in range(3001):
        f = 10.0 ** (4.0 + 3.0 * i / 3000.0)
        Ztr, _ = lpf_tf(f, order, gear_hi, r_scale)
        G = (icp * Ztr * kvco) / (1j * 2.0 * math.pi * f * n_div)
        m = abs(G)
        if prev is not None and prev >= 1.0 >= m:
            return f, 180.0 + math.degrees(cmath.phase(G))
        prev = m
    return 0.0, 0.0

def eval_pn(icp, kvco, order=3, gear_hi=False, dsm_en=True, fc_vco=FC_VCO_NOM,
            f_hi=40e6, r_scale=1.0, p_mw=P_PLL_EST_MW, n_div=N_DIV, f0_hz=F0):
    npts = 600
    freqs = [10.0**(4.0 + (math.log10(f_hi)-4.0)*i/(npts-1)) for i in range(npts)]
    duty = 0.048 if dsm_en else 0.013
    L_lin = 10.0 ** (L_WHITE_1M_DBC / 10.0)
    Lv, Lc, Ll, Ld, Lt = [], [], [], [], []
    for f in freqs:
        Ztr, Sv = lpf_tf(f, order, gear_hi, r_scale)
        G = (icp * Ztr * kvco) / (1j * 2.0 * math.pi * f * n_div)
        Hcl = (n_div * G) / (1.0 + G); Hhp = 1.0 / (1.0 + G)
        # Note: ngspice onoise_spectrum is A/sqrt(Hz) (confirmed!), so S_i = in_cp^2 * duty
        if gear_hi:
            in_cp = interp_log(cp_hi_raw, f)
        elif icp > 3.5e-6:
            in_cp = interp_log(cp_4_raw, f)
        else:
            in_cp = interp_log(cp_8_raw, f)
        Si_cp = (in_cp**2) * duty
        Lvco = L_lin * ((1e6/f)**2) * (1.0 + fc_vco/f) * (abs(Hhp)**2)
        Lcp  = 0.5 * Si_cp * ((2.0*math.pi/icp)**2) * (abs(Hcl)**2)
        Llpf = 0.5 * Sv * ((kvco/f)**2) * (abs(Hhp)**2)
        if dsm_en:
            # Rev-4 EXACT laid-out DSM (+3 carry-alignment DFFs): ideal 3rd-order -(1 - z^-1)^3 E3(z)!
            s2 = (2.0 * abs(math.sin(math.pi * f / FREF))) ** 2
            Ldsm = ((2.0*math.pi)**2 / (12.0 * FREF)) * (s2 * s2) * (abs(Hcl / n_div)**2)
        else:
            Ldsm = 1e-30
        Lv.append(Lvco); Lc.append(Lcp); Ll.append(Llpf); Ld.append(Ldsm)
        Lt.append(Lvco + Lcp + Llpf + Ldsm)
    def integ(arr):
        s = sum(0.5*(arr[i]+arr[i+1])*(freqs[i+1]-freqs[i]) for i in range(len(freqs)-1))
        return math.sqrt(2.0 * s) / (2.0 * math.pi * f0_hz) * 1e12
    fbw, pm = find_bw_pm(icp, kvco, order, gear_hi, r_scale, n_div=n_div)
    jtot = integ(Lt)
    fom_j = 10.0 * math.log10((jtot * 1e-12)**2 * p_mw)
    return {
        "fbw_khz": round(fbw/1e3, 2), "pm_deg": round(pm, 2),
        "tot_ps": round(jtot, 2), "vco_ps": round(integ(Lv), 2),
        "dsm_ps": round(integ(Ld), 2), "lpf_ps": round(integ(Ll), 2),
        "cp_ps": round(integ(Lc), 2), "fom_j_db": round(fom_j, 2),
        "freqs": [round(x, 1) for x in freqs[::6]],
        "L_tot_dbc": [round(10.0*math.log10(max(x, 1e-30)), 2) for x in Lt[::6]],
        "L_vco_dbc": [round(10.0*math.log10(max(x, 1e-30)), 2) for x in Lv[::6]],
        "L_dsm_dbc": [round(10.0*math.log10(max(x, 1e-30)), 2) for x in Ld[::6]],
        "L_lpf_dbc": [round(10.0*math.log10(max(x, 1e-30)), 2) for x in Ll[::6]],
        "L_cp_dbc":  [round(10.0*math.log10(max(x, 1e-30)), 2) for x in Lc[::6]],
    }

print("=== 1. Rev-4 Hybrid Phase Noise, Stability & Jitter (TT / FF / SS) ===", flush=True)
pn_tt_hi  = eval_pn(ICP_HI_TT, KVCO_TT, order=2, gear_hi=True,  dsm_en=True,  p_mw=P_TT_HI_MW)
pn_tt_4   = eval_pn(ICP_4_TT,  KVCO_TT, order=3, gear_hi=False, dsm_en=True,  p_mw=P_TT_4_MW)
pn_tt_8   = eval_pn(ICP_8_TT,  KVCO_TT, order=3, gear_hi=False, dsm_en=True,  p_mw=P_TT_8_MW)
pn_tt_int = eval_pn(ICP_4_TT,  KVCO_TT, order=3, gear_hi=False, dsm_en=False, p_mw=P_TT_INT_MW, n_div=16.0, f0_hz=400.0e6)

# PVT corners using exact corner R+C CP currents (FF: R ~ 0.90x; SS: R ~ 1.12x)
pn_ff_hi  = eval_pn(ICP_HI_FF, KVCO_FF, order=2, gear_hi=True,  dsm_en=True, r_scale=0.90, p_mw=P_FF_8_MW)
pn_ff_4   = eval_pn(ICP_4_FF,  KVCO_FF, order=3, gear_hi=False, dsm_en=True, r_scale=0.90, p_mw=P_FF_8_MW)
pn_ff_8   = eval_pn(ICP_8_FF,  KVCO_FF, order=3, gear_hi=False, dsm_en=True, r_scale=0.90, p_mw=P_FF_8_MW)
pn_ss_hi  = eval_pn(ICP_HI_SS, KVCO_SS, order=2, gear_hi=True,  dsm_en=True, r_scale=1.12, p_mw=P_SS_8_MW)
pn_ss_4   = eval_pn(ICP_4_SS,  KVCO_SS, order=3, gear_hi=False, dsm_en=True, r_scale=1.12, p_mw=P_SS_8_MW)
pn_ss_8   = eval_pn(ICP_8_SS,  KVCO_SS, order=3, gear_hi=False, dsm_en=True, r_scale=1.12, p_mw=P_SS_8_MW)

fc_sens = {}
for fc_k in [300, 600, 743.6]:
    r4 = eval_pn(ICP_4_TT, KVCO_TT, order=3, gear_hi=False, dsm_en=True, fc_vco=fc_k*1e3, p_mw=P_TT_4_MW)
    r8 = eval_pn(ICP_8_TT, KVCO_TT, order=3, gear_hi=False, dsm_en=True, fc_vco=fc_k*1e3, p_mw=P_TT_8_MW)
    fc_sens[str(fc_k)] = {"j4_ps": r4["tot_ps"], "j8_ps": r8["tot_ps"], "fom4": r4["fom_j_db"], "fom8": r8["fom_j_db"]}

for lbl, r in [("TT HI", pn_tt_hi), ("TT 4:1", pn_tt_4), ("TT 8:1", pn_tt_8), ("TT IntN", pn_tt_int),
               ("FF HI", pn_ff_hi), ("FF 4:1", pn_ff_4), ("FF 8:1", pn_ff_8),
               ("SS HI", pn_ss_hi), ("SS 4:1", pn_ss_4), ("SS 8:1", pn_ss_8)]:
    print(f"  {lbl:7s}: fBW={r['fbw_khz']:6.1f} kHz, PM={r['pm_deg']:4.1f} deg | tot={r['tot_ps']:5.2f} ps (VCO={r['vco_ps']:4.1f}, DSM={r['dsm_ps']:4.1f}, LPF={r['lpf_ps']:4.1f}, CP={r['cp_ps']:4.1f}) | FoM_J={r['fom_j_db']:.2f} dB", flush=True)
print("  fc sensitivity (150..600 kHz):", fc_sens, flush=True)

# ============================================================================
# 2. Compiled C (-O3) Engine for 200x6 Isolated CP-Mismatch Sweep &
#    2,400-Run Paired Full-PLL Closed-Loop A/B Validation (Rev-4 Ideal MASH + 15-bit LFSR!)
# ============================================================================
C_SRC = r"""
#include <math.h>
#include <stdlib.h>
#include <stdint.h>

#define PI 3.14159265358979323846

static void fft_radix2(double *re, double *im, int n) {
    int j = 0;
    for (int i = 1; i < n; i++) {
        int bit = n >> 1;
        for (; j & bit; bit >>= 1) j ^= bit;
        j ^= bit;
        if (i < j) {
            double tr = re[i]; re[i] = re[j]; re[j] = tr;
            double ti = im[i]; im[i] = im[j]; im[j] = ti;
        }
    }
    for (int len = 2; len <= n; len <<= 1) {
        double ang = -2.0 * PI / (double)len;
        double wlen_r = cos(ang), wlen_i = sin(ang);
        for (int i = 0; i < n; i += len) {
            double wr = 1.0, wi = 0.0;
            for (int k = 0; k < len / 2; k++) {
                double ur = re[i+k], ui = im[i+k];
                double vr = re[i+k+len/2]*wr - im[i+k+len/2]*wi;
                double vi = re[i+k+len/2]*wi + im[i+k+len/2]*wr;
                re[i+k] = ur + vr; im[i+k] = ui + vi;
                re[i+k+len/2] = ur - vr; im[i+k+len/2] = ui - vi;
                double nwr = wr*wlen_r - wi*wlen_i;
                wi = wr*wlen_i + wi*wlen_r;
                wr = nwr;
            }
        }
    }
}

/* Generate Rev-4 EXACT ideal 3rd-order MASH 1-1-1 (+3 carry-alignment DFFs) phase error dt[n] */
static void gen_mash_ideal_dt(int K, int N, double f0, double *dt_out) {
    int q1 = 1, q2 = 0, q3 = 0;
    int c1_d1 = 0, c1_d2 = 0, c2_d1 = 0, c2_d2 = 0, c3_d1 = 0, c3_d2 = 0;
    double acc_phi = 0.0;
    double frac = (double)K / 256.0;
    double T_vco = 1.0 / f0;
    /* Burn-in 64 cycles so pipeline delay registers are filled */
    for (int n = -64; n < N; n++) {
        int s1 = q1 + K; int c1 = (s1 >= 256) ? 1 : 0; int q1n = s1 & 255;
        int s2 = q2 + q1; int c2 = (s2 >= 256) ? 1 : 0; int q2n = s2 & 255;
        int s3 = q3 + q2; int c3 = (s3 >= 256) ? 1 : 0; int q3n = s3 & 255;
        int y_off = c1_d2 + c2_d1 + (1 - c2_d2) + c3 + c3_d2 + 2*(1 - c3_d1);
        int y = y_off - 3;
        c1_d2 = c1_d1; c1_d1 = c1;
        c2_d2 = c2_d1; c2_d1 = c2;
        c3_d2 = c3_d1; c3_d1 = c3;
        q1 = q1n; q2 = q2n; q3 = q3n;
        if (n >= 0) {
            acc_phi += ((double)y - frac);
            dt_out[n] = acc_phi * T_vco;
        }
    }
    /* Remove mean dt (absorbed by static phase offset) */
    double mu = 0.0;
    for (int n = 0; n < N; n++) mu += dt_out[n];
    mu /= (double)N;
    for (int n = 0; n < N; n++) dt_out[n] -= mu;
}

/* Generate DEM slice sequence: mode 0=static(1), 1=barrel, 2=5-bit LFSR, 3=15-bit Rev-4 spaced (q12,q6,q0) seed 0x2209 */
static void gen_dem_seq(int mode, int N, int *seq) {
    if (mode == 0) {
        for (int n = 0; n < N; n++) seq[n] = 1;
    } else if (mode == 1) {
        for (int n = 0; n < N; n++) seq[n] = (1 + n) & 7;
    } else if (mode == 2) {
        unsigned st = 1;
        for (int n = 0; n < N; n++) {
            seq[n] = st & 7;
            unsigned fb = ((st >> 4) ^ (st >> 1)) & 1;
            st = ((st << 1) & 0x1F) | fb;
        }
    } else {
        unsigned st = 0x2209;
        for (int n = 0; n < N; n++) {
            seq[n] = (((st >> 12) & 1) << 2) | (((st >> 6) & 1) << 1) | (st & 1);
            unsigned fb = ((st >> 14) ^ (st >> 13)) & 1;
            st = ((st << 1) & 0x7FFF) | fb;
        }
    }
}

/* Evaluate isolated CP-mismatch spur (in-band & full sub-ref) for one chip & mode */
void eval_iso_chip(
    int K, int N, int mode, double f0, double fref, double t_rst, double i_nom,
    const double *iup, const double *idn, const double *hcl_mag,
    double f_in_hi, double *pk_in_out, double *pk_sub_out, double *f_pk_sub_out
) {
    double *dt = (double*)malloc(N * sizeof(double));
    int *seq   = (int*)malloc(N * sizeof(int));
    double *re = (double*)malloc(N * sizeof(double));
    double *im = (double*)calloc(N, sizeof(double));
    gen_mash_ideal_dt(K, N, f0, dt);
    gen_dem_seq(mode, N, seq);

    double Tref = 1.0 / fref;
    double mean = 0.0;
    for (int n = 0; n < N; n++) {
        int k = seq[n];
        double iu = iup[k], id = idn[k];
        double q_act = iu * (t_rst + (dt[n] > 0.0 ? dt[n] : 0.0))
                     - id * (t_rst + (dt[n] < 0.0 ? -dt[n] : 0.0));
        double q_id  = i_nom * dt[n];
        re[n] = 2.0 * PI * (q_act - q_id) / (i_nom * Tref);
        mean += re[n];
    }
    mean /= (double)N;
    double wsum = 0.0;
    for (int n = 0; n < N; n++) {
        double w = 0.5 * (1.0 - cos(2.0 * PI * n / (double)N));
        re[n] = (re[n] - mean) * w;
        wsum += w;
    }
    fft_radix2(re, im, N);

    double df = fref / (double)N;
    double pk_in = -400.0, pk_sub = -400.0, f_sub = 0.0;
    for (int b = 1; b < N / 2; b++) {
        double f = b * df;
        if (f < 10e3) continue;
        double mag_phi = 2.0 * hypot(re[b], im[b]) / wsum;
        double beta = mag_phi * hcl_mag[b];
        double dbc = 20.0 * log10(fmax(beta * 0.5, 1e-20));
        if (f <= f_in_hi && dbc > pk_in) pk_in = dbc;
        if (dbc > pk_sub) { pk_sub = dbc; f_sub = f; }
    }
    *pk_in_out = pk_in; *pk_sub_out = pk_sub; *f_pk_sub_out = f_sub;
    free(dt); free(seq); free(re); free(im);
}

/* Paired Full-PLL Closed-Loop A/B Output Spectrum:
   Combines EXACT ideal 3rd-order MASH quantization + BSIM4 CP mismatch (static vs 15-bit LFSR)
   + pre-generated shared noise realizations (VCO + LPF + CP) on identical frequency grid! */
void eval_full_pll_ab(
    int K, int N, double f0, double fref, double t_rst, double i_nom, double n_div,
    const double *iup, const double *idn,
    const double *hcl_re, const double *hcl_im,
    const double *noise_re, const double *noise_im,
    double f_in_hi,
    double *out_stats /* [0..7]: pk_in_s, pk_sub_s, jit_s, pk_in_d, pk_sub_d, jit_d, iso_in_s, iso_in_d */
) {
    double *dt = (double*)malloc(N * sizeof(double));
    int *seq_s = (int*)malloc(N * sizeof(int));
    int *seq_d = (int*)malloc(N * sizeof(int));
    double *w  = (double*)malloc(N * sizeof(double));
    gen_mash_ideal_dt(K, N, f0, dt);
    gen_dem_seq(0, N, seq_s);
    gen_dem_seq(3, N, seq_d); /* Rev-4 15-bit spaced LFSR! */

    double wsum = 0.0, w2sum = 0.0;
    for (int n = 0; n < N; n++) {
        w[n] = 0.5 * (1.0 - cos(2.0 * PI * n / (double)N));
        wsum += w[n];
        w2sum += w[n] * w[n];
    }
    double Tref = 1.0 / fref;
    double df = fref / (double)N;

    for (int pass = 0; pass < 2; pass++) {
        int *seq = (pass == 0) ? seq_s : seq_d;
        double *re_tot = (double*)malloc(N * sizeof(double));
        double *im_tot = (double*)calloc(N, sizeof(double));
        double *re_iso = (double*)malloc(N * sizeof(double));
        double *im_iso = (double*)calloc(N, sizeof(double));
        double mu_t = 0.0, mu_i = 0.0;
        for (int n = 0; n < N; n++) {
            int k = seq[n];
            double iu = iup[k], id = idn[k];
            double q_act = iu * (t_rst + (dt[n] > 0.0 ? dt[n] : 0.0))
                         - id * (t_rst + (dt[n] < 0.0 ? -dt[n] : 0.0));
            double q_id  = i_nom * dt[n];
            /* Total PFD/CP phase error = ideal MASH dt + mismatch error */
            re_tot[n] = 2.0 * PI * q_act / (i_nom * Tref);
            re_iso[n] = 2.0 * PI * (q_act - q_id) / (i_nom * Tref);
            mu_t += re_tot[n]; mu_i += re_iso[n];
        }
        mu_t /= (double)N; mu_i /= (double)N;
        for (int n = 0; n < N; n++) {
            re_tot[n] = (re_tot[n] - mu_t) * w[n];
            re_iso[n] = (re_iso[n] - mu_i) * w[n];
        }
        fft_radix2(re_tot, im_tot, N);
        fft_radix2(re_iso, im_iso, N);

        double pk_in = -400.0, pk_sub = -400.0, iso_in = -400.0;
        double var_phi = 0.0;
        /* Scaling between coherent spur amplitude and noise bin amplitude:
           A pure tone beta*cos(2*pi*f*t) gives |X[b]| = (beta/2) * wsum -> spur dBc = 20*log10(2*|X|/wsum / 2) = 20*log10(|X|/wsum)
           Wait: for complex phase signal phi[n] = beta*cos(...), |FFT(phi*w)[b]| = 0.5*beta*wsum, so beta/2 = |FFT|/wsum!
           And for stationary noise with one-sided phase PSD S_phi(f) [rad^2/Hz],
           E[|FFT(phi*w)[b]|^2] = 0.5 * S_phi(f) * fs * w2sum => rms |X_n[b]| = sqrt(0.5 * S_phi * fref * w2sum).
           Pre-scaled noise_re[b], noise_im[b] are ALREADY in FFT-output units matching re_tot[b], im_tot[b]! */
        for (int b = 1; b < N / 2; b++) {
            double f = b * df;
            if (f < 10e3) continue;
            /* Apply closed-loop transfer H_cl(f) = N * G / (1 + G) to PFD/CP output! */
            double hr = hcl_re[b], hi = hcl_im[b];
            double pr = re_tot[b]*hr - im_tot[b]*hi + noise_re[b];
            double pi = re_tot[b]*hi + im_tot[b]*hr + noise_im[b];
            double amp = hypot(pr, pi);
            double dbc = 20.0 * log10(fmax(amp / wsum, 1e-20));
            if (f <= f_in_hi && dbc > pk_in) pk_in = dbc;
            if (dbc > pk_sub) pk_sub = dbc;
            /* Integrated phase variance over [10 kHz, 12.5 MHz] using exact Parseval ENBW normalization:
               One-sided power in bin b = 2 * |X[b]|^2 / (N * w2sum) -> wait: E[|X|^2] = 0.5*S_phi*fref*w2sum
               => S_phi*df = 2 * |X|^2 / (N * w2sum) [rad^2]! */
            var_phi += 2.0 * (pr*pr + pi*pi) / ((double)N * w2sum);

            /* Isolated CP-mismatch peak on exact same chip */
            double ir = re_iso[b]*hr - im_iso[b]*hi;
            double ii = re_iso[b]*hi + im_iso[b]*hr;
            double idbc = 20.0 * log10(fmax(hypot(ir, ii) / wsum, 1e-20));
            if (f <= f_in_hi && idbc > iso_in) iso_in = idbc;
        }
        double jit_ps = sqrt(var_phi) / (2.0 * PI * f0) * 1e12;
        if (pass == 0) {
            out_stats[0] = pk_in; out_stats[1] = pk_sub; out_stats[2] = jit_ps; out_stats[6] = iso_in;
        } else {
            out_stats[3] = pk_in; out_stats[4] = pk_sub; out_stats[5] = jit_ps; out_stats[7] = iso_in;
        }
        free(re_tot); free(im_tot); free(re_iso); free(im_iso);
    }
    free(dt); free(seq_s); free(seq_d); free(w);
}
"""

c_path = "/tmp/rev4_dem_kernel.c"
so_path = "/tmp/rev4_dem_kernel.so"
open(c_path, "w").write(C_SRC)
subprocess.run(["gcc", "-O3", "-shared", "-fPIC", c_path, "-o", so_path, "-lm"], check=True)
lib = ctypes.CDLL(so_path)

DBL_P = ctypes.POINTER(ctypes.c_double)
lib.eval_iso_chip.argtypes = [
    ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_double, ctypes.c_double,
    ctypes.c_double, ctypes.c_double, DBL_P, DBL_P, DBL_P, ctypes.c_double,
    DBL_P, DBL_P, DBL_P
]
lib.eval_full_pll_ab.argtypes = [
    ctypes.c_int, ctypes.c_int, ctypes.c_double, ctypes.c_double, ctypes.c_double,
    ctypes.c_double, ctypes.c_double, DBL_P, DBL_P, DBL_P, DBL_P, DBL_P, DBL_P,
    ctypes.c_double, DBL_P
]

N_FFT = 65536
DF = FREF / N_FFT
F_IN_HI = pn_tt_8["fbw_khz"] * 1e3  # Primary K=32/256 8:1 loop bandwidth
print(f"\n=== 2. Precomputing Per-Channel Rev-4 8:1 Closed-Loop Transfer & Noise PSD (N={N_FFT}, df={DF:.2f} Hz) ===", flush=True)

CHANNELS = [1, 3, 7, 32, 85, 127]
L_lin = 10.0 ** (L_WHITE_1M_DBC / 10.0)
ch_tf = {}
for K in CHANNELS:
    n_k = 16.0 + K / 256.0
    f0_k = n_k * FREF
    # Find exact per-channel f_BW
    prev_m = None; fbw_k = pn_tt_8["fbw_khz"] * 1e3
    for i in range(3001):
        ft = 10.0 ** (4.0 + 3.0 * i / 3000.0)
        Zt, _ = lpf_tf(ft, order=3, gear_hi=False)
        mt = abs((ICP_8_TT * Zt * KVCO_TT) / (1j * 2.0 * math.pi * ft * n_k))
        if prev_m is not None and prev_m >= 1.0 >= mt:
            fbw_k = ft; break
        prev_m = mt
    hcl_re = (ctypes.c_double * (N_FFT // 2))()
    hcl_im = (ctypes.c_double * (N_FFT // 2))()
    hcl_mag = (ctypes.c_double * (N_FFT // 2))()
    sphi_bg = [0.0] * (N_FFT // 2)
    for b in range(1, N_FFT // 2):
        f = b * DF
        Ztr, Sv = lpf_tf(f, order=3, gear_hi=False)
        G = (ICP_8_TT * Ztr * KVCO_TT) / (1j * 2.0 * math.pi * f * n_k)
        Hcl = (n_k * G) / (1.0 + G)
        Hhp = 1.0 / (1.0 + G)
        hcl_re[b] = Hcl.real; hcl_im[b] = Hcl.imag; hcl_mag[b] = abs(Hcl)
        in_cp = interp_log(cp_8_raw, f)
        Si_cp = (in_cp**2) * 0.048
        Lvco = L_lin * ((1e6/f)**2) * (1.0 + FC_VCO_NOM/f) * (abs(Hhp)**2)
        Llpf = 0.5 * Sv * ((KVCO_TT/f)**2) * (abs(Hhp)**2)
        Lcp  = 0.5 * Si_cp * ((2.0*math.pi/ICP_8_TT)**2) * (abs(Hcl)**2)
        sphi_bg[b] = 2.0 * (Lvco + Llpf + Lcp)
    ch_tf[K] = {"n_k": n_k, "f0_k": f0_k, "fbw_k": fbw_k,
                "hcl_re": hcl_re, "hcl_im": hcl_im, "hcl_mag": hcl_mag, "sphi_bg": sphi_bg}

# Compute exact Hann w2sum
w2sum = sum((0.5 * (1.0 - math.cos(2.0 * math.pi * n / N_FFT)))**2 for n in range(N_FFT))

# 2A. 200-Chip x 6-Channel Isolated CP-Mismatch Sweep (per-channel exact N_K, f0_K, H_cl,K!)
MODES = [(0, "static"), (1, "barrel"), (2, "lfsr5"), (3, "lfsr15")]
chips = mc_rev4["chips"]
i_nom_uA = mc_rev4["i_slice_nom_uA"]

def pct(arr, p):
    s = sorted(arr)
    idx = min(len(s)-1, max(0, int(math.ceil(p/100.0 * len(s))) - 1))
    return s[idx]

iso_summary = {}
pooled_iso = {mname: {"in": [], "sub": []} for _, mname in MODES}
for K in CHANNELS:
    tf = ch_tf[K]
    ch_d = {mname: {"in": [], "sub": []} for _, mname in MODES}
    for ch in chips:
        iu_c = (ctypes.c_double * 8)(*[x * 1e-6 for x in ch["iup_uA"]])
        id_c = (ctypes.c_double * 8)(*[x * 1e-6 for x in ch["idn_uA"]])
        for mid, mname in MODES:
            p_in = ctypes.c_double(); p_sub = ctypes.c_double(); f_sub = ctypes.c_double()
            lib.eval_iso_chip(K, N_FFT, mid, tf["f0_k"], FREF, TRST, i_nom_uA*1e-6, iu_c, id_c, tf["hcl_mag"], tf["fbw_k"],
                              ctypes.byref(p_in), ctypes.byref(p_sub), ctypes.byref(f_sub))
            ch_d[mname]["in"].append(p_in.value); ch_d[mname]["sub"].append(p_sub.value)
            pooled_iso[mname]["in"].append(p_in.value); pooled_iso[mname]["sub"].append(p_sub.value)
    iso_summary[str(K)] = {
        mname: {
            "in_med": round(pct(ch_d[mname]["in"], 50), 2), "in_p95": round(pct(ch_d[mname]["in"], 95), 2),
            "sub_med": round(pct(ch_d[mname]["sub"], 50), 2), "sub_p95": round(pct(ch_d[mname]["sub"], 95), 2),
        } for _, mname in MODES
    }
    win15_in  = sum(a < b for a, b in zip(ch_d["lfsr15"]["in"],  ch_d["static"]["in"])) / len(chips) * 100.0
    win15_sub = sum(a < b for a, b in zip(ch_d["lfsr15"]["sub"], ch_d["static"]["sub"])) / len(chips) * 100.0
    iso_summary[str(K)]["win15_vs_static_in_pct"]  = round(win15_in, 1)
    iso_summary[str(K)]["win15_vs_static_sub_pct"] = round(win15_sub, 1)
    iso_summary[str(K)]["f0_mhz"] = round(tf["f0_k"]/1e6, 3)
    iso_summary[str(K)]["fbw_khz"] = round(tf["fbw_k"]/1e3, 2)

pooled_res = {}
for _, mname in MODES:
    pooled_res[mname] = {
        "in_med": round(pct(pooled_iso[mname]["in"], 50), 2), "in_p95": round(pct(pooled_iso[mname]["in"], 95), 2),
        "sub_med": round(pct(pooled_iso[mname]["sub"], 50), 2), "sub_p95": round(pct(pooled_iso[mname]["sub"], 95), 2),
    }
pooled_res["win15_vs_static_in_pct"]  = round(sum(a < b for a, b in zip(pooled_iso["lfsr15"]["in"],  pooled_iso["static"]["in"])) / len(pooled_iso["static"]["in"]) * 100.0, 1)
pooled_res["win15_vs_static_sub_pct"] = round(sum(a < b for a, b in zip(pooled_iso["lfsr15"]["sub"], pooled_iso["static"]["sub"])) / len(pooled_iso["static"]["sub"]) * 100.0, 1)
pooled_res["barrel_worse_than_static_in_pct"] = round(sum(a > b for a, b in zip(pooled_iso["barrel"]["in"], pooled_iso["static"]["in"])) / len(pooled_iso["static"]["in"]) * 100.0, 1)
iso_summary["pooled"] = pooled_res

print("\n=== 2A. Isolated CP-Mismatch Sweep (200 BSIM4 chips x 6 ch, TT 8:1, slice-1 baseline, exact N_K/f0_K) ===", flush=True)
for k in [str(c) for c in CHANNELS] + ["pooled"]:
    d = iso_summary[k]
    print(f"  K={k:6s} | IN-BAND med/p95: stat={d['static']['in_med']}/{d['static']['in_p95']}, bar={d['barrel']['in_med']}/{d['barrel']['in_p95']}, 5b={d['lfsr5']['in_med']}/{d['lfsr5']['in_p95']}, 15b={d['lfsr15']['in_med']}/{d['lfsr15']['in_p95']} (15b win={d['win15_vs_static_in_pct']}%) | FULL-BAND med/p95: stat={d['static']['sub_med']}/{d['static']['sub_p95']}, 5b={d['lfsr5']['sub_med']}/{d['lfsr5']['sub_p95']}, 15b={d['lfsr15']['sub_med']}/{d['lfsr15']['sub_p95']}", flush=True)

# 2B. 2,400 Paired Full-PLL Closed-Loop A/B Runs (200 BSIM4 chips x 6 channels x 2 noise seeds, exact N_K/f0_K)
print("\n=== 2B. 2,400 Paired Full-PLL Closed-Loop A/B Validation (Static Slice-1 vs Rev-4 15-Bit LFSR) ===", flush=True)
ab_res = {}
for seed_idx, nseed in enumerate([20261, 20262]):
    rng = random.Random(nseed)
    # Unit-normal complex random bins scaled per-channel by exact sqrt(0.25 * sphi_bg_K * FREF * w2sum)
    u_re = [rng.gauss(0.0, 1.0) for _ in range(N_FFT // 2)]
    u_im = [rng.gauss(0.0, 1.0) for _ in range(N_FFT // 2)]
    seed_d = {}
    pool_s_in, pool_d_in, pool_s_sub, pool_d_sub = [], [], [], []
    for K in CHANNELS:
        tf = ch_tf[K]
        n_re = (ctypes.c_double * (N_FFT // 2))()
        n_im = (ctypes.c_double * (N_FFT // 2))()
        for b in range(1, N_FFT // 2):
            sig = math.sqrt(0.25 * tf["sphi_bg"][b] * FREF * w2sum)
            n_re[b] = u_re[b] * sig
            n_im[b] = u_im[b] * sig
        si, di, ss, ds, js, jd, isi, idi = [], [], [], [], [], [], [], []
        for ch in chips:
            iu_c = (ctypes.c_double * 8)(*[x * 1e-6 for x in ch["iup_uA"]])
            id_c = (ctypes.c_double * 8)(*[x * 1e-6 for x in ch["idn_uA"]])
            st_arr = (ctypes.c_double * 8)()
            lib.eval_full_pll_ab(K, N_FFT, tf["f0_k"], FREF, TRST, i_nom_uA*1e-6, tf["n_k"],
                                 iu_c, id_c, tf["hcl_re"], tf["hcl_im"], n_re, n_im, tf["fbw_k"], st_arr)
            si.append(st_arr[0]); ss.append(st_arr[1]); js.append(st_arr[2])
            di.append(st_arr[3]); ds.append(st_arr[4]); jd.append(st_arr[5])
            isi.append(st_arr[6]); idi.append(st_arr[7])
            pool_s_in.append(st_arr[0]); pool_d_in.append(st_arr[3])
            pool_s_sub.append(st_arr[1]); pool_d_sub.append(st_arr[4])
        seed_d[str(K)] = {
            "in_p95_static": round(pct(si, 95), 2), "in_p95_dem15": round(pct(di, 95), 2),
            "in_p95_gain_db": round(pct(si, 95) - pct(di, 95), 2),
            "in_med_static": round(pct(si, 50), 2), "in_med_dem15": round(pct(di, 50), 2),
            "sub_p95_static": round(pct(ss, 95), 2), "sub_p95_dem15": round(pct(ds, 95), 2),
            "sub_p95_gain_db": round(pct(ss, 95) - pct(ds, 95), 2),
            "sub_med_static": round(pct(ss, 50), 2), "sub_med_dem15": round(pct(ds, 50), 2),
            "jit_p95_static_ps": round(pct(js, 95), 2), "jit_p95_dem15_ps": round(pct(jd, 95), 2),
            "win_in_pct": round(sum(a < b for a, b in zip(di, si)) / len(chips) * 100.0, 1),
            "win_sub_pct": round(sum(a < b for a, b in zip(ds, ss)) / len(chips) * 100.0, 1),
        }
    seed_d["pooled"] = {
        "in_p95_static": round(pct(pool_s_in, 95), 2), "in_p95_dem15": round(pct(pool_d_in, 95), 2),
        "in_p95_gain_db": round(pct(pool_s_in, 95) - pct(pool_d_in, 95), 2),
        "in_med_static": round(pct(pool_s_in, 50), 2), "in_med_dem15": round(pct(pool_d_in, 50), 2),
        "sub_p95_static": round(pct(pool_s_sub, 95), 2), "sub_p95_dem15": round(pct(pool_d_sub, 95), 2),
        "sub_p95_gain_db": round(pct(pool_s_sub, 95) - pct(pool_d_sub, 95), 2),
        "sub_med_static": round(pct(pool_s_sub, 50), 2), "sub_med_dem15": round(pct(pool_d_sub, 50), 2),
        "win_in_pct": round(sum(a < b for a, b in zip(pool_d_in, pool_s_in)) / len(pool_s_in) * 100.0, 1),
        "win_sub_pct": round(sum(a < b for a, b in zip(pool_d_sub, pool_s_sub)) / len(pool_s_sub) * 100.0, 1),
    }
    ab_res[f"seed_{seed_idx+1}"] = seed_d

for k in [str(c) for c in CHANNELS] + ["pooled"]:
    s1 = ab_res["seed_1"][k]; s2 = ab_res["seed_2"][k]
    print(f"  K={k:6s} | FULL-PLL IN-BAND p95: {s1['in_p95_static']}->{s1['in_p95_dem15']} ({s1['in_p95_gain_db']:+.2f} / {s2['in_p95_gain_db']:+.2f} dB, win={s1['win_in_pct']}%) | FULL-BAND p95: {s1['sub_p95_static']}->{s1['sub_p95_dem15']} ({s1['sub_p95_gain_db']:+.2f} / {s2['sub_p95_gain_db']:+.2f} dB, win={s1['win_sub_pct']}%)", flush=True)

# 2B-sys. Systematic-Offset Sensitivity Check (+3.035% TT R+C common-mode UP/DN offset applied to all 8 slices, seed 1)
print(f"\n=== 2B-sys. Full-PLL A/B Sensitivity WITH +{SYS_MIS_TT*100:.2f}% Common-Mode Systematic UP/DN Offset (Seed 1) ===", flush=True)
ab_sys_res = {}
rng_sys = random.Random(20261)
u_re_s = [rng_sys.gauss(0.0, 1.0) for _ in range(N_FFT // 2)]
u_im_s = [rng_sys.gauss(0.0, 1.0) for _ in range(N_FFT // 2)]
ps_in_s, pd_in_s, ps_sub_s, pd_sub_s = [], [], [], []
for K in CHANNELS:
    tf = ch_tf[K]
    n_re = (ctypes.c_double * (N_FFT // 2))()
    n_im = (ctypes.c_double * (N_FFT // 2))()
    for b in range(1, N_FFT // 2):
        sig = math.sqrt(0.25 * tf["sphi_bg"][b] * FREF * w2sum)
        n_re[b] = u_re_s[b] * sig; n_im[b] = u_im_s[b] * sig
    si, di, ss, ds, js, jd = [], [], [], [], [], []
    for ch in chips:
        iu_c = (ctypes.c_double * 8)(*[x * (1.0 + 0.5*SYS_MIS_TT) * 1e-6 for x in ch["iup_uA"]])
        id_c = (ctypes.c_double * 8)(*[x * (1.0 - 0.5*SYS_MIS_TT) * 1e-6 for x in ch["idn_uA"]])
        st_arr = (ctypes.c_double * 8)()
        lib.eval_full_pll_ab(K, N_FFT, tf["f0_k"], FREF, TRST, i_nom_uA*1e-6, tf["n_k"],
                             iu_c, id_c, tf["hcl_re"], tf["hcl_im"], n_re, n_im, tf["fbw_k"], st_arr)
        si.append(st_arr[0]); ss.append(st_arr[1]); js.append(st_arr[2])
        di.append(st_arr[3]); ds.append(st_arr[4]); jd.append(st_arr[5])
        ps_in_s.append(st_arr[0]); pd_in_s.append(st_arr[3])
        ps_sub_s.append(st_arr[1]); pd_sub_s.append(st_arr[4])
    ab_sys_res[str(K)] = {
        "in_p95_static": round(pct(si, 95), 2), "in_p95_dem15": round(pct(di, 95), 2),
        "in_p95_gain_db": round(pct(si, 95) - pct(di, 95), 2),
        "sub_p95_static": round(pct(ss, 95), 2), "sub_p95_dem15": round(pct(ds, 95), 2),
        "sub_p95_gain_db": round(pct(ss, 95) - pct(ds, 95), 2),
        "jit_p95_static_ps": round(pct(js, 95), 2), "jit_p95_dem15_ps": round(pct(jd, 95), 2),
    }
ab_sys_res["pooled"] = {
    "in_p95_static": round(pct(ps_in_s, 95), 2), "in_p95_dem15": round(pct(pd_in_s, 95), 2),
    "in_p95_gain_db": round(pct(ps_in_s, 95) - pct(pd_in_s, 95), 2),
    "sub_p95_static": round(pct(ps_sub_s, 95), 2), "sub_p95_dem15": round(pct(pd_sub_s, 95), 2),
    "sub_p95_gain_db": round(pct(ps_sub_s, 95) - pct(pd_sub_s, 95), 2),
}
for k in [str(c) for c in CHANNELS] + ["pooled"]:
    d = ab_sys_res[k]
    print(f"  K={k:6s} (+3.04% sys) | IN-BAND p95: {d['in_p95_static']}->{d['in_p95_dem15']} ({d['in_p95_gain_db']:+.2f} dB) | FULL-BAND p95: {d['sub_p95_static']}->{d['sub_p95_dem15']} ({d['sub_p95_gain_db']:+.2f} dB)", flush=True)

# 2C. FFT Length Convergence (32k, 65k, 131k, 262k) on chip #0 at K=32/256
print("\n=== 2C. FFT Length Convergence (32k..262k) on Chip #0 (K=32/256) ===", flush=True)
conv_res = {}
ch0 = chips[0]
iu0 = (ctypes.c_double * 8)(*[x * 1e-6 for x in ch0["iup_uA"]])
id0 = (ctypes.c_double * 8)(*[x * 1e-6 for x in ch0["idn_uA"]])
for nfft in [32768, 65536, 131072, 262144]:
    hm = (ctypes.c_double * (nfft // 2))()
    df_n = FREF / nfft
    for b in range(1, nfft // 2):
        f = b * df_n
        Ztr, _ = lpf_tf(f, order=3, gear_hi=False)
        G = (ICP_8_TT * Ztr * KVCO_TT) / (1j * 2.0 * math.pi * f * N_DIV)
        hm[b] = abs((N_DIV * G) / (1.0 + G))
    cd = {"df_hz": round(df_n, 2), "enbw_hz": round(1.5 * df_n, 2)}
    for mid, mname in MODES:
        p_in = ctypes.c_double(); p_sub = ctypes.c_double(); f_sub = ctypes.c_double()
        lib.eval_iso_chip(32, nfft, mid, F0, FREF, TRST, i_nom_uA*1e-6, iu0, id0, hm, F_IN_HI,
                          ctypes.byref(p_in), ctypes.byref(p_sub), ctypes.byref(f_sub))
        cd[mname] = {"in_dbc": round(p_in.value, 2), "sub_dbc": round(p_sub.value, 2), "f_sub_khz": round(f_sub.value/1e3, 2)}
    conv_res[str(nfft)] = cd
    print(f"  N={nfft:6d} (df={df_n:6.1f} Hz): static={cd['static']['sub_dbc']}, barrel={cd['barrel']['sub_dbc']}, 5b={cd['lfsr5']['sub_dbc']} (@{cd['lfsr5']['f_sub_khz']}k), 15b={cd['lfsr15']['sub_dbc']} dBc", flush=True)

final = {
    "params": {
        "kvco_tt_mhz_v": KVCO_TT/1e6, "kvco_ff_mhz_v": KVCO_FF/1e6, "kvco_ss_mhz_v": KVCO_SS/1e6,
        "L_white_1M_dbc_hz": L_WHITE_1M_DBC, "fc_vco_nom_khz": FC_VCO_NOM/1e3,
        "icp_hi_uA": ICP_HI_TT*1e6, "icp_4_uA": ICP_4_TT*1e6, "icp_8_uA": ICP_8_TT*1e6,
        "f_bw_8to1_khz": pn_tt_8["fbw_khz"], "n_fft": N_FFT, "df_hz": round(DF, 2),
    },
    "phase_noise": {
        "tt_hi": pn_tt_hi, "tt_4to1": pn_tt_4, "tt_8to1": pn_tt_8, "tt_intn": pn_tt_int,
        "ff_hi": pn_ff_hi, "ff_4to1": pn_ff_4, "ff_8to1": pn_ff_8,
        "ss_hi": pn_ss_hi, "ss_4to1": pn_ss_4, "ss_8to1": pn_ss_8,
        "fc_sensitivity": fc_sens,
    },
    "isolated_200x6": iso_summary,
    "full_pll_ab_2400": ab_res,
    "full_pll_ab_with_sys_offset_seed1": ab_sys_res,
    "fft_convergence": conv_res,
}
json.dump(final, open(OUT_JSON, "w"), indent=2)
print(f"\nSaved -> {OUT_JSON}", flush=True)
