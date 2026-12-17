#!/usr/bin/env python3
"""
Rev-4 True extresist R+C Post-Layout Block Verification (Part 1):
  1. vco_diff4_rc.spice (1,407 R + 1,044 C): 8-band PVT tuning (TT/FF/SS),
     exact locked operating points (cb, V_ctrl, K_VCO, P_VCO, SS f_max),
     DC PSRR.
  2. Rigorous BSIM4 .noise on Rev-4 delay cell + bias -> calibrated 8-node
     TRNOISE on vco_diff4_rc.spice (2 independent seeds, 400+ cycles each)
     -> L_white(1 MHz), sigma_T, c, VCO FoM.
  3. lpf_gear_rc.spice (86 R + 70 C): True R+C AC |Z(25 MHz)| across TT/FF/SS.
Outputs: sim/journal/results/rev4_vco_lpf_rc.json
"""
import json, math, os, re, subprocess

OUT_JSON = "sim/journal/results/rev4_vco_lpf_rc.json"
os.makedirs("sim/journal/results", exist_ok=True)

def run_ng(name, sp):
    p = f"/tmp/rev4_b1_{name}.spice"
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

results = {}

# ============================================================================
# 1. VCO True R+C 8-Band PVT Tuning (TT, FF, SS)
# ============================================================================
print("=== 1. vco_diff4_rc.spice (True extresist R+C) 8-Band PVT Tuning ===", flush=True)
vco_pvt = {}
for corner, temp, vdd in [("tt", 27, 1.80), ("ff", -40, 1.98), ("ss", 85, 1.62)]:
    vth = vdd * 0.5
    lines = [
        f'.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" {corner}',
        '.include "sim/journal/rc_pex/vco_diff4_rc.spice"',
        f".temp {temp}",
        ".options reltol=3e-3 vntol=2e-5 abstol=1e-11",
        f"Vdd vdd 0 DC {vdd}",
        "Vss vss 0 DC 0",
        "Vvc vctrl 0 DC 0.78",
        "Vcb0 cb0 0 DC 0",
        "Vcb1 cb1 0 DC 0",
        "Vcb2 cb2 0 DC 0",
        "Xvco vctrl cb0 cb1 cb2 clk_out i_p i_n q_p q_n vdd vss vco_diff4",
        "Cload clk_out 0 20f",
        f".ic v(i_p)={vdd*0.95} v(i_n)=0.09 v(q_p)={vth} v(q_n)={vth}",
        ".control",
        "  set num_threads=3",
    ]
    for cb in range(8):
        lines += [
            f"  alter Vcb0 = {vdd if (cb & 1) else 0}",
            f"  alter Vcb1 = {vdd if (cb & 2) else 0}",
            f"  alter Vcb2 = {vdd if (cb & 4) else 0}",
        ]
        for vc in [0.35, 0.55, 0.78, 1.05, 1.35]:
            lines += [
                f"  alter Vvc = {vc}",
                "  tran 25p 85n uic",
                f"  meas tran t1 when v(clk_out)={vth} rise=4 td=12n",
                f"  meas tran t2 when v(clk_out)={vth} rise=12 td=12n",
                "  meas tran iavg avg i(Vdd) from=12n to=85n",
                "  let f = 8/(t2-t1)/1e6",
                f"  let pmw = -iavg*{vdd}*1e3",
                f'  echo "VCO_RC {corner} cb={cb} vc={vc} f=$&f P=$&pmw"',
            ]
    lines += ["  quit", ".endc", ".end"]
    out = run_ng(f"vco_{corner}", "\n".join(lines))
    bands = {}
    for l in out.splitlines():
        if l.startswith("VCO_RC "):
            ps = l.split()
            cb = int(ps[2].split("=")[1])
            vc = ps[3].split("=")[1]
            fv = ps[4].split("=")[1]
            pv = ps[5].split("=")[1]
            bands.setdefault(str(cb), {})[vc] = {
                "f_mhz": round(float(fv), 3) if fv else None,
                "p_mw": round(float(pv), 4) if pv else None,
            }
    best_cb, best_err = None, 1e9
    for cb in range(8):
        d = bands[str(cb)]
        f78 = d["0.78"]["f_mhz"]
        f55 = d["0.55"]["f_mhz"]
        f105 = d["1.05"]["f_mhz"]
        if f55 and f105 and f55 <= 403.125 <= f105:
            err = abs((f78 or 0) - 403.125)
            if err < best_err:
                best_err = err; best_cb = cb
    d = bands[str(best_cb)]
    vcs = [0.35, 0.55, 0.78, 1.05, 1.35]
    fs = [d[f"{v}"]["f_mhz"] for v in vcs]
    v_lock, kv_403 = None, None
    for i in range(len(vcs)-1):
        if fs[i] and fs[i+1] and fs[i] <= 403.125 <= fs[i+1]:
            v_lock = vcs[i] + (403.125 - fs[i]) / (fs[i+1] - fs[i]) * (vcs[i+1] - vcs[i])
            kv_403 = (fs[i+1] - fs[i]) / (vcs[i+1] - vcs[i])
            break
    f_max_all = bands["7"]["1.35"]["f_mhz"]
    f_min_all = next((bands[str(c)]["0.35"]["f_mhz"] for c in range(8) if bands[str(c)]["0.35"]["f_mhz"]), None)
    vco_pvt[corner] = {
        "bands": bands,
        "opt_cb": best_cb,
        "v_lock_403": round(v_lock, 4) if v_lock else None,
        "kvco_403_mhz_v": round(kv_403, 2) if kv_403 else None,
        "p_mw_at_0p78": d["0.78"]["p_mw"],
        "f_max_cb7_1p35_mhz": f_max_all,
        "f_min_0p35_mhz": f_min_all,
    }
    print(f"  [{corner.upper()}] opt_cb={best_cb}, V_lock(403.125)={v_lock:.4f} V, Kvco={kv_403:.1f} MHz/V, P(0.78V)={d['0.78']['p_mw']:.2f} mW, f_max(cb=7,1.35V)={f_max_all:.1f} MHz", flush=True)

