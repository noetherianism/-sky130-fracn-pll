#!/usr/bin/env python3
"""
Step 1: Full-R+C PEX DC Compliance & Systematic UP/DN Mismatch Sweep of cp_dem_array
Sweeps V_ctrl from 0.35 V to 1.35 V (20 mV steps) across TT (27C, 1.80V),
FF (-40C, 1.98V), and SS (85C, 1.62V) for both Gear-HI (8/8) and Gear-LO 8:1 (1/8).
Also evaluates exact locked operating points (TT 375/400/403.125/450 MHz, FF 403.125/450 MHz,
SS 375/400/403.125/450 MHz).
"""
import json
import os
import subprocess

OUT_DIR = "sim/journal/results"
os.makedirs(OUT_DIR, exist_ok=True)

CORNERS = [
    ("TT", "tt",  27, 1.80),
    ("FF", "ff", -40, 1.98),
    ("SS", "ss",  85, 1.62),
]

def run_ng(name, spice):
    p = f"/tmp/cp_comp_{name}.spice"
    with open(p, "w") as f:
        f.write(spice)
    r = subprocess.run(["ngspice", "-b", p], capture_output=True, text=True)
    os.remove(p)
    if r.returncode != 0:
        print(f"WARN ngspice {name} rc={r.returncode}:\n{r.stderr}")
    return r.stdout

def parse_wrdata(path):
    xs, ys = [], []
    with open(path) as f:
        for line in f:
            parts = line.split()
            if len(parts) >= 2:
                try:
                    xs.append(float(parts[0]))
                    ys.append(float(parts[1]))
                except ValueError:
                    pass
    return xs, ys

def interp(xs, ys, xq):
    if xq <= xs[0]:
        return ys[0]
    if xq >= xs[-1]:
        return ys[-1]
    for i in range(len(xs) - 1):
        if xs[i] <= xq <= xs[i + 1]:
            t = (xq - xs[i]) / (xs[i + 1] - xs[i])
            return ys[i] + t * (ys[i + 1] - ys[i])
    return ys[-1]

results = {"corners": {}, "locked_markers": {}}

# Also get exact VCO SS 450 MHz Vctrl by running quick VCO RC check or interpolating pvt_rc_rev3
pvt = json.load(open(f"{OUT_DIR}/pvt_rc_rev3.json"))

