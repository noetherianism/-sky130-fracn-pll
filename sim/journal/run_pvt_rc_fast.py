#!/usr/bin/env python3
"""
Journal Verification 6D (Fast Single-Load per Corner):
Full R+C PEX (rthresh 1) vs C-only PEX & PVT Corner Signoff (TT / FF / SS)
Loads sky130.lib.spice ONCE per corner -> finishes all 4 blocks x 3 corners in < 90s!
"""
import os, subprocess, json

OUT_DIR = "sim/journal/results"
os.makedirs(OUT_DIR, exist_ok=True)

CORNERS = [
    ("TT_27C_1p80V",  "tt",  27, 1.80),
    ("FF_m40C_1p98V", "ff", -40, 1.98),
    ("SS_85C_1p62V",  "ss",  85, 1.62),
]

def run_ng(name, spice):
    p = f"{OUT_DIR}/tmp_fast_{name}.spice"
    open(p, "w").write(spice)
    r = subprocess.run(["ngspice", "-b", p], capture_output=True, text=True)
    os.remove(p)
    return r.stdout

results = {"vco_rc_vs_c": {}, "vco_pvt_rc": {}, "cp_pvt_rc": {}, "lpf_rc_ac": {}, "mmd_pvt_rc": {}}

# 1. C-only PEX vs Full R+C PEX delta on VCO (TT 27C 1.80V) + LPF Full R+C AC impedance (ONE ngspice call!)
sp_cmp = """
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" tt
.include "layout/vco/vco_diff4_pex.spice"
.include "sim/journal/rc_pex/lpf_gear_rc.spice"
.temp 27
.options reltol=3e-3 vntol=2e-5 abstol=1e-11
Vdd vdd 0 DC 1.8
Vss vss 0 DC 0
Vvc vc 0 DC 0.83
Xvco vc clk ip in qp qn vdd vss vco_diff4
Cload clk 0 20f
.ic v(ip)=1.71 v(in)=0.09 v(qp)=0.90 v(qn)=0.90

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

  foreach vcv 0.70 0.83 0.96
    alter Vvc = $vcv
    tran 30p 85n uic
    meas tran t1 when v(clk)=0.90 rise=4 td=25n
    meas tran t2 when v(clk)=0.90 rise=19 td=25n
    let f = 15/(t2-t1)/1e6
    echo "VCO_C $vcv $&f"
  end
  quit
.endc
.end
"""
out_cmp = run_ng("cmp_c_lpf", sp_cmp)
vc_c = {}
for l in out_cmp.splitlines():
    if l.startswith("LPF_AC"):
        v = [float(x) for x in l.split()[1:]]
        results["lpf_rc_ac"] = {
            "Z_HI_Ohm": {"100k": v[0], "1M": v[1], "10M": v[2], "25M": v[3]},
            "Z_LO_Ohm": {"100k": v[4], "1M": v[5], "10M": v[6], "25M": v[7]},
        }
    elif l.startswith("VCO_C"):
        _, vc, f = l.split()
        vc_c[float(vc)] = float(f)
results["vco_rc_vs_c"]["C_only_PEX"] = {
    "f_0p70": vc_c[0.70], "f_0p83": vc_c[0.83], "f_0p96": vc_c[0.96],
    "kvco_mhz_v": (vc_c[0.96] - vc_c[0.70]) / 0.26
}

