#!/usr/bin/env python3
"""
Generate a contention-free Fixed-Narrow (Gear-LO) baseline PEX netlist
(sim/pll_fracn/pll_fracn_top_pex_fixedlo.spice) from the unmodified top-level
PEX netlist layout/pll_fracn/pll_fracn_top_pex_sim.spice.

Disconnects ONLY the 3 output-stage MOSFET drains of the lock-detector NAND2
gate (driving xld/gear_hi from gear_auto & locked) onto an open node
xld/gear_hi_open so that forcing xld/gear_hi = 0 V in tb_rev4_tt_fixed8.spice
causes ZERO driver contention and ZERO artificial supply current while keeping
100% of the PLL devices, LPF switches, CP slices, and all 5,209 parasitic caps
identical to the automatic gear-shifting runs.
"""
import re

SRC = "layout/pll_fracn/pll_fracn_top_pex_sim.spice"
DST = "sim/pll_fracn/pll_fracn_top_pex_fixedlo.spice"

lines = open(SRC).readlines()
out = []
detached = 0
for l in lines:
    # Target ONLY the 3 NAND2 output MOSFETs in xld driving xld/gear_hi (drain = 4th token):
    # X2625 dvdd gear_auto xld/gear_hi dvdd ...
    # X2626 dvdd locked xld/gear_hi dvdd ...
    # X2627 xld/xgh/... gear_auto xld/gear_hi dvss ...
    toks = l.split()
    if (len(toks) >= 6 and toks[0].startswith("X")
            and toks[3] == "xld/gear_hi"
            and toks[2] in ("gear_auto", "locked")):
        toks[3] = "xld/gear_hi_open"
        out.append(" ".join(toks) + "\n")
        detached += 1
    else:
        out.append(l)

assert detached == 3, f"Expected 3 NAND2 output FETs driving xld/gear_hi, got {detached}"
open(DST, "w").writelines(out)
print(f"Generated contention-free baseline netlist {DST} (detached {detached} xld NAND2 output FET drains)")
