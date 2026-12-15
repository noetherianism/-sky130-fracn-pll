#!/usr/bin/env bash
# Reproducible Netgen LVS (all 8 sub-macros + top) and KLayout MR-DRC signoff script
set -euo pipefail

PDK_ROOT="${PDK_ROOT:-/home/raihan/.ciel}"
SETUP="${PDK_ROOT}/sky130A/libs.tech/netgen/sky130A_setup.tcl"
KLAYOUT_DRC="${PDK_ROOT}/sky130A/libs.tech/klayout/drc/sky130A_mr.drc"

run_lvs() {
    local name="$1"
    local lay="$2"
    local sch="$3"
    local out="$4"
    echo "[LVS] ${name}..."
    netgen -batch lvs "${lay} ${name}" "${sch} ${name}" "${SETUP}" "${out}" > /dev/null
    grep -E "Final result:" "${out}"
}

run_lvs vco_diff4       layout/vco/vco_diff4_lvs.spice             sim/vco/vco_diff4.spice          layout/vco/vco_diff4_lvs.out
run_lvs pfd_tristate    layout/pfd/pfd_tristate_lvs.spice          sim/pfd/pfd_tristate.spice       layout/pfd/pfd_tristate_lvs.out
run_lvs cp_dem_array    layout/cp/cp_dem_array_lvs.spice           sim/cp/cp_dem_gear.spice         layout/cp/cp_dem_array_lvs.out
run_lvs cp_dem_ctrl     layout/cp/cp_dem_ctrl_lvs.spice            sim/cp/cp_dem_gear.spice         layout/cp/cp_dem_ctrl_lvs.out
run_lvs lpf_gear_3rd    layout/lpf/lpf_gear_3rd_lvs.spice          sim/lpf/lpf_gear_3rd.spice       layout/lpf/lpf_gear_3rd_lvs.out
run_lvs lock_det_vco    layout/lock_det/lock_det_vco_lvs.spice     sim/pll_fracn/lock_det_vco.spice layout/lock_det/lock_det_vco_lvs.out
run_lvs mmd_8to31       layout/mmd/mmd_8to31_lvs.spice             sim/mmd/mmd_8to31.spice          layout/mmd/mmd_8to31_lvs.out
run_lvs dsm_mash111_8b  layout/dsm/dsm_mash111_8b_lvs.spice        sim/dsm/dsm_mash111_8b.spice     layout/dsm/dsm_mash111_8b_lvs.out
run_lvs pll_fracn_top   layout/pll_fracn/pll_fracn_top_lvs.spice   sim/pll_fracn/pll_fracn_top.spice layout/pll_fracn/pll_fracn_top_lvs.out

echo "[KLayout MR-DRC] pll_fracn_top (FEOL+BEOL+OFFGRID)..."
klayout -b -r "${KLAYOUT_DRC}" \
    -rd input=layout/pll_fracn/pll_fracn_top.gds \
    -rd topcell=pll_fracn_top \
    -rd report=klayout_pll_fracn_mr.lyrdb \
    -rd feol=true -rd beol=true -rd offgrid=true > /dev/null
python3 -c '
import xml.etree.ElementTree as ET
n = len(ET.parse("layout/pll_fracn/klayout_pll_fracn_mr.lyrdb").getroot().findall(".//item"))
print(f"KLayout MR-DRC violations: {n}")
assert n == 0
'
