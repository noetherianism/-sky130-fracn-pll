#!/usr/bin/env python3
"""Generate TT/SS/FF DC matching testbenches for Sky130 20 uA Charge Pump."""

from __future__ import annotations

import os

CORNERS = [
    ("tt_27c", "tt", 27, 1.80),
    ("ss_85c", "ss", 85, 1.62),
    ("ff_m40c", "ff", -40, 1.98),
]

TEMPLATE = """* DC Current Matching & Buffer Tracking Sweep: {tag}
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" {corner}
.include "sim/cp/cp_20u.spice"

.temp {temp}
Vdd vdd 0 DC {vdd}
Vss vss 0 DC 0
Vhi hi  0 DC {vdd}
Vlo lo  0 DC 0

* Single swept Vctrl feeding 3 instances via 0V ammeters
Vctrl vctrl_bus 0 DC 0.95
Vm_up   vctrl_bus vctrl_u 0
Vm_dn   vctrl_bus vctrl_d 0
Vm_idle vctrl_bus vctrl_0 0

* Measure single-instance supply current via Vdd_meas
Vdd_m vdd_m 0 DC {vdd}

Xcp_up   hi lo lo hi vctrl_u vdd   vss cp_20u
Xcp_dn   lo hi hi lo vctrl_d vdd   vss cp_20u
Xcp_idle lo hi lo hi vctrl_0 vdd_m vss cp_20u

.control
  set filetype=ascii
  set wr_singlescale
  shell mkdir -p sim/cp/results

  dc Vctrl 0.20 {vmax:.2f} 0.05
  let i_up_ua   = -i(Vm_up) * 1e6
  let i_dn_ua   =  i(Vm_dn) * 1e6
  let i_leak_na = -i(Vm_idle) * 1e9
  let mismatch_pct = (i_up_ua - i_dn_ua) / (0.5 * (i_up_ua + i_dn_ua)) * 100
  let vdum_err_mv  = (v(xcp_idle.v_dum) - v(vctrl_bus)) * 1e3
  let pwr_uw       = -i(Vdd_m) * {vdd} * 1e6

  wrdata sim/cp/results/cp_dc_{tag}.txt i_up_ua i_dn_ua mismatch_pct i_leak_na vdum_err_mv pwr_uw

  * Print summary at Vctrl = 0.95 V (index = (0.95-0.20)/0.05 = 15)
  let u95 = i_up_ua[15]
  let d95 = i_dn_ua[15]
  let m95 = mismatch_pct[15]
  let e95 = vdum_err_mv[15]
  let l95 = i_leak_na[15]
  let p95 = pwr_uw[15]
  echo "=== CP DC {tag} @ Vctrl=0.95V ==="
  print u95 d95 m95 e95 l95 p95
  quit
.endc
.end
"""


def main() -> None:
    os.makedirs("sim/cp", exist_ok=True)
    for tag, corner, temp, vdd in CORNERS:
        path = f"sim/cp/tb_cp_dc_{tag}.spice"
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(TEMPLATE.format(tag=tag, corner=corner, temp=temp, vdd=vdd, vmax=vdd - 0.15))
        print(f"Wrote {path}")


if __name__ == "__main__":
    main()
