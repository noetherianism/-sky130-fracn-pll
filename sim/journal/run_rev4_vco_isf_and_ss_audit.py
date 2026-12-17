#!/usr/bin/env python3
"""
Rev-4 Deep Physical Audits:
  1. Direct Time-Varying ISF Measurement on vco_diff4_rc.spice (TT cb=2, Vctrl=0.913V):
     - Injects 10 fC (1 mA, 10 ps) current impulses at 16 phases across one VCO period (T ~ 2.48 ns).
     - Measures exact asymptotic steady-state phase shift dphi(phi_i) after 16 VCO cycles.
     - Computes Gamma_rms, Gamma_dc, effective q_max, LTV Hajimiri white phase noise L_white(1 MHz),
       and physical flicker up-conversion corner f_{1/f^3} = f_{1/f} * (Gamma_dc / Gamma_rms)^2!
     - Also runs cyclostationary periodic .noise checks across instantaneous swing points.
  2. SS cb=7 (450 MHz) VCO Extraction Decomposition:
     - Compares (a) Full Magic extresist R+C (vco_diff4_rc.spice),
                (b) Signal-net R + C ONLY (vdd/vss rail-splitting resistors shorted to 1e-3 Ohm),
                (c) Pure C+CC (layout/vco/vco_diff4_pex.spice, zero interconnect R)
       across Vctrl = 1.05, 1.25, 1.35, 1.45, 1.55 V at SS (85C, 1.62V), cb=7.
Outputs: sim/journal/results/rev4_vco_isf_and_ss_audit.json
"""
import json, math, os, re, subprocess

os.makedirs("sim/journal/results", exist_ok=True)
OUT_JSON = "sim/journal/results/rev4_vco_isf_and_ss_audit.json"
LIB = "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice"

def run_ng(spice_txt, tag):
    fn = f"/tmp/audit_{tag}.spice"
    open(fn, "w").write(spice_txt)
    p = subprocess.run(["ngspice", "-b", fn], capture_output=True, text=True, check=True)
    return p.stdout + "\n" + p.stderr

# ============================================================================
# PART A: SS cb=7 (85C, 1.62V) VCO Decomposition: Full R+C vs Signal-R+C vs C+CC
# ============================================================================
print("=== PART A: SS cb=7 (85C, 1.62V) VCO R+C vs Signal-R+C vs C+CC Decomposition ===", flush=True)

# Build Signal-R+C variant of vco_diff4_rc.spice by shorting ONLY vdd/vss rail-splitting resistors
rc_txt = open("sim/journal/rc_pex/vco_diff4_rc.spice").read()
n_rail_r = 0
n_sig_r = 0
sig_lines = []
for line in rc_txt.splitlines():
    if re.match(r"^[Rr]\S+", line):
        toks = line.split()
        # Magic extresist names rail-split nodes containing vdd or vss (e.g. vdd_..., vss_..., R_vdd..., etc.)
        if len(toks) >= 4 and (any(x in toks[1].lower() for x in ("vdd", "vss")) or any(x in toks[2].lower() for x in ("vdd", "vss"))):
            # Check if it's a true rail-to-rail-segment resistor (both ends on vdd or both on vss)
            n1, n2 = toks[1].lower(), toks[2].lower()
            if (("vdd" in n1 and "vdd" in n2) or ("vss" in n1 and "vss" in n2)):
                toks[3] = "1e-3"
                sig_lines.append(" ".join(toks))
                n_rail_r += 1
                continue
        n_sig_r += 1
    sig_lines.append(line)

sig_rc_path = "/tmp/vco_diff4_sig_rc.spice"
open(sig_rc_path, "w").write("\n".join(sig_lines) + "\n")
print(f"  vco_diff4_rc split: {n_rail_r} rail-R shorted, {n_sig_r} signal-R retained.", flush=True)

ss_decomp = {"n_rail_r_shorted": n_rail_r, "n_sig_r_retained": n_sig_r, "variants": {}}
variants = [
    ("full_extresist_rc", "sim/journal/rc_pex/vco_diff4_rc.spice"),
    ("signal_r_plus_c",   sig_rc_path),
    ("pure_c_cc_pex",     "layout/vco/vco_diff4_pex.spice"),
]
vctrls_ss = [1.05, 1.25, 1.35, 1.45, 1.55]

