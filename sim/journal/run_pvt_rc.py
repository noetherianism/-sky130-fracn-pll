#!/usr/bin/env python3
"""
Journal Verification 6D: Full R+C PEX vs C-only PEX & PVT Corner Signoff
Corners: TT (27C, 1.80V), FF (-40C, 1.98V), SS (85C, 1.62V)
Blocks: vco_diff4_rc, cp_gear_rc, lpf_gear_rc, mmd_8to31_rc
"""
import os, re, subprocess, json

OUT_DIR = "sim/journal/results"
os.makedirs(OUT_DIR, exist_ok=True)

CORNERS = [
    ("TT_27C_1p80V",  "tt",  27, 1.80),
    ("FF_m40C_1p98V", "ff", -40, 1.98),
    ("SS_85C_1p62V",  "ss",  85, 1.62),
]

def run_ng(name, spice):
    p_file = f"{OUT_DIR}/tmp_{name}.spice"
    open(p_file, "w").write(spice)
    res = subprocess.run(["ngspice", "-b", p_file], capture_output=True, text=True)
    os.remove(p_file)
    return res.stdout

results = {"vco_rc_vs_c": {}, "vco_pvt": {}, "cp_pvt": {}, "lpf_rc_ac": {}, "mmd_pvt": {}}

# 1. VCO: C-only PEX vs Full R+C PEX at TT 27C + PVT Tuning Range (Full R+C PEX)
for tag, inc in [("C_only_PEX", "layout/vco/vco_diff4_pex.spice"), ("Full_RC_PEX", "sim/journal/rc_pex/vco_diff4_rc.spice")]:
    sp = f"""
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" tt
.include "{inc}"
.temp 27
.options reltol=2e-3 vntol=1e-5 abstol=1e-11 method=gear
Vdd vdd 0 DC 1.8
Vss vss 0 DC 0
Vvc vctrl 0 DC 0.83
Xvco vctrl clk_out i_p i_n q_p q_n vdd vss vco_diff4
Cload clk_out 0 20f
.ic v(i_p)=1.71 v(i_n)=0.09 v(q_p)=0.90 v(q_n)=0.90
.control
  foreach vc 0.70 0.83 0.96
    alter Vvc = $vc
    tran 20p 100n uic
    meas tran t1 when v(clk_out)=0.90 rise=5 td=25n
    meas tran t2 when v(clk_out)=0.90 rise=25 td=25n
    let f = 20/(t2-t1)/1e6
    echo "VCO_CMP $vc $&f"
  end
  quit
.endc
.end
"""
    out = run_ng(f"vco_{tag}", sp)
    pts = {}
    for l in out.splitlines():
        if l.startswith("VCO_CMP"):
            _, vc, f = l.split()
            pts[float(vc)] = float(f)
    kvco = (pts[0.96] - pts[0.70]) / 0.26
    results["vco_rc_vs_c"][tag] = {"f_0p70": pts[0.70], "f_0p83": pts[0.83], "f_0p96": pts[0.96], "kvco_mhz_v": kvco}

for cname, lib, temp, vdd in CORNERS:
    vth = vdd / 2.0
    sp = f"""
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" {lib}
.include "sim/journal/rc_pex/vco_diff4_rc.spice"
.temp {temp}
.options reltol=2e-3 vntol=1e-5 abstol=1e-11 method=gear
Vdd vdd 0 DC {vdd}
Vss vss 0 DC 0
Vvc vctrl 0 DC 0.83
Xvco vctrl clk_out i_p i_n q_p q_n vdd vss vco_diff4
Cload clk_out 0 20f
.ic v(i_p)={vdd*0.95:.2f} v(i_n)={vdd*0.05:.2f} v(q_p)={vth:.2f} v(q_n)={vth:.2f}
.control
  foreach vc 0.35 0.83 1.35
    alter Vvc = $vc
    tran 20p 130n uic
    meas tran t1 when v(clk_out)={vth:.3f} rise=4 td=30n
    meas tran t2 when v(clk_out)={vth:.3f} rise=19 td=30n
    let f = 15/(t2-t1)/1e6
    meas tran idd avg i(Vdd) from=40n to=110n
    let p = -idd * {vdd} * 1e3
    echo "VCO_PVT $vc $&f $&p"
  end
  quit
.endc
.end
"""
    out = run_ng(f"vco_pvt_{cname}", sp)
    pts = {}
    for l in out.splitlines():
        if l.startswith("VCO_PVT"):
            _, vc, f, p = l.split()
            pts[float(vc)] = (float(f), float(p))
    results["vco_pvt"][cname] = {
        "f_min_mhz": pts[0.35][0], "f_nom_mhz": pts[0.83][0], "f_max_mhz": pts[1.35][0],
        "p_nom_mw": pts[0.83][1], "covers_400mhz": (pts[0.35][0] < 375.0 and pts[1.35][0] > 450.0)
    }