results["vco_pvt_rc"] = vco_pvt

# ============================================================================
# 2. Exact BSIM4 .noise on Rev-4 Delay Cell + Bias at TT opt_cb & V_lock
#    + Calibrated 8-Node TRNOISE on vco_diff4_rc.spice (2 seeds) + PSRR!
# ============================================================================
tt_cb = vco_pvt["tt"]["opt_cb"]
tt_vl = vco_pvt["tt"]["v_lock_403"]
b0 = 1.8 if (tt_cb & 1) else 0.0
b1 = 1.8 if (tt_cb & 2) else 0.0
b2 = 1.8 if (tt_cb & 4) else 0.0
print(f"\n=== 2. BSIM4 .noise & Calibrated TRNOISE on vco_diff4_rc (cb={tt_cb}, Vctrl={tt_vl:.4f} V) ===", flush=True)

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
  wrdata sim/journal/results/rev4_vco_cell_inoise_se.txt onoise_spectrum
  noise v(op_i,on_i) Vvc dec 15 1k 100Meg
  setplot noise3
  wrdata sim/journal/results/rev4_vco_cell_inoise_diff.txt onoise_spectrum
  quit
.endc
.end
"""
run_ng("bnoise", sp_bnoise)
pts_se = [tuple(map(float, l.split()[:2])) for l in open("sim/journal/results/rev4_vco_cell_inoise_se.txt") if len(l.split())>=2]
pts_df = [tuple(map(float, l.split()[:2])) for l in open("sim/journal/results/rev4_vco_cell_inoise_diff.txt") if len(l.split())>=2]
i_se_th = pts_se[-1][1]
i_df_th = pts_df[-1][1]
NT = 50e-12
NA = i_se_th / math.sqrt(2.0 * NT)
print(f"  BSIM4 .noise @ Vctrl={tt_vl:.4f} V: i_se_th={i_se_th*1e12:.3f} pA/rtHz, i_diff_th={i_df_th*1e12:.3f} pA/rtHz -> TRNOISE NA={NA*1e6:.4f} uA (NT=50 ps)", flush=True)

rc_txt = open("sim/journal/rc_pex/vco_diff4_rc.spice").read()
def find_node(prefix):
    m = re.findall(rf"\b({re.escape(prefix)}(?:\.t\d+)?)\b", rc_txt)
    return m[0] if m else prefix
n1p_nd = find_node("xstg2.inp")
n1n_nd = find_node("xstg2.inn")
n3p_nd = find_node("xstg4.inp")
n3n_nd = find_node("xstg4.inn")
print(f"  TRNOISE injection nodes in vco_diff4_rc: {n1p_nd}, {n1n_nd}, q_p, q_n, {n3p_nd}, {n3n_nd}, i_p, i_n", flush=True)

tr_runs = []
for seed_idx, rndseed in enumerate([101, 202]):
    clk_path = f"/tmp/rev4_vco_rc_tr_s{seed_idx}.txt"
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
    print(f"  TRNOISE seed={rndseed} ({len(Ts)} cyc): f0={f0/1e6:.2f} MHz, P={pmw:.2f} mW, sig_T={sig_T*1e12:.3f} ps, L(1M)={L1M:.2f} dBc/Hz, VCO_FoM={fom:.2f} dBc/Hz", flush=True)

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
Vcb0 cb0 0 DC {vd if (tt_cb&1) else 0}
Vcb1 cb1 0 DC {vd if (tt_cb&2) else 0}
Vcb2 cb2 0 DC {vd if (tt_cb&4) else 0}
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
print(f"  VCO R+C DC PSRR: 1.62V={dc_psrr['1.62']}, 1.80V={dc_psrr['1.80']}, 1.98V={dc_psrr['1.98']} MHz -> K_VDD={kvdd_stat:.1f} MHz/V", flush=True)

results["vco_noise_rc"] = {
    "cb": tt_cb, "vctrl_V": tt_vl,
    "bsim4_i_se_th_pA_rtHz": round(i_se_th * 1e12, 3),
    "bsim4_i_diff_th_pA_rtHz": round(i_df_th * 1e12, 3),
    "trnoise_NA_uA": round(NA * 1e6, 4), "trnoise_NT_ps": 50.0,
    "runs": tr_runs,
    "L_white_1M_mean_dbc_hz": round(sum(r["L_white_1M_dbc_hz"] for r in tr_runs)/len(tr_runs), 2),
    "vco_fom_mean_dbc_hz": round(sum(r["vco_fom_dbc_hz"] for r in tr_runs)/len(tr_runs), 2),
    "psrr_dc": dc_psrr, "kvdd_static_mhz_v": round(kvdd_stat, 2),
}

# ============================================================================
# 3. LPF True R+C AC Impedance |Z(25 MHz)| across TT/FF/SS
# ============================================================================
print("\n=== 3. lpf_gear_rc.spice (True extresist R+C) AC |Z(25 MHz)| ===", flush=True)
lpf_rc = {}
for corner, temp, vdd in [("tt", 27, 1.80), ("ff", -40, 1.98), ("ss", 85, 1.62)]:
    sp_ac = f"""
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" {corner}
.include "sim/journal/rc_pex/lpf_gear_rc.spice"
.temp {temp}
.options sparse gmin=1e-11
Vdd vdd 0 DC {vdd}
Vss vss 0 DC 0
Iin 0 vcp DC 0 AC 1
Vgh  gh  0 DC {vdd}
Vghb ghb 0 DC 0
Xlpf vcp vctrl gh ghb vdd vss lpf_gear_3rd
Rdc vctrl 0 1G
.control
  ac dec 20 10k 100Meg
  meas ac z_hi_25m find vm(vctrl) at=25Meg
  alter Vgh = 0
  alter Vghb = {vdd}
  ac dec 20 10k 100Meg
  meas ac z_lo_25m find vm(vctrl) at=25Meg
  let att = 20*log10(z_lo_25m / z_hi_25m)
  echo "LPF_RC {corner} z_hi=$&z_hi_25m z_lo=$&z_lo_25m att=$&att"
  quit
.endc
.end
"""
    for l in run_ng(f"lpf_{corner}", sp_ac).splitlines():
        if l.startswith("LPF_RC "):
            ps = l.split()
            zhi = float(ps[2].split("=")[1]); zlo = float(ps[3].split("=")[1]); att = float(ps[4].split("=")[1])
            lpf_rc[corner] = {"z_hi_25m_ohm": round(zhi, 2), "z_lo_25m_ohm": round(zlo, 2), "atten_25m_db": round(att, 3)}
            print(f"  [{corner.upper()}] |Z_HI(25M)|={zhi:.1f} Ohm -> |Z_LO(25M)|={zlo:.1f} Ohm ({att:.2f} dB)", flush=True)

results["lpf_rc"] = lpf_rc
json.dump(results, open(OUT_JSON, "w"), indent=2)
print(f"\nSaved -> {OUT_JSON}", flush=True)