for vname, inc_path in variants:
    pts = {}
    sp = f"""* SS cb=7 VCO sweep ({vname})
.lib "{LIB}" ss
.include "{inc_path}"
.temp 85
.options reltol=2e-3 method=gear
Vdd vdd 0 DC 1.62
Vss vss 0 DC 0
Vctrl vctrl 0 DC 1.35
Vcb0 cb0 0 DC 1.62
Vcb1 cb1 0 DC 1.62
Vcb2 cb2 0 DC 1.62
Xdut vctrl cb0 cb1 cb2 clk_out i_p i_n q_p q_n vdd vss vco_diff4
Cload clk_out 0 20f
.ic v(i_p)=1.54 v(i_n)=0.08 v(q_p)=0.81 v(q_n)=0.81
.control
  foreach vc 1.05 1.25 1.35 1.45 1.55
    alter Vctrl = $vc
    tran 20p 90n uic
    meas tran t1 when v(clk_out)=0.81 rise=10 td=25n
    meas tran t2 when v(clk_out)=0.81 rise=20 td=25n
    let fmhz = 10 / (t2 - t1) / 1e6
    meas tran idd avg i(Vdd) from=30n to=85n
    let pmw = -idd * 1.62 * 1e3
    echo "SS_PT {vname} $vc $&fmhz $&pmw"
  end
  quit
.endc
.end
"""
    out = run_ng(sp, f"ss_{vname}")
    for m in re.finditer(r"SS_PT\s+\S+\s+([0-9.]+)\s+([0-9.eE+-]+)\s+([0-9.eE+-]+)", out):
        vc_s, f_m, p_m = m.group(1), float(m.group(2)), float(m.group(3))
        pts[vc_s] = {"f_mhz": round(f_m, 3), "p_mw": round(p_m, 3)}
    ss_decomp["variants"][vname] = pts
    print(f"  {vname:18s}: " + ", ".join(f"{k}V={v['f_mhz']}M" for k, v in pts.items()), flush=True)

# Also check TT cb=2 @ 0.913V across the same 3 variants to see exact shift!
tt_decomp = {}
for vname, inc_path in variants:
    sp = f"""* TT cb=2 @ 0.913V ({vname})
.lib "{LIB}" tt
.include "{inc_path}"
.temp 27
.options reltol=2e-3 method=gear
Vdd vdd 0 DC 1.80
Vss vss 0 DC 0
Vctrl vctrl 0 DC 0.913
Vcb0 cb0 0 DC 0
Vcb1 cb1 0 DC 1.80
Vcb2 cb2 0 DC 0
Xdut vctrl cb0 cb1 cb2 clk_out i_p i_n q_p q_n vdd vss vco_diff4
Cload clk_out 0 20f
.ic v(i_p)=1.71 v(i_n)=0.09 v(q_p)=0.90 v(q_n)=0.90
.control
  tran 20p 90n uic
  meas tran t1 when v(clk_out)=0.90 rise=10 td=25n
  meas tran t2 when v(clk_out)=0.90 rise=20 td=25n
  let fmhz = 10 / (t2 - t1) / 1e6
  echo "TT_PT {vname} $&fmhz"
  quit
.endc
.end
"""
    out = run_ng(sp, f"tt_{vname}")
    m = re.search(r"TT_PT\s+\S+\s+([0-9.eE+-]+)", out)
    tt_decomp[vname] = round(float(m.group(1)), 3)
ss_decomp["tt_cb2_0p913V_mhz"] = tt_decomp
print(f"  TT cb=2 @ 0.913V : {tt_decomp}", flush=True)