# 2. CP Gear-Shifting across PVT (Full R+C PEX)
for cname, lib, temp, vdd in CORNERS:
    sp = f"""
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" {lib}
.include "sim/journal/rc_pex/cp_gear_rc.spice"
.temp {temp}
Vdd vdd 0 DC {vdd}
Vss vss 0 DC 0
Vvc vc 0 DC {vdd*0.46:.3f}
Vup up 0 DC {vdd}
Vupb upb 0 DC 0
Vdn dn 0 DC 0
Vdnb dnb 0 DC {vdd}
Vgh gh 0 DC {vdd}
Vghb ghb 0 DC 0
Xcp up upb dn dnb gh ghb vc vdd vss cp_gear_20u_2p5u
.control
  op
  let iup_hi = i(Vvc)*1e6
  let p_hi = -i(Vdd)*{vdd}*1e6
  alter Vup = 0
  alter Vupb = {vdd}
  alter Vdn = {vdd}
  alter Vdnb = 0
  op
  let idn_hi = -i(Vvc)*1e6
  alter Vgh = 0
  alter Vghb = {vdd}
  op
  let idn_lo = -i(Vvc)*1e6
  let p_lo = -i(Vdd)*{vdd}*1e6
  alter Vup = {vdd}
  alter Vupb = 0
  alter Vdn = 0
  alter Vdnb = {vdd}
  op
  let iup_lo = i(Vvc)*1e6
  echo "CP_PVT $&iup_hi $&idn_hi $&iup_lo $&idn_lo $&p_hi $&p_lo"
  quit
.endc
.end
"""
    out = run_ng(f"cp_pvt_{cname}", sp)
    for l in out.splitlines():
        if l.startswith("CP_PVT"):
            vals = [float(x) for x in l.split()[1:]]
            results["cp_pvt"][cname] = {
                "iup_hi_uA": vals[0], "idn_hi_uA": vals[1],
                "iup_lo_uA": vals[2], "idn_lo_uA": vals[3],
                "ratio": (vals[0]+vals[1])/(vals[2]+vals[3]),
                "mis_hi_pct": 100*abs(vals[0]-vals[1])/(0.5*(vals[0]+vals[1])),
                "mis_lo_pct": 100*abs(vals[2]-vals[3])/(0.5*(vals[2]+vals[3])),
                "p_hi_uW": vals[4], "p_lo_uW": vals[5]
            }

# 3. LPF Full R+C PEX AC Impedance (Gear-HI vs Gear-LO at TT)
sp_lpf = """
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" tt
.include "sim/journal/rc_pex/lpf_gear_rc.spice"
.temp 27
Vdd vdd 0 DC 1.8
Vss vss 0 DC 0
Vgh1 gh1 0 DC 1.8
Vghb1 ghb1 0 DC 0
Iin1 0 vcp1 DC 0 AC 1
Rdc1 vcp1 0 1G
Xlpf1 vcp1 vctrl1 gh1 ghb1 vdd vss lpf_gear_3rd

Vgh0 gh0 0 DC 0
Vghb0 ghb0 0 DC 1.8
Iin0 0 vcp0 DC 0 AC 1
Rdc0 vcp0 0 1G
Xlpf0 vcp0 vctrl0 gh0 ghb0 vdd vss lpf_gear_3rd
.control
  ac dec 20 10k 100Meg
  meas ac zhi_100k find vm(vctrl1) at=100k
  meas ac zhi_1m   find vm(vctrl1) at=1Meg
  meas ac zhi_10m  find vm(vctrl1) at=10Meg
  meas ac zhi_25m  find vm(vctrl1) at=25Meg
  meas ac zlo_100k find vm(vctrl0) at=100k
  meas ac zlo_1m   find vm(vctrl0) at=1Meg
  meas ac zlo_10m  find vm(vctrl0) at=10Meg
  meas ac zlo_25m  find vm(vctrl0) at=25Meg
  echo "LPF_AC $&zhi_100k $&zhi_1m $&zhi_10m $&zhi_25m $&zlo_100k $&zlo_1m $&zlo_10m $&zlo_25m"
  quit
.endc
.end
"""
out_lpf = run_ng("lpf_rc", sp_lpf)
for l in out_lpf.splitlines():
    if l.startswith("LPF_AC"):
        v = [float(x) for x in l.split()[1:]]
        results["lpf_rc_ac"] = {
            "Z_HI_Ohm": {"100k": v[0], "1M": v[1], "10M": v[2], "25M": v[3]},
            "Z_LO_Ohm": {"100k": v[4], "1M": v[5], "10M": v[6], "25M": v[7]},
        }

# 4. MMD Full R+C PEX across PVT @ 400 MHz (test N=13, 15, 16, 18)
for cname, lib, temp, vdd in CORNERS:
    vth = vdd / 2.0
    mmd_res = {}
    for n_val in [13, 15, 16, 18]:
        bits = [(n_val >> b) & 1 for b in range(5)]
        sp = f"""
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" {lib}
.include "sim/journal/rc_pex/mmd_8to31_rc.spice"
.temp {temp}
.options reltol=3e-3 vntol=2e-5 abstol=1e-11 method=gear
Vdd vdd 0 DC {vdd}
Vss vss 0 DC 0
Vclk clk 0 PULSE(0 {vdd} 0.5n 100p 100p 1.15n 2.5n)
Vp0 p0 0 DC {bits[0]*vdd}
Vp1 p1 0 DC {bits[1]*vdd}
Vp2 p2 0 DC {bits[2]*vdd}
Vp3 p3 0 DC {bits[3]*vdd}
Vp4 p4 0 DC {bits[4]*vdd}
Xmmd clk p0 p1 p2 p3 p4 fb vdd vss mmd_8to31
Cload fb 0 15f
.control
  tran 50p 260n uic
  meas tran t1 when v(fb)={vth:.3f} rise=2 td=40n
  meas tran t2 when v(fb)={vth:.3f} rise=5 td=40n
  let ratio = ((t2 - t1) / 3) / 2.5e-9
  echo "MMD_PVT $&ratio"
  quit
.endc
.end
"""
        out = run_ng(f"mmd_{cname}_{n_val}", sp)
        r_meas = None
        for l in out.splitlines():
            if l.startswith("MMD_PVT"):
                r_meas = float(l.split()[1])
        mmd_res[str(n_val)] = r_meas
    results["mmd_pvt"][cname] = mmd_res

json.dump(results, open(f"{OUT_DIR}/pvt_rc_signoff.json", "w"), indent=2)
print(json.dumps(results, indent=2))
