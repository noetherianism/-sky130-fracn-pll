# sky130-fracn-pll

400-MHz gear-shifting fractional-N delta-sigma PLL (`pll_fracn_top`) implemented in the open-source SkyWater 130-nm CMOS PDK (`sky130A`).

## Directory layout

- `layout/` — Parametric Magic Tcl generators, `.mag` views, GDSII (`.gds`), LVS/PEX netlists, and KLayout DRC databases for the seven sub-macros (`vco`, `pfd`, `cp`, `lpf`, `mmd`, `dsm`, `lock_det`) and top-level chip (`pll_fracn`).
- `sim/` — Transistor-level SPICE netlists, closed-loop PEX testbenches (`sim/pll_fracn/`), and three-corner R+C PEX, TRNOISE, PSRR, and Monte Carlo scripts/summaries (`sim/journal/`).
- `model/` — Behavioral fractional-N loop model (`fracn_model.py`) and hybrid closed-loop phase-noise/jitter script (`journal_pn_analysis.py`).

## Tools used

- PDK: SkyWater `sky130A`
- Circuit simulation: `ngspice` (v47, KLU solver)
- Layout & physical verification: `magic`, `netgen`, `klayout`
- Analysis scripts: `python3` (standard library only)

## Running verification

Update the `.lib` path in the SPICE testbenches if your `sky130A` PDK is installed outside `/home/raihan/.ciel/sky130A`.

```bash
# Closed-loop phase noise & integrated RMS jitter (10 kHz - 40 MHz)
python3 model/journal_pn_analysis.py

# All 24 MMD ratios (N = 8..31) at 550 MHz across TT / FF / SS (R+C PEX)
python3 sim/journal/run_mmd_exhaustive_550.py

# Full-chip post-layout transient PEX (TT, 403.125 MHz, gear-shifting)
ngspice -b sim/pll_fracn/tb_pex_fracn_gear.spice
```

## Author

Raihan Fauzy Ferdyansyah — Department of Electrical and Information Engineering (DTETI), Universitas Gadjah Mada (`raihanfauzyferdyansyah@mail.ugm.ac.id`).
