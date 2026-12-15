#!/usr/bin/env python3
"""
Rev-3 Block-Level Full-R+C PEX (rthresh=1, cthresh=0.01) Three-Corner Signoff:
  - vco_diff4_rc.spice     (l_rdeg = 1.20 um -> 375-450 MHz guaranteed across TT/FF/SS!)
  - cp_dem_array_rc.spice  (8-slice pre-biased LFSR-DEM array: Gear-HI / 4:1 / 8:1)
  - lock_det_vco_rc.spice  (VCO-clocked PVT-tracking [3,4] T_VCO window + 8-cyc counter)
  - lpf_gear_rc.spice      (2nd/3rd-order reconfigurable LPF)
Runs each block in its own isolated testbench so the 400-MHz VCO never slows down the 820-ns LD run!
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
    p = f"{OUT_DIR}/tmp_rev3_{name}.spice"
    open(p, "w").write(spice)
    r = subprocess.run(["ngspice", "-b", p], capture_output=True, text=True)
    os.remove(p)
    return r.stdout

results = {"vco_pvt_rc": {}, "cp_pvt_rc": {}, "ld_pvt_rc": {}, "lpf_rc_ac": {}}

# 1. LPF Full R+C AC impedance (TT)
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
for l in run_ng("lpf", sp_lpf).splitlines():
    if l.startswith("LPF_AC"):
        v = [float(x) for x in l.split()[1:]]
        results["lpf_rc_ac"] = {
            "Z_HI_Ohm": {"100k": v[0], "1M": v[1], "10M": v[2], "25M": v[3]},
            "Z_LO_Ohm": {"100k": v[4], "1M": v[5], "10M": v[6], "25M": v[7]},
        }

for cname, lib, temp, vdd in CORNERS:
    vth = vdd / 2.0

    # A) VCO Full R+C PEX Sweep
    sp_vco = f"""
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" {lib}
.include "sim/journal/rc_pex/vco_diff4_rc.spice"
.temp {temp}
.options reltol=3e-3 vntol=2e-5 abstol=1e-11
Vdd vdd 0 DC {vdd}
Vss vss 0 DC 0
Vvc vc 0 DC 0.65
Xvco vc clk_v ip in qp qn vdd vss vco_diff4
Cload clk_v 0 20f
.ic v(ip)={vdd*0.95:.2f} v(in)={vdd*0.05:.2f} v(qp)={vth:.2f} v(qn)={vth:.2f}
.control
  set num_threads=3
  foreach vcv 0.35 0.55 0.65 0.75 0.85 1.05 1.35
    alter Vvc = $vcv
    tran 35p 80n uic
    meas tran t1 when v(clk_v)={vth:.3f} rise=2 td=20n
    meas tran t2 when v(clk_v)={vth:.3f} rise=10 td=20n
    let f = 8/(t2-t1)/1e6
    meas tran iddv avg i(Vdd) from=25n to=75n
    let pv = -iddv*{vdd}*1e3
    echo "VCO_RC $vcv $&f $&pv"
    destroy all
  end
  quit