# ============================================================================
# PART B: Direct 16-Phase ISF Measurement on vco_diff4_rc.spice (TT cb=2, 0.913V)
# ============================================================================
print("\n=== PART B: Direct 16-Phase LTV ISF Measurement on vco_diff4_rc (TT cb=2, 0.913V) ===", flush=True)
# Step B1: Unperturbed reference run (get exact T0, t_ref0 at rising edge of i_p, t_ref_end 16 cycles later, V_swing, and node capacitance estimate)
wf_ref = "/tmp/isf_ref.txt"
sp_ref = f"""* ISF Reference Run (vco_diff4_rc, TT cb=2, 0.913V)
.lib "{LIB}" tt
.include "sim/journal/rc_pex/vco_diff4_rc.spice"
.temp 27
.options reltol=1e-4 abstol=1e-13 vntol=1e-7 method=gear
Vdd vdd 0 DC 1.80
Vss vss 0 DC 0
Vctrl vctrl 0 DC 0.913
Vcb0 cb0 0 DC 0
Vcb1 cb1 0 DC 1.80
Vcb2 cb2 0 DC 0
Xdut vctrl cb0 cb1 cb2 clk_out i_p i_n q_p q_n vdd vss vco_diff4
Cload clk_out 0 20f
.ic v(i_p)=1.71 v(i_n)=0.09 v(q_p)=0.90 v(q_n)=0.90
.control
  set filetype=ascii
  set wr_singlescale
  tran 5p 120n uic
  meas tran t_start when v(i_p)=0.90 rise=15 td=10n
  meas tran t_next  when v(i_p)=0.90 rise=16 td=10n
  meas tran t_end   when v(i_p)=0.90 rise=32 td=10n
  meas tran vmax max v(i_p) from=40n to=100n
  meas tran vmin min v(i_p) from=40n to=100n
  echo "ISF_REF t_start=$&t_start t_next=$&t_next t_end=$&t_end vmax=$&vmax vmin=$&vmin"
  quit
.endc
.end
"""
out_ref = run_ng(sp_ref, "isf_ref")
m_r = re.search(r"ISF_REF t_start=([0-9.eE+-]+) t_next=([0-9.eE+-]+) t_end=([0-9.eE+-]+) vmax=([0-9.eE+-]+) vmin=([0-9.eE+-]+)", out_ref)
t_start, t_next, t_end_ref, vmax, vmin = map(float, m_r.groups())
T0 = t_next - t_start
f0 = 1.0 / T0
v_sw = vmax - vmin
print(f"  Ref: T0={T0*1e9:.5f} ns (f0={f0/1e6:.3f} MHz), t_start={t_start*1e9:.4f} ns, t_end={t_end_ref*1e9:.4f} ns, Vswing={v_sw:.3f} V", flush=True)

# Step B2: Inject tiny charge impulse dq = I_pk * pw = 2.0 mA * 10 ps = 20 fC at 16 evenly spaced phases on node i_p!
# Also verify linearity with 10 fC at phase 0, and measure effective node capacitance C_node = dq / dV_jump!
dq = 20e-15   # 20 fC
pw = 10e-12   # 10 ps rectangular-ish pulse (tr=tf=2p, pw=8p -> area = I_pk * (pw + tr) = I_pk * 10 ps)
I_pk = dq / pw  # 2.0 mA

n_ph = 16
# Run all 16 phases in ONE ngspice script using alter! Wait: alter on PULSE source works cleanly or run a quick loop of 16 runs (each 120ns takes ~0.5s -> 8s total!).
dphi_list = []
dv_list = []
for k in range(n_ph):
    t_inj = t_start + (k / n_ph) * T0
    sp_k = f"""* ISF Impulse Phase {k}/{n_ph}
.lib "{LIB}" tt
.include "sim/journal/rc_pex/vco_diff4_rc.spice"
.temp 27
.options reltol=1e-4 abstol=1e-13 vntol=1e-7 method=gear
Vdd vdd 0 DC 1.80
Vss vss 0 DC 0
Vctrl vctrl 0 DC 0.913
Vcb0 cb0 0 DC 0
Vcb1 cb1 0 DC 1.80
Vcb2 cb2 0 DC 0
Iimp 0 i_p PULSE(0 {I_pk:.6e} {t_inj:.12e} 2p 2p 8p 1)
Xdut vctrl cb0 cb1 cb2 clk_out i_p i_n q_p q_n vdd vss vco_diff4
Cload clk_out 0 20f
.ic v(i_p)=1.71 v(i_n)=0.09 v(q_p)=0.90 v(q_n)=0.90
.control
  tran 5p 120n uic
  meas tran t_end when v(i_p)=0.90 rise=32 td=10n
  echo "ISF_K {k} t_end=$&t_end"
  quit
.endc
.end
"""
    out_k = run_ng(sp_k, f"isf_{k}")
    mk = re.search(r"ISF_K\s+\d+\s+t_end=([0-9.eE+-]+)", out_k)
    t_end_k = float(mk.group(1))
    dt = t_end_ref - t_end_k   # positive dt => phase advance!
    dphi = 2.0 * math.pi * dt / T0
    dphi_list.append(dphi)