for cname, lib, temp, vdd in CORNERS:
    out_up_hi = f"/tmp/cp_{cname}_up_hi.txt"
    out_dn_hi = f"/tmp/cp_{cname}_dn_hi.txt"
    out_up_8  = f"/tmp/cp_{cname}_up_8.txt"
    out_dn_8  = f"/tmp/cp_{cname}_dn_8.txt"

    sp = f"""
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" {lib}
.include "sim/journal/rc_pex/cp_dem_array_rc.spice"
.temp {temp}
Vdd vdd 0 DC {vdd}
Vss vss 0 DC 0
Vvc vc 0 DC 0.744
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
  set filetype=ascii
  set wr_singlescale
  dc Vvc 0.35 1.35 0.02
  let iup_hi = i(Vvc)*1e6
  wrdata {out_up_hi} iup_hi

  alter Vup = 0
  alter Vdn = {vdd}
  dc Vvc 0.35 1.35 0.02
  let idn_hi = -i(Vvc)*1e6
  wrdata {out_dn_hi} idn_hi

  alter Ven1 = 0
  alter Ven2 = 0
  alter Ven3 = 0
  alter Ven4 = 0
  alter Ven5 = 0
  alter Ven6 = 0
  alter Ven7 = 0
  dc Vvc 0.35 1.35 0.02
  let idn_8 = -i(Vvc)*1e6
  wrdata {out_dn_8} idn_8

  alter Vup = {vdd}
  alter Vdn = 0
  dc Vvc 0.35 1.35 0.02
  let iup_8 = i(Vvc)*1e6
  wrdata {out_up_8} iup_8
  quit
.endc
.end
"""
    run_ng(cname, sp)

    v_hi, iup_hi = parse_wrdata(out_up_hi)
    _,    idn_hi = parse_wrdata(out_dn_hi)
    _,    iup_8  = parse_wrdata(out_up_8)
    _,    idn_8  = parse_wrdata(out_dn_8)

    for fn in (out_up_hi, out_dn_hi, out_up_8, out_dn_8):
        if os.path.exists(fn):
            os.remove(fn)

    mis_hi_signed = [100.0 * (u - d) / (0.5 * (u + d)) for u, d in zip(iup_hi, idn_hi)]
    mis_hi_abs    = [abs(m) for m in mis_hi_signed]
    mis_8_signed  = [100.0 * (u - d) / (0.5 * (u + d)) for u, d in zip(iup_8, idn_8)]
    mis_8_abs     = [abs(m) for m in mis_8_signed]

    # Compliance window where |mismatch| <= 5% and <= 10%
    comp5  = [v for v, m in zip(v_hi, mis_8_abs) if m <= 5.0]
    comp10 = [v for v, m in zip(v_hi, mis_8_abs) if m <= 10.0]

    results["corners"][cname] = {
        "vdd_V": vdd,
        "temp_C": temp,
        "vctrl_V": [round(v, 4) for v in v_hi],
        "iup_hi_uA": [round(x, 4) for x in iup_hi],
        "idn_hi_uA": [round(x, 4) for x in idn_hi],
        "mis_hi_signed_pct": [round(x, 3) for x in mis_hi_signed],
        "mis_hi_abs_pct": [round(x, 3) for x in mis_hi_abs],
        "iup_8_uA": [round(x, 4) for x in iup_8],
        "idn_8_uA": [round(x, 4) for x in idn_8],
        "mis_8_signed_pct": [round(x, 3) for x in mis_8_signed],
        "mis_8_abs_pct": [round(x, 3) for x in mis_8_abs],
        "compliance_5pct_V": [round(min(comp5), 3), round(max(comp5), 3)] if comp5 else None,
        "compliance_10pct_V": [round(min(comp10), 3), round(max(comp10), 3)] if comp10 else None,
    }

    print(f"\n=== {cname} (VDD={vdd}V, T={temp}C) ===")
    print(f"  |mis| <= 5% window:  {results['corners'][cname]['compliance_5pct_V']}")
    print(f"  |mis| <= 10% window: {results['corners'][cname]['compliance_10pct_V']}")
    print(f"  {'Vctrl':>6s} | {'Iup_HI':>7s} {'Idn_HI':>7s} {'Mis_HI%':>8s} | {'Iup_8':>6s} {'Idn_8':>6s} {'Mis_8%':>8s}")
    for idx in range(0, len(v_hi), 5):
        print(f"  {v_hi[idx]:6.2f} | {iup_hi[idx]:7.3f} {idn_hi[idx]:7.3f} {mis_hi_signed[idx]:+8.2f} | {iup_8[idx]:6.3f} {idn_8[idx]:6.3f} {mis_8_signed[idx]:+8.2f}")

# Evaluate specific locked operating points
# Note: SS 450 MHz Vctrl: let's also simulate VCO RC at 1.15, 1.20, 1.25, 1.30 V in SS to get exact Vctrl@450 MHz!
sp_ss_vco = """
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" ss
.include "sim/journal/rc_pex/vco_diff4_rc.spice"
.temp 85
.options reltol=3e-3 vntol=2e-5 abstol=1e-11
Vdd vdd 0 DC 1.62
Vss vss 0 DC 0
Vvc vc 0 DC 1.05
Vcb0 cb0 0 DC 1.62
Vcb1 cb1 0 DC 1.62
Vcb2 cb2 0 DC 1.62
Xvco vc cb0 cb1 cb2 clk_out i_p i_n q_p q_n vdd vss vco_diff4
Cload clk_out 0 20f
.ic v(i_p)=1.54 v(i_n)=0.08 v(q_p)=0.81 v(q_n)=0.81
.control
  set num_threads=3
  foreach vval 0.90 0.98 1.05 1.25 1.35
    alter Vvc = $vval
    tran 30p 130n uic
    meas tran t1 when v(clk_out)=0.81 rise=5 td=25n
    meas tran t2 when v(clk_out)=0.81 rise=25 td=25n
    let fm = 20 / (t2 - t1) / 1e6
    echo "SS_VCO $vval $&fm"
  end
  quit
.endc
.end
"""
ss_vco_pts = {}
for line in run_ng("ss_vco_450", sp_ss_vco).splitlines():
    if line.startswith("SS_VCO"):
        p = line.split()
        ss_vco_pts[float(p[1])] = float(p[2])