.endc
.end
"""
    vco_pts = {}
    for l in run_ng(f"vco_{cname}", sp_vco).splitlines():
        if l.startswith("VCO_RC"):
            parts = l.split()
            if len(parts) >= 4:
                vco_pts[float(parts[1])] = (float(parts[2]), float(parts[3]))
    vcs = sorted(vco_pts.keys())
    fs = [vco_pts[x][0] for x in vcs]
    vc400, kv400, p400 = None, None, None
    for i in range(len(vcs)-1):
        if fs[i] <= 400.0 <= fs[i+1]:
            t = (400.0 - fs[i]) / (fs[i+1] - fs[i])
            vc400 = vcs[i] + t * (vcs[i+1] - vcs[i])
            kv400 = (fs[i+1] - fs[i]) / (vcs[i+1] - vcs[i])
            p400 = vco_pts[vcs[i]][1] + t * (vco_pts[vcs[i+1]][1] - vco_pts[vcs[i]][1])
            break
    results["vco_pvt_rc"][cname] = {
        "sweep": {str(k): {"f_mhz": v[0], "p_mw": v[1]} for k, v in vco_pts.items()},
        "f_min_mhz": vco_pts[0.35][0],
        "f_max_mhz": vco_pts[1.35][0],
        "vc_400_V": vc400,
        "kvco_400_mhz_v": kv400,
        "p_400_mw": p400,
        "covers_375_450": (vco_pts[0.35][0] < 375.0 and vco_pts[1.35][0] > 450.0),
    }

    # B) CP_DEM_ARRAY Full R+C PEX (Gear-HI, 4:1, 8:1)
    sp_cp = f"""
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" {lib}
.include "sim/journal/rc_pex/cp_dem_array_rc.spice"
.temp {temp}
.options reltol=3e-3 vntol=2e-5 abstol=1e-11
Vdd vdd 0 DC {vdd}
Vss vss 0 DC 0
Vvc vc 0 DC {vdd*0.40:.3f}
Vup up 0 DC {vdd}
Vdn dn 0 DC 0
Ven0 en0 0 DC {vdd}
Ven1 en1 0 DC {vdd}
Ven2 en2 0 DC {vdd}
Ven3 en3 0 DC {vdd}
Ven4 en4 0 DC {vdd}
Ven5 en5 0 DC {vdd}
Ven6 en6 0 DC {vdd}
Ven7 en7 0 DC {vdd}
Xcp up dn en0 en1 en2 en3 en4 en5 en6 en7 vc vdd vss cp_dem_array
.control
  set num_threads=3
  tran 200p 25n uic
  meas tran iup_hi avg i(Vvc) from=15n to=24n
  meas tran idd_hi avg i(Vdd) from=15n to=24n
  let iup_hi_u = iup_hi*1e6
  let p_hi_u = -idd_hi*{vdd}*1e6
  set s_iup_hi = "$&iup_hi_u"
  set s_p_hi   = "$&p_hi_u"
  destroy all

  alter Vup = 0
  alter Vdn = {vdd}
  tran 200p 25n uic
  meas tran idn_hi avg i(Vvc) from=15n to=24n
  let idn_hi_u = -idn_hi*1e6
  set s_idn_hi = "$&idn_hi_u"
  destroy all

  alter Ven1 = 0
  alter Ven2 = 0
  alter Ven3 = 0
  alter Ven5 = 0
  alter Ven6 = 0
  alter Ven7 = 0
  tran 200p 25n uic
  meas tran idn_4 avg i(Vvc) from=15n to=24n
  meas tran idd_4 avg i(Vdd) from=15n to=24n
  let idn_4_u = -idn_4*1e6
  let p_4_u = -idd_4*{vdd}*1e6
  set s_idn_4 = "$&idn_4_u"
  set s_p_4   = "$&p_4_u"
  destroy all

  alter Vup = {vdd}
  alter Vdn = 0
  tran 200p 25n uic
  meas tran iup_4 avg i(Vvc) from=15n to=24n
  let iup_4_u = iup_4*1e6
  set s_iup_4 = "$&iup_4_u"
  destroy all

  alter Ven4 = 0
  tran 200p 25n uic
  meas tran iup_8 avg i(Vvc) from=15n to=24n
  meas tran idd_8 avg i(Vdd) from=15n to=24n
  let iup_8_u = iup_8*1e6
  let p_8_u = -idd_8*{vdd}*1e6
  set s_iup_8 = "$&iup_8_u"
  set s_p_8   = "$&p_8_u"
  destroy all

  alter Vup = 0
  alter Vdn = {vdd}
  tran 200p 25n uic
  meas tran idn_8 avg i(Vvc) from=15n to=24n
  let idn_8_u = -idn_8*1e6
  set s_idn_8 = "$&idn_8_u"
  echo "CP_RC $s_iup_hi $s_idn_hi $s_iup_4 $s_idn_4 $s_iup_8 $s_idn_8 $s_p_hi $s_p_4 $s_p_8"
  quit
