#!/usr/bin/env python3
"""
Exact Rev-4 TT cb=2 (V_ctrl=0.913 V) BSIM4 .noise -> calibrated 8-node TRNOISE
+ DC PSRR on vco_diff4_rc.spice (true extresist R+C: 1,407 R + 1,044 C),
and consolidate rev4_vco_rc_fine.json + rev4_lpf_rc.json -> rev4_vco_lpf_rc.json.
"""
import json, math, os, re, subprocess

OUT_JSON = "sim/journal/results/rev4_vco_lpf_rc.json"

def run_ng(name, sp):
    p = f"/tmp/rev4_cb2_{name}.spice"
    open(p, "w").write(sp)
    r = subprocess.run(["ngspice", "-b", p], capture_output=True, text=True)
    return r.stdout

def extract_rises(path, vth=0.90):
    ts, vs = [], []
    for l in open(path):
        p = l.split()
        if len(p) >= 2:
            try: ts.append(float(p[0])); vs.append(float(p[1]))
            except ValueError: pass
    edges = []
    for i in range(1, len(vs)):
        if vs[i-1] < vth <= vs[i]:
            edges.append(ts[i-1] + (vth - vs[i-1]) / (vs[i] - vs[i-1]) * (ts[i] - ts[i-1]))
    return edges

tt_cb = 2
tt_vl = 0.9130
b0, b1, b2 = 0.0, 1.8, 0.0

sp_bnoise = f"""
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" tt
.include "sim/vco/vco_diff4.spice"
.temp 27
.options sparse gmin=1e-11
Vdd vdd 0 DC 1.8
Vss vss 0 DC 0
Vvc vctrl 0 DC {tt_vl:.4f} AC 1
Vcb0 cb0 0 DC {b0}
Vcb1 cb1 0 DC {b1}
Vcb2 cb2 0 DC {b2}
Xbias vctrl cb0 cb1 cb2 vbp vbn vdd vss vco_bias
Vcm vin_cm 0 DC 0.90 AC 0
Xcell vin_cm vin_cm outp outn vbp vbn vdd vss vco_delay_cell
Vp_p outp 0 DC 0.90 AC 0
Vp_n outn 0 DC 0.90 AC 0
Hp op_i 0 Vp_p 1
Hn on_i 0 Vp_n 1
.control
  set filetype=ascii
  set wr_singlescale
  noise v(op_i) Vvc dec 15 1k 100Meg
  setplot noise1
  wrdata sim/journal/results/rev4_vco_cell_inoise_se_cb2.txt onoise_spectrum
  noise v(op_i,on_i) Vvc dec 15 1k 100Meg
  setplot noise3
  wrdata sim/journal/results/rev4_vco_cell_inoise_diff_cb2.txt onoise_spectrum
  quit
.endc
.end
"""
run_ng("bnoise", sp_bnoise)
pts_se = [tuple(map(float, l.split()[:2])) for l in open("sim/journal/results/rev4_vco_cell_inoise_se_cb2.txt") if len(l.split())>=2]
pts_df = [tuple(map(float, l.split()[:2])) for l in open("sim/journal/results/rev4_vco_cell_inoise_diff_cb2.txt") if len(l.split())>=2]
i_se_th = pts_se[-1][1]
i_df_th = pts_df[-1][1]
# Extract 1/f corner of single-ended current noise
fc_inoise = None
for f, val in pts_se:
    if val <= i_se_th * math.sqrt(2.0):
        fc_inoise = f
        break
NT = 50e-12
NA = i_se_th / math.sqrt(2.0 * NT)
print(f"BSIM4 .noise @ cb=2, Vctrl={tt_vl:.4f} V: i_se_th={i_se_th*1e12:.3f} pA/rtHz, i_diff_th={i_df_th*1e12:.3f} pA/rtHz, fc_i~{fc_inoise/1e3 if fc_inoise else 0:.1f} kHz -> TRNOISE NA={NA*1e6:.4f} uA (NT=50 ps)", flush=True)