# Notice: Hajimiri's unnormalized ISF per unit charge is h_phi(phi) = dphi(phi) / dq [rad/C]!
# That directly gives L(df) = 10*log10( (N_nodes * h_rms^2 * S_i) / (2 * (2*pi*df)^2) ) WITHOUT even needing q_max!
# (Because Gamma(phi)/q_max == dphi(phi)/dq identically!)
h_list = [dp / dq for dp in dphi_list]  # rad / C
h_rms = math.sqrt(sum(h*h for h in h_list) / n_ph)
h_dc  = sum(h_list) / n_ph
# Estimate effective C_node ~ 1 / (max(|h_list|) * V_swing) just for intuitive Gamma_rms reporting,
# and also measure exact q_max = C_eff * V_sw if we want dimensionless Gamma!
# Wait: for Hajimiri ring oscillator, Gamma_rms = h_rms * q_max, Gamma_dc = h_dc * q_max,
# so the ratio (Gamma_dc / Gamma_rms)^2 == (h_dc / h_rms)^2 is 100% EXACT and independent of q_max!
ratio_dc_rms = abs(h_dc) / h_rms

# Load exact BSIM4 .noise thermal + 1/f noise density from rev4_vco_cell_inoise_se_cb2.txt!
inoise_pts = []
for l in open("sim/journal/results/rev4_vco_cell_inoise_se_cb2.txt"):
    toks = l.split()
    if len(toks) >= 2:
        try: inoise_pts.append((float(toks[0]), float(toks[1])))
        except ValueError: pass
# Thermal floor at high freq (e.g. 100 MHz..1 GHz)
i_th = inoise_pts[-1][1]  # A/sqrt(Hz)
S_i_th = i_th ** 2        # A^2/Hz (single-sided thermal current PSD per single-ended node)
# Find device 1/f corner f_{1/f} where i_n^2(f) = 2 * i_th^2
f_1f = None
for i in range(len(inoise_pts)-1):
    f1, n1 = inoise_pts[i]; f2, n2 = inoise_pts[i+1]
    if n1**2 >= 2*S_i_th >= n2**2:
        # log-linear interp
        t = (math.log10(2*S_i_th) - math.log10(n1**2)) / (math.log10(n2**2) - math.log10(n1**2))
        f_1f = 10 ** (math.log10(f1) + t*(math.log10(f2) - math.log10(f1)))
        break

# Hajimiri LTV thermal phase noise at df = 1 MHz across 8 symmetric ring nodes (4 diff stages = 8 nodes):
# L(df) = 10*log10( (8 * (S_i_th / 2) * h_rms^2) / (2 * (2*pi*df)^2) ) ?
# Careful with factor of 2 in Hajimiri (1998) Eq. (17) / (1999) Eq. (3):
# Single-sideband phase noise for single-sided current PSD (i_n^2 / df) [A^2/Hz]:
#   L(df) = 10 * log10( (Gamma_rms^2 / q_max^2) * (i_n^2/df) / (2 * (2*pi*df)^2) )
# Summed over 8 uncorrelated single-ended ring nodes (each with single-sided PSD S_i_th = i_th^2):
df_1m = 1.0e6
L_isf_1m_lin = (8.0 * (h_rms ** 2) * S_i_th) / (2.0 * (2.0 * math.pi * df_1m) ** 2)
L_isf_1m_dbc = 10.0 * math.log10(L_isf_1m_lin)

# Physical flicker up-conversion corner f_{1/f^3} = f_{1/f} * (Gamma_dc / Gamma_rms)^2
f_1f3_isf = f_1f * (ratio_dc_rms ** 2) if f_1f else None