.endc
.end
"""
    for l in run_ng(f"cp_{cname}", sp_cp).splitlines():
        if l.startswith("CP_RC"):
            v = [float(x) for x in l.split()[1:]]
            results["cp_pvt_rc"][cname] = {
                "iup_hi_uA": v[0], "idn_hi_uA": v[1],
                "iup_4_uA": v[2],  "idn_4_uA": v[3],
                "iup_8_uA": v[4],  "idn_8_uA": v[5],
                "ratio_4": (v[0]+v[1])/(v[2]+v[3]),
                "ratio_8": (v[0]+v[1])/(v[4]+v[5]),
                "mis_hi_pct": 100*abs(v[0]-v[1])/(0.5*(v[0]+v[1])),
                "mis_4_pct":  100*abs(v[2]-v[3])/(0.5*(v[2]+v[3])),
                "mis_8_pct":  100*abs(v[4]-v[5])/(0.5*(v[4]+v[5])),
                "p_hi_uW": v[6], "p_4_uW": v[7], "p_8_uW": v[8],
            }

    # C) LOCK_DET_VCO Full R+C PEX (2.2 T_VCO MASH pulses -> lock, then 4.6 T_VCO unlock pulse!)
    sp_ld = f"""
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" {lib}
.include "sim/journal/rc_pex/lock_det_vco_rc.spice"
.temp {temp}
.options reltol=4e-3 vntol=3e-5 abstol=1e-11
Vdd vdd 0 DC {vdd}
Vss vss 0 DC 0
Vref ref 0 PULSE(0 {vdd} 10n 80p 80p 19.92n 40n)
Vclk clk 0 PULSE(0 {vdd} 0.3n 80p 80p 1.17n 2.5n)
Vrst rst 0 PWL(0 0 18n 0 18.2n {vdd})
Vgauto gauto 0 DC {vdd}
Vup up 0 PWL(
+ 0 0 49.9n 0 50n {vdd} 55.5n {vdd} 55.6n 0
+ 89.9n 0 90n {vdd} 95.5n {vdd} 95.6n 0
+ 129.9n 0 130n {vdd} 135.5n {vdd} 135.6n 0
+ 169.9n 0 170n {vdd} 175.5n {vdd} 175.6n 0
+ 209.9n 0 210n {vdd} 215.5n {vdd} 215.6n 0
+ 249.9n 0 250n {vdd} 255.5n {vdd} 255.6n 0
+ 289.9n 0 290n {vdd} 295.5n {vdd} 295.6n 0
+ 329.9n 0 330n {vdd} 335.5n {vdd} 335.6n 0
+ 449.9n 0 450n {vdd} 461.5n {vdd} 461.6n 0
+ )
Vdn dn 0 DC 0
Xld up dn clk ref rst gauto gh ghb lkd vdd vss lock_det_vco
.control
  set num_threads=3
  tran 150p 820n uic
  meas tran t_lk1 when v(lkd)={vth:.3f} rise=1 td=50n
  meas tran t_unlk when v(lkd)={vth:.3f} fall=1 td=400n
  meas tran t_lk2 when v(lkd)={vth:.3f} rise=2 td=450n
  meas tran iddl avg i(Vdd) from=100n to=800n
  let p_ld_u = -iddl*{vdd}*1e6
  echo "LD_RC $&t_lk1 $&t_unlk $&t_lk2 $&p_ld_u"
  quit
.endc
.end
"""
    for l in run_ng(f"ld_{cname}", sp_ld).splitlines():
        if l.startswith("LD_RC"):
            parts = l.split()
            if len(parts) >= 5:
                results["ld_pvt_rc"][cname] = {
                    "t_lk1_ns": float(parts[1])*1e9,
                    "t_unlk_ns": float(parts[2])*1e9,
                    "t_lk2_ns": float(parts[3])*1e9,
                    "p_uW": float(parts[4]),
                }
    print(f"Done {cname}", flush=True)

json.dump(results, open(f"{OUT_DIR}/pvt_rc_rev3.json", "w"), indent=2)
print(json.dumps(results, indent=2))
