# sky130-fracn-pll

400-MHz dual-mode (4:1 / 8:1) gear-shifting fractional-N delta-sigma PLL (`pll_fracn_top`, Rev-4) with idle-branch-recycling 15-bit LFSR dynamic element matching (DEM), carry-aligned 3rd-order MASH 1-1-1 DSM, and 3-bit coarse-tuned low-noise ring VCO in the open-source SkyWater 130-nm CMOS PDK (`sky130A`).

## Directory layout

- `layout/` — Parametric Magic Tcl generators, `.mag` views, GDSII (`.gds`), LVS/PEX netlists, and KLayout MR-DRC databases for the eight sub-macros (`vco_diff4`, `pfd_tristate`, `cp_dem_array`, `cp_dem_ctrl`, `lpf_gear_3rd`, `lock_det_vco`, `mmd_8to31`, `dsm_mash111_8b`) and top-level chip (`pll_fracn_top`, `723.5 × 760.3 µm = 0.5501 mm²`, 3,844 FETs, 34 pins including `cb0..cb2`).
- `sim/` — Transistor-level SPICE netlists, Rev-4 34-pin full-chip closed-loop PEX testbenches (`sim/pll_fracn/tb_rev4_*.spice`), and block-level three-corner true `extresist` R+C PEX, BSIM4-calibrated TRNOISE, PSRR, 32-step handover, and 200-run Pelgrom Monte Carlo scripts/results (`sim/journal/`). *(Note: archived `tb_rev3_*.spice` decks use the legacy 31-pin Rev-3 interface without `cb0..cb2`.)*
- `model/` — Bit-exact behavioral fractional-N model (`fracn_model.py`), Rev-4 hybrid phase-noise + 200×6 isolated/full-PLL A/B sweep (`run_rev4_complete_models.py`), and quantitative self-audit (`verify_rev4_models.py`).

## Tools used

- PDK: SkyWater `sky130A`
- Circuit simulation: `ngspice` (v47, KLU solver)
- Layout & physical verification: `magic` (including `extresist`), `netgen`, `klayout`
- Analysis scripts: `python3` (standard library + `gcc` C FFT kernel)

## Running verification

Update the `.lib` path in the SPICE testbenches if your `sky130A` PDK is installed outside `/home/raihan/.ciel/sky130A`.

```bash
# Re-run Netgen LVS (all 8 sub-macros + top) and KLayout MR-DRC
bash layout/pll_fracn/verify_drc_lvs.sh

# True flattened Magic extresist R+C extraction of all 7 critical sub-macros
magic -dnull -noconsole -rcfile /home/raihan/.ciel/sky130A/libs.tech/magic/sky130A.magicrc sim/journal/extract_rc.tcl

# Rev-4 hybrid phase noise, 200x6 isolated sweep, 2,400 full-PLL A/B runs, and 20/20 audit
python3 model/run_rev4_complete_models.py
python3 model/verify_rev4_models.py

# 200-run BSIM4 Pelgrom Monte Carlo (static slice 1 vs. 15-bit LFSR-DEM)
python3 sim/journal/run_mc_cp_dem_rev4_200.py

# Rev-4 full-chip post-layout transient PEX (34-pin interface with cb[2:0])
ngspice -b sim/pll_fracn/tb_rev4_tt_gear4.spice
ngspice -b sim/pll_fracn/tb_rev4_tt_gear8.spice
python3 sim/pll_fracn/analyze_rev4_pex.py
```

## Author

Raihan Fauzy Ferdyansyah — Department of Electrical and Information Engineering (DTETI), Universitas Gadjah Mada (`raihanfauzyferdyansyah@mail.ugm.ac.id`).
