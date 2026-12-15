# sky130-fracn-pll

400-MHz dual-mode (4:1 / 8:1) gear-shifting fractional-N delta-sigma PLL (`pll_fracn_top`) with idle-branch-recycling 5-bit LFSR dynamic element matching (DEM) in the open-source SkyWater 130-nm CMOS PDK (`sky130A`).

## Directory layout

- `layout/` — Parametric Magic Tcl generators, `.mag` views, GDSII (`.gds`), LVS/PEX netlists, and KLayout DRC databases for the eight sub-macros (`vco_diff4`, `pfd_tristate`, `cp_dem_array`, `cp_dem_ctrl`, `lpf_gear_3rd`, `lock_det_vco`, `mmd_8to31`, `dsm_mash111_8b`) and top-level chip (`pll_fracn_top`, `726 × 674 µm`, 3,352 FETs).
- `sim/` — Transistor-level SPICE netlists, full-chip closed-loop PEX testbenches (`sim/pll_fracn/`), and block-level three-corner R+C PEX, TRNOISE, PSRR, and 200-run Pelgrom Monte Carlo scripts/results (`sim/journal/`).
- `model/` — Behavioral fractional-N loop model (`fracn_model.py`) and hybrid phase-noise, loop-filter ablation, and MASH CP-mismatch noise-folding analysis (`analyze_rev3_dem_noise.py`).

## Tools used

- PDK: SkyWater `sky130A`
- Circuit simulation: `ngspice` (v47, KLU solver)
- Layout & physical verification: `magic`, `netgen`, `klayout`
- Analysis scripts: `python3` (standard library only)

## Running verification

Update the `.lib` path in the SPICE testbenches if your `sky130A` PDK is installed outside `/home/raihan/.ciel/sky130A`.

```bash
# Re-run Netgen LVS (all 8 sub-macros + top) and KLayout MR-DRC
bash layout/pll_fracn/verify_drc_lvs.sh

# Closed-loop phase noise, ablation, corner loop dynamics, and MASH DEM folding
python3 model/analyze_rev3_dem_noise.py

# 200-run BSIM4 Pelgrom Monte Carlo (static vs. 5-bit LFSR-DEM)
python3 sim/journal/run_mc_cp_dem_200.py

# All 24 MMD ratios (N = 8..31) at 550 MHz across TT / FF / SS (R+C PEX)
python3 sim/journal/run_mmd_exhaustive_550.py

# Full-chip post-layout transient PEX (TT, 403.125 MHz, 4:1 or 8:1 LFSR-DEM)
ngspice -b sim/pll_fracn/tb_rev3_gear4_dem.spice
ngspice -b sim/pll_fracn/tb_rev3_gear8_dem.spice
```

## Author

Raihan Fauzy Ferdyansyah — Department of Electrical and Information Engineering (DTETI), Universitas Gadjah Mada (`raihanfauzyferdyansyah@mail.ugm.ac.id`).
