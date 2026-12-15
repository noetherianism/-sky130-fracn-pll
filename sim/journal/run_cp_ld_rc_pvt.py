#!/usr/bin/env python3
"""
Fast & Exact Full-R+C Three-Corner Signoff for cp_dem_array_rc (.op DC) and lock_det_vco_rc (tran).
Updates sim/journal/results/pvt_rc_rev3.json in place.
"""
import os, subprocess, json

OUT_DIR = "sim/journal/results"
CORNERS = [
    ("TT_27C_1p80V",  "tt",  27, 1.80, 0.744),
    ("FF_m40C_1p98V", "ff", -40, 1.98, 0.807),
    ("SS_85C_1p62V",  "ss",  85, 1.62, 0.953),
]

def run_ng(name, spice):
    p = f"{OUT_DIR}/tmp_cpld_{name}.spice"
    open(p, "w").write(spice)
    r = subprocess.run(["ngspice", "-b", p], capture_output=True, text=True)
    os.remove(p)
    return r.stdout

data = json.load(open(f"{OUT_DIR}/pvt_rc_rev3.json"))

for cname, lib, temp, vdd, vc_op in CORNERS:
    vth = vdd / 2.0
    # 1. CP_DEM_ARRAY Full R+C exact .op at corner's 400-MHz Vctrl!
    sp_cp = f"""
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" {lib}
.include "sim/journal/rc_pex/cp_dem_array_rc.spice"
.temp {temp}
Vdd vdd 0 DC {vdd}
Vss vss 0 DC 0
Vvc vc 0 DC {vc_op:.3f}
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
  op
  let iup_hi = i(Vvc)*1e6
  let p_hi   = -i(Vdd)*{vdd}*1e6
  set s_iup_hi = "$&iup_hi"
  set s_p_hi   = "$&p_hi"

  alter Vup = 0
  alter Vdn = {vdd}
  op
  let idn_hi = -i(Vvc)*1e6
  set s_idn_hi = "$&idn_hi"

  alter Ven1 = 0
  alter Ven2 = 0
  alter Ven3 = 0
  alter Ven5 = 0
  alter Ven6 = 0
  alter Ven7 = 0
  op
  let idn_4 = -i(Vvc)*1e6
  let p_4   = -i(Vdd)*{vdd}*1e6
  set s_idn_4 = "$&idn_4"
  set s_p_4   = "$&p_4"

  alter Vup = {vdd}
  alter Vdn = 0
  op
  let iup_4 = i(Vvc)*1e6
  set s_iup_4 = "$&iup_4"

  alter Ven4 = 0
  op
  let iup_8 = i(Vvc)*1e6
  let p_8   = -i(Vdd)*{vdd}*1e6
  set s_iup_8 = "$&iup_8"
  set s_p_8   = "$&p_8"

  alter Vup = 0
  alter Vdn = {vdd}
  op
  let idn_8 = -i(Vvc)*1e6
  set s_idn_8 = "$&idn_8"
  echo "CP_OP $s_iup_hi $s_idn_hi $s_iup_4 $s_idn_4 $s_iup_8 $s_idn_8 $s_p_hi $s_p_4 $s_p_8"
  quit
.endc
.end
"""
    for l in run_ng(f"cp_{cname}", sp_cp).splitlines():
        if l.startswith("CP_OP"):
            v = [float(x) for x in l.split()[1:]]
            data["cp_pvt_rc"][cname] = {
                "vc_op_V": vc_op,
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

    # 2. LOCK_DET_VCO Full R+C PEX (single-line PWL!)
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
Vup up 0 PWL(0 0 49.9n 0 50n {vdd} 55.5n {vdd} 55.6n 0 89.9n 0 90n {vdd} 95.5n {vdd} 95.6n 0 129.9n 0 130n {vdd} 135.5n {vdd} 135.6n 0 169.9n 0 170n {vdd} 175.5n {vdd} 175.6n 0 209.9n 0 210n {vdd} 215.5n {vdd} 215.6n 0 249.9n 0 250n {vdd} 255.5n {vdd} 255.6n 0 289.9n 0 290n {vdd} 295.5n {vdd} 295.6n 0 329.9n 0 330n {vdd} 335.5n {vdd} 335.6n 0 449.9n 0 450n {vdd} 461.5n {vdd} 461.6n 0)
Vdn dn 0 DC 0
Xld up dn clk ref rst gauto gh ghb lkd vdd vss lock_det_vco
.control
  set num_threads=3
  tran 150p 850n uic
  meas tran t_lk1 when v(lkd)={vth:.3f} rise=1 td=50n
  meas tran t_unlk when v(lkd)={vth:.3f} fall=1 td=400n
  meas tran t_lk2 when v(lkd)={vth:.3f} rise=1 td=450n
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
                data["ld_pvt_rc"][cname] = {
                    "t_lk1_ns": float(parts[1])*1e9,
                    "t_unlk_ns": float(parts[2])*1e9,
                    "t_lk2_ns": float(parts[3])*1e9,
                    "p_uW": float(parts[4]),
                }
    print(f"Updated {cname}", flush=True)

json.dump(data, open(f"{OUT_DIR}/pvt_rc_rev3.json", "w"), indent=2)
print(json.dumps({"cp_pvt_rc": data["cp_pvt_rc"], "ld_pvt_rc": data["ld_pvt_rc"]}, indent=2))