rc_txt = open("sim/journal/rc_pex/vco_diff4_rc.spice").read()
def find_node(prefix):
    m = re.findall(rf"\b({re.escape(prefix)}(?:\.t\d+)?)\b", rc_txt)
    return m[0] if m else prefix
n1p_nd = find_node("xstg2.inp")
n1n_nd = find_node("xstg2.inn")
n3p_nd = find_node("xstg4.inp")
n3n_nd = find_node("xstg4.inn")

tr_runs = []
for seed_idx, rndseed in enumerate([101, 202]):
    clk_path = f"/tmp/rev4_vco_rc_cb2_tr_s{seed_idx}.txt"
    sp_tr = f"""
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" tt
.include "sim/journal/rc_pex/vco_diff4_rc.spice"
.temp 27
.options reltol=2e-3 vntol=1e-5 abstol=1e-11
Vdd vdd 0 DC 1.8
Vss vss 0 DC 0
Vvc vctrl 0 DC {tt_vl:.4f}
Vcb0 cb0 0 DC {b0}
Vcb1 cb1 0 DC {b1}
Vcb2 cb2 0 DC {b2}
Xvco vctrl cb0 cb1 cb2 clk_out i_p i_n q_p q_n vdd vss vco_diff4
Cload clk_out 0 20f
In1p xvco.{n1p_nd} 0 DC 0 TRNOISE({NA:.5e} 50p 0 0 0 0 0)
In1n xvco.{n1n_nd} 0 DC 0 TRNOISE({NA:.5e} 50p 0 0 0 0 0)
In2p q_p           0 DC 0 TRNOISE({NA:.5e} 50p 0 0 0 0 0)
In2n q_n           0 DC 0 TRNOISE({NA:.5e} 50p 0 0 0 0 0)
In3p xvco.{n3p_nd} 0 DC 0 TRNOISE({NA:.5e} 50p 0 0 0 0 0)
In3n xvco.{n3n_nd} 0 DC 0 TRNOISE({NA:.5e} 50p 0 0 0 0 0)
In4p i_p           0 DC 0 TRNOISE({NA:.5e} 50p 0 0 0 0 0)
In4n i_n           0 DC 0 TRNOISE({NA:.5e} 50p 0 0 0 0 0)
.ic v(i_p)=1.71 v(i_n)=0.09 v(q_p)=0.90 v(q_n)=0.90
.save v(clk_out) i(Vdd)
.control
  set num_threads=3
  set rndseed={rndseed}
  set filetype=ascii
  set wr_singlescale
  tran 40p 1.10u 50n 40p uic
  meas tran iavg avg i(Vdd) from=100n to=1.05u
  let pmw = -iavg * 1.8 * 1e3
  echo "PMW_TR $&pmw"
  wrdata {clk_path} v(clk_out)
  quit
.endc
.end
"""
    out_tr = run_ng(f"tr_s{seed_idx}", sp_tr)
    pmw = 0.0
    for l in out_tr.splitlines():
        if l.startswith("PMW_TR"): pmw = float(l.split()[1])
    edges = extract_rises(clk_path, 0.90)
    Ts = [edges[i+1] - edges[i] for i in range(len(edges)-1)]
    T0 = sum(Ts) / len(Ts); f0 = 1.0 / T0
    sig_T = math.sqrt(sum((t - T0)**2 for t in Ts) / len(Ts))
    c2c = math.sqrt(sum((Ts[i+1] - Ts[i])**2 for i in range(len(Ts)-1)) / (len(Ts)-1))
    c_vals = []
    for K in (4, 8, 16):
        dTk = [edges[i+K] - edges[i] for i in range(len(edges)-K)]
        mK = sum(dTk) / len(dTk)
        c_vals.append(sum((x - mK)**2 for x in dTk) / len(dTk) / (K * T0))
    c_s = sorted(c_vals)[1]
    L1M = 10.0 * math.log10(c_s * (f0 / 1e6)**2)
    fom = L1M - 20.0 * math.log10(f0 / 1e6) + 10.0 * math.log10(pmw)
    tr_runs.append({
        "seed": rndseed, "n_cycles": len(Ts), "f0_mhz": round(f0/1e6, 3),
        "p_mw": round(pmw, 3), "sigma_T_ps": round(sig_T*1e12, 3),
        "sigma_c2c_ps": round(c2c*1e12, 3), "c_s": c_s,
        "L_white_1M_dbc_hz": round(L1M, 2), "vco_fom_dbc_hz": round(fom, 2),
    })
    print(f"TRNOISE cb=2 seed={rndseed} ({len(Ts)} cyc): f0={f0/1e6:.2f} MHz, P={pmw:.2f} mW, sig_T={sig_T*1e12:.3f} ps, L(1M)={L1M:.2f} dBc/Hz, VCO_FoM={fom:.2f} dBc/Hz", flush=True)