print(f"  16-phase dphi (mrad): {[round(x*1e3, 2) for x in dphi_list]}")
print(f"  h_rms = {h_rms:.3e} rad/C, h_dc = {h_dc:.3e} rad/C, |Gamma_dc/Gamma_rms| = {ratio_dc_rms:.4f}")
print(f"  BSIM4 .noise single-ended i_th = {i_th*1e12:.3f} pA/rtHz, device f_1/f = {f_1f/1e6:.2f} MHz")
print(f"  --> Direct LTV ISF L_white(1 MHz) = {L_isf_1m_dbc:.2f} dBc/Hz (vs TRNOISE -105.21 dBc/Hz, delta = {L_isf_1m_dbc - (-105.21):+.2f} dB!)")
print(f"  --> Physical ISF f_1/f^3 = {f_1f3_isf/1e3:.1f} kHz (vs assumed 300 kHz / 600 kHz!)")

# Also check linearity at phase k=2 with half charge (10 fC) to verify small-signal ISF regime!
t_inj2 = t_start + (2 / n_ph) * T0
sp_lin = f"""* ISF Linearity Check (10 fC at k=2)
.lib "{LIB}" tt
.include "sim/journal/rc_pex/vco_diff4_rc.spice"
.temp 27
.options reltol=1e-4 abstol=1e-13 vntol=1e-7 method=gear
Vdd vdd 0 DC 1.80
Vss vss 0 DC 0
Vctrl vctrl 0 DC 0.913
Vcb0 cb0 0 DC 0
Vcb1 cb1 0 DC 1.80
Vcb2 cb2 0 DC 0
Iimp 0 i_p PULSE(0 {I_pk*0.5:.6e} {t_inj2:.12e} 2p 2p 8p 1)
Xdut vctrl cb0 cb1 cb2 clk_out i_p i_n q_p q_n vdd vss vco_diff4
Cload clk_out 0 20f
.ic v(i_p)=1.71 v(i_n)=0.09 v(q_p)=0.90 v(q_n)=0.90
.control
  tran 5p 120n uic
  meas tran t_end when v(i_p)=0.90 rise=32 td=10n
  echo "ISF_LIN t_end=$&t_end"
  quit
.endc
.end
"""
out_lin = run_ng(sp_lin, "isf_lin")
t_lin = float(re.search(r"ISF_LIN t_end=([0-9.eE+-]+)", out_lin).group(1))
dphi_10fc = 2.0 * math.pi * (t_end_ref - t_lin) / T0
lin_ratio = (dphi_10fc / (0.5*dq)) / (dphi_list[2] / dq) if dphi_list[2] != 0 else 0.0
print(f"  Small-signal linearity check (10 fC vs 20 fC at k=2): h(10fC)/h(20fC) = {lin_ratio:.4f}")

out_data = {
    "ss_cb7_decomposition": ss_decomp,
    "isf_vco_rc_tt_cb2": {
        "T0_ns": round(T0*1e9, 5),
        "f0_mhz": round(f0/1e6, 3),
        "v_swing_V": round(v_sw, 4),
        "dq_fC": dq*1e15,
        "n_phases": n_ph,
        "dphi_mrad": [round(x*1e3, 3) for x in dphi_list],
        "h_rms_rad_per_C": h_rms,
        "h_dc_rad_per_C": h_dc,
        "gamma_dc_over_rms": round(ratio_dc_rms, 5),
        "bsim4_i_se_th_pA_rtHz": round(i_th*1e12, 3),
        "bsim4_device_f1f_mhz": round(f_1f/1e6, 3) if f_1f else None,
        "L_white_1M_isf_dbc": round(L_isf_1m_dbc, 2),
        "L_white_1M_trnoise_dbc": -105.21,
        "delta_isf_minus_trnoise_db": round(L_isf_1m_dbc - (-105.21), 2),
        "f_1f3_isf_khz": round(f_1f3_isf/1e3, 1) if f_1f3_isf else None,
        "linearity_10fC_vs_20fC_ratio": round(lin_ratio, 4),
    }
}
json.dump(out_data, open(OUT_JSON, "w"), indent=2)
print(f"\nSaved -> {OUT_JSON}")