# 2. ONE single ngspice invocation per PVT corner combining VCO_RC + CP_RC + MMD_RC!
for cname, lib, temp, vdd in CORNERS:
    vth = vdd / 2.0
    vco_pts_cmd = ""
    vc_list = "0.35 0.70 0.83 0.96 1.35" if lib == "tt" else "0.35 0.83 1.35"
    sp = f"""
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" {lib}
.include "sim/journal/rc_pex/vco_diff4_rc.spice"
.include "sim/journal/rc_pex/cp_gear_rc.spice"
.include "sim/journal/rc_pex/mmd_8to31_rc.spice"
.temp {temp}
.options reltol=3e-3 vntol=2e-5 abstol=1e-11 gmin=1e-10

* VCO Full R+C PEX
Vdd_v vdd_v 0 DC {vdd}
Vss_v vss_v 0 DC 0
Vvc vc 0 DC 0.83
Xvco vc clk_v ip in qp qn vdd_v vss_v vco_diff4
Cload_v clk_v 0 20f
.ic v(ip)={vdd*0.95:.2f} v(in)={vdd*0.05:.2f} v(qp)={vth:.2f} v(qn)={vth:.2f}

* CP Full R+C PEX (independent rails)
Vdd_c vdd_c 0 DC {vdd}
Vss_c vss_c 0 DC 0
Vvc_c vc_c 0 DC {vdd*0.46:.3f}
Vup up 0 DC {vdd}
Vupb upb 0 DC 0
Vdn dn 0 DC 0
Vdnb dnb 0 DC {vdd}
Vgh gh 0 DC {vdd}
Vghb ghb 0 DC 0
Xcp up upb dn dnb gh ghb vc_c vdd_c vss_c cp_gear_20u_2p5u

* MMD Full R+C PEX @ 400 MHz (N=13, 15, 16, 18 via alter!)
Vdd_m vdd_m 0 DC {vdd}
Vss_m vss_m 0 DC 0
Vclk_m clk_m 0 PULSE(0 {vdd} 0.5n 100p 100p 1.15n 2.5n)
Vp0 p0 0 DC 0
Vp1 p1 0 DC 0
Vp2 p2 0 DC 0
Vp3 p3 0 DC 0
Vp4 p4 0 DC {vdd}
Xmmd clk_m p0 p1 p2 p3 p4 fb_m vdd_m vss_m mmd_8to31
Cload_m fb_m 0 15f

.control
  * --- A) CP Full R+C PEX (save scalars via set across tran plots!) ---
  tran 200p 20n uic
  meas tran iup_hi avg i(Vvc_c) from=12n to=19n
  meas tran idd_hi avg i(Vdd_c) from=12n to=19n
  let iup_hi_u = iup_hi*1e6
  let p_hi_u = -idd_hi*{vdd}*1e6
  set s_iup_hi = "$&iup_hi_u"
  set s_p_hi   = "$&p_hi_u"

  alter Vup = 0
  alter Vupb = {vdd}
  alter Vdn = {vdd}
  alter Vdnb = 0
  tran 200p 20n uic
  meas tran idn_hi avg i(Vvc_c) from=12n to=19n
  let idn_hi_u = -idn_hi*1e6
  set s_idn_hi = "$&idn_hi_u"

  alter Vgh = 0
  alter Vghb = {vdd}
  tran 200p 20n uic
  meas tran idn_lo avg i(Vvc_c) from=12n to=19n
  meas tran idd_lo avg i(Vdd_c) from=12n to=19n
  let idn_lo_u = -idn_lo*1e6
  let p_lo_u = -idd_lo*{vdd}*1e6
  set s_idn_lo = "$&idn_lo_u"
  set s_p_lo   = "$&p_lo_u"

  alter Vup = {vdd}
  alter Vupb = 0
  alter Vdn = 0
  alter Vdnb = {vdd}
  tran 200p 20n uic
  meas tran iup_lo avg i(Vvc_c) from=12n to=19n
  let iup_lo_u = iup_lo*1e6
  set s_iup_lo = "$&iup_lo_u"
  echo "CP_RC $s_iup_hi $s_idn_hi $s_iup_lo $s_idn_lo $s_p_hi $s_p_lo"

  * --- B) VCO Full R+C PEX Tuning Range ---
  foreach vcv {vc_list}
    alter Vvc = $vcv
    tran 35p 105n uic
    meas tran t1 when v(clk_v)={vth:.3f} rise=2 td=20n
    meas tran t2 when v(clk_v)={vth:.3f} rise=10 td=20n
    let f = 8/(t2-t1)/1e6
    meas tran iddv avg i(Vdd_v) from=30n to=95n
    let pv = -iddv*{vdd}*1e3
    echo "VCO_RC $vcv $&f $&pv"
  end

  * --- C) MMD Full R+C PEX @ 400 MHz (N = 13, 15, 16, 18) ---
  * N=16 (10000)
  alter Vp0 = 0
  alter Vp1 = 0
  alter Vp2 = 0
  alter Vp3 = 0
  alter Vp4 = {vdd}
  tran 60p 200n uic
  meas tran m1 when v(fb_m)={vth:.3f} rise=2 td=30n
  meas tran m2 when v(fb_m)={vth:.3f} rise=4 td=30n
  let r16 = ((m2 - m1) / 2) / 2.5e-9
  echo "MMD_RC 16 $&r16"

  * N=15 (01111)
  alter Vp0 = {vdd}
  alter Vp1 = {vdd}
  alter Vp2 = {vdd}
  alter Vp3 = {vdd}
  alter Vp4 = 0
  tran 60p 200n uic
  meas tran m1 when v(fb_m)={vth:.3f} rise=2 td=30n
  meas tran m2 when v(fb_m)={vth:.3f} rise=4 td=30n
  let r15 = ((m2 - m1) / 2) / 2.5e-9
  echo "MMD_RC 15 $&r15"

  * N=18 (10010)
  alter Vp0 = 0
  alter Vp1 = {vdd}
  alter Vp2 = 0
  alter Vp3 = 0
  alter Vp4 = {vdd}
  tran 60p 220n uic
  meas tran m1 when v(fb_m)={vth:.3f} rise=2 td=30n
  meas tran m2 when v(fb_m)={vth:.3f} rise=4 td=30n
  let r18 = ((m2 - m1) / 2) / 2.5e-9
  echo "MMD_RC 18 $&r18"

  * N=13 (01101)
  alter Vp0 = {vdd}
  alter Vp1 = 0
  alter Vp2 = {vdd}
  alter Vp3 = {vdd}
  alter Vp4 = 0
  tran 60p 190n uic
  meas tran m1 when v(fb_m)={vth:.3f} rise=2 td=30n
  meas tran m2 when v(fb_m)={vth:.3f} rise=4 td=30n
  let r13 = ((m2 - m1) / 2) / 2.5e-9
  echo "MMD_RC 13 $&r13"
  quit
.endc
.end
"""
    out = run_ng(f"pvt_{cname}", sp)
    vco_pts = {}
    mmd_pts = {}
    for l in out.splitlines():
        if l.startswith("CP_RC"):
            v = [float(x) for x in l.split()[1:]]
            results["cp_pvt_rc"][cname] = {
                "iup_hi_uA": v[0], "idn_hi_uA": v[1],
                "iup_lo_uA": v[2], "idn_lo_uA": v[3],
                "ratio": (v[0]+v[1])/(v[2]+v[3]),
                "mis_hi_pct": 100*abs(v[0]-v[1])/(0.5*(v[0]+v[1])),
                "mis_lo_pct": 100*abs(v[2]-v[3])/(0.5*(v[2]+v[3])),
                "p_hi_uW": v[4], "p_lo_uW": v[5],
            }
        elif l.startswith("VCO_RC"):
            parts = l.split()
            if len(parts) >= 4:
                vco_pts[float(parts[1])] = (float(parts[2]), float(parts[3]))
        elif l.startswith("MMD_RC"):
            parts = l.split()
            if len(parts) >= 3:
                mmd_pts[parts[1]] = round(float(parts[2]), 3)
    results["vco_pvt_rc"][cname] = {
        "f_min_mhz": vco_pts[0.35][0], "f_nom_mhz": vco_pts[0.83][0], "f_max_mhz": vco_pts[1.35][0],
        "p_nom_mw": vco_pts[0.83][1], "covers_375_450": (vco_pts[0.35][0] < 375.0 and vco_pts[1.35][0] > 450.0)
    }
    if lib == "tt":
        results["vco_rc_vs_c"]["Full_RC_PEX"] = {
            "f_0p70": vco_pts[0.70][0], "f_0p83": vco_pts[0.83][0], "f_0p96": vco_pts[0.96][0],
            "kvco_mhz_v": (vco_pts[0.96][0] - vco_pts[0.70][0]) / 0.26
        }
    results["mmd_pvt_rc"][cname] = mmd_pts

json.dump(results, open(f"{OUT_DIR}/pvt_rc_signoff.json", "w"), indent=2)
print(json.dumps(results, indent=2))