dc_psrr = {}
for vd in [1.62, 1.80, 1.98]:
    vth = vd * 0.5
    sp_p = f"""
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" tt
.include "sim/journal/rc_pex/vco_diff4_rc.spice"
.temp 27
.options reltol=3e-3 vntol=2e-5 abstol=1e-11
Vdd avdd 0 DC {vd}
Vss avss 0 DC 0
Vvc vctrl 0 DC {tt_vl:.4f}
Vcb0 cb0 0 DC 0
Vcb1 cb1 0 DC {vd}
Vcb2 cb2 0 DC 0
Xvco vctrl cb0 cb1 cb2 clk_out i_p i_n q_p q_n avdd avss vco_diff4
Cload clk_out 0 20f
.ic v(i_p)={vd*0.95} v(i_n)=0.09 v(q_p)={vth} v(q_n)={vth}
.control
  set num_threads=3
  tran 25p 90n uic
  meas tran t1 when v(clk_out)={vth} rise=5 td=15n
  meas tran t2 when v(clk_out)={vth} rise=20 td=15n
  let fm = 15/(t2-t1)/1e6
  echo "PSRR_DC $&fm"
  quit
.endc
.end
"""
    for l in run_ng(f"psrr_{vd}", sp_p).splitlines():
        if l.startswith("PSRR_DC"): dc_psrr[f"{vd:.2f}"] = round(float(l.split()[1]), 3)
kvdd_stat = (dc_psrr["1.98"] - dc_psrr["1.62"]) / 0.36
print(f"VCO R+C DC PSRR (cb=2): 1.62V={dc_psrr['1.62']}, 1.80V={dc_psrr['1.80']}, 1.98V={dc_psrr['1.98']} MHz -> K_VDD={kvdd_stat:.1f} MHz/V", flush=True)

vco_fine = json.load(open("sim/journal/results/rev4_vco_rc_fine.json"))
lpf_rc = json.load(open("sim/journal/results/rev4_lpf_rc.json"))

out = {
    "vco_fine_rc": vco_fine,
    "vco_noise_rc_cb2": {
        "cb": tt_cb, "vctrl_V": tt_vl,
        "bsim4_i_se_th_pA_rtHz": round(i_se_th * 1e12, 3),
        "bsim4_i_diff_th_pA_rtHz": round(i_df_th * 1e12, 3),
        "bsim4_i_se_fc_khz": round(fc_inoise / 1e3, 1) if fc_inoise else None,
        "trnoise_NA_uA": round(NA * 1e6, 4), "trnoise_NT_ps": 50.0,
        "runs": tr_runs,
        "L_white_1M_mean_dbc_hz": round(sum(r["L_white_1M_dbc_hz"] for r in tr_runs)/len(tr_runs), 2),
        "vco_fom_mean_dbc_hz": round(sum(r["vco_fom_dbc_hz"] for r in tr_runs)/len(tr_runs), 2),
        "psrr_dc": dc_psrr, "kvdd_static_mhz_v": round(kvdd_stat, 2),
    },
    "lpf_rc": lpf_rc,
}
json.dump(out, open(OUT_JSON, "w"), indent=2)
print(f"Saved -> {OUT_JSON}")