print("\nSS VCO RC (cb=7) near 450 MHz:", ss_vco_pts)

# Interpolate exact SS Vctrl for 450 MHz (abort cleanly if sweep fails — zero silent fallback!)
if not ss_vco_pts or max(ss_vco_pts.values()) < 450.0:
    raise RuntimeError(f"SS VCO sweep failed to bracket 450 MHz: {ss_vco_pts}")
ss_vs = sorted(ss_vco_pts.keys())
ss_fs = [ss_vco_pts[v] for v in ss_vs]
vc_ss_450 = interp(ss_fs, ss_vs, 450.0)
print(f"Interpolated SS Vctrl @ 450 MHz (cb=7): {vc_ss_450:.4f} V (f_max @ 1.35V = {max(ss_fs):.3f} MHz)")

markers = [
    ("TT_375M_cb2",   "TT", 0.820),
    ("TT_403M_cb2",   "TT", 0.913),
    ("TT_450M_cb2",   "TT", 1.060),
    ("FF_375M_cb2",   "FF", 0.850),
    ("FF_403M_cb2",   "FF", 0.923),
    ("FF_450M_cb2",   "FF", 1.040),
    ("SS_380M_cb5",   "SS", 0.550),
    ("SS_403M_cb5",   "SS", 0.806),
    ("SS_425M_cb5",   "SS", 1.050),
    ("SS_450M_cb7",   "SS", round(vc_ss_450, 4)),
]

print("\n=== Locked Operating Points Summary ===")
print(f"  {'Point':<15s} {'Cnr':>3s} {'Vctrl':>6s} {'Vdd-Vc':>7s} | {'Iup_8':>6s} {'Idn_8':>6s} {'Mis_8%':>8s} | {'Iup_HI':>7s} {'Idn_HI':>7s}")
for label, cname, vc in markers:
    cd = results["corners"][cname]
    vx = cd["vctrl_V"]
    iu8 = interp(vx, cd["iup_8_uA"], vc)
    id8 = interp(vx, cd["idn_8_uA"], vc)
    m8  = 100.0 * (iu8 - id8) / (0.5 * (iu8 + id8))
    iuh = interp(vx, cd["iup_hi_uA"], vc)
    idh = interp(vx, cd["idn_hi_uA"], vc)
    mh  = 100.0 * (iuh - idh) / (0.5 * (iuh + idh))
    headroom = cd["vdd_V"] - vc
    results["locked_markers"][label] = {
        "corner": cname,
        "vctrl_V": vc,
        "headroom_V": round(headroom, 3),
        "iup_8_uA": round(iu8, 4),
        "idn_8_uA": round(id8, 4),
        "mis_8_signed_pct": round(m8, 3),
        "mis_8_abs_pct": round(abs(m8), 3),
        "iup_hi_uA": round(iuh, 4),
        "idn_hi_uA": round(idh, 4),
        "mis_hi_signed_pct": round(mh, 3),
    }
    print(f"  {label:<15s} {cname:>3s} {vc:6.3f} {headroom:7.3f} | {iu8:6.3f} {id8:6.3f} {m8:+8.2f} | {iuh:7.3f} {idh:7.3f}")

results["ss_vco_450_check"] = {"points": {str(k): round(v, 3) for k, v in ss_vco_pts.items()}, "vc_450_V": round(vc_ss_450, 4)}

out_path = f"{OUT_DIR}/cp_dc_compliance_rc.json"
with open(out_path, "w") as f:
    json.dump(results, f, indent=2)
print(f"\nSaved {out_path}")
