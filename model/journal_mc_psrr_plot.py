#!/usr/bin/env python3
"""
Generate Publication Figure: docs/fracn/06_journal_mc_psrr.svg
  Panel 1: 50-Run Sky130 Pelgrom Monte Carlo Reference Spur Distribution (Gear-HI vs Gear-LO)
  Panel 2: VCO Post-Layout PEX Supply Sensitivity (Kvdd = 257.3 MHz/V) & Closed-Loop Supply Rejection (PSRR)
  Panel 3: 50-Run CP Gear Ratio (I_HI / I_LO = 7.948x +/- 0.127x) Across Monte Carlo Trials
"""
import json, math, os, sys
sys.path.insert(0, os.path.dirname(__file__))
import svg_plot

mc = json.load(open("sim/journal/results/mc_cp_50runs.json"))
vp = json.load(open("sim/journal/results/vco_trnoise_psrr.json"))

rows = mc["rows"]
n = len(rows)
trials = list(range(1, n + 1))

t_rst, fref, kvco = 260e-12, 25e6, 343e6
z_hi, z_lo = 2190.0, 1220.0
spur_hi = [20*math.log10(max(1e-12, (abs(r[0]-r[1])*1e-6 * t_rst * fref) * z_hi * kvco / (2*fref))) for r in rows]
spur_lo = [20*math.log10(max(1e-12, (abs(r[2]-r[3])*1e-6 * t_rst * fref) * z_lo * kvco / (2*fref))) for r in rows]
ratios  = [(r[0]+r[1]) / (r[2]+r[3]) for r in rows]

# Panel 1: Sorted Monte Carlo Reference Spur (Empirical CDF / Rank Plot)
sh_sort = sorted(spur_hi)
sl_sort = sorted(spur_lo)
pct = [100.0 * (i + 0.5) / n for i in range(n)]

p1 = svg_plot.Panel(
    title="50-Run Sky130 Pelgrom Monte Carlo: Reference Spur Distribution (Gear-HI vs. Gear-LO)",
    xlabel="Monte Carlo Cumulative Percentile (%)",
    ylabel="Reference Spur (dBc)",
    xlim=(0, 100), ylim=(-125, -65),
)
p1.plot(pct, sh_sort, f"Gear-HI (20 uA, 2nd-ord): mean={mc['spur_hi_dbc'][0]:.1f}, max={mc['spur_hi_dbc'][3]:.1f} dBc", "#ef4444", width=2.4)
p1.plot(pct, sl_sort, f"Gear-LO (2.5 uA, 3rd-ord): mean={mc['spur_lo_dbc'][0]:.1f}, max={mc['spur_lo_dbc'][3]:.1f} dBc", "#10b981", width=2.6)
p1.hline(-70.0, "#94a3b8", "-70 dBc Journal Spec")
p1.annotations = [
    f"Sky130 Pelgrom: Avt=5.0/5.5 mV*um, Abeta=1.5%*um (L=2.0 um mirrors)",
    f"Gear-LO improves Ref Spur by +27.4 dB mean (worst-case -91.6 dBc)",
]

# Panel 2: Closed-Loop Supply Noise Rejection (|1 - H_CL(f)|) & Output Spur for 10 mVpp AVDD Ripple
# Using exact closed-loop transfer functions from journal_pn_analysis
freqs = [10.0 ** (3.0 + 5.0 * i / 299.0) for i in range(300)]
def cl_psrr_db(f, gear_hi):
    s = 1j * 2.0 * math.pi * f
    C1 = 37.63e-12
    Icp = 20.0e-6 if gear_hi else 2.5e-6
    if gear_hi:
        Z1 = 15.78e3 + 1.0/(s*C1); Z2 = 1.0/(s*2.91e-12)
        Ztr = (Z1*Z2)/(Z1+Z2)
    else:
        Z1 = 39.45e3 + 1.0/(s*C1); Z2 = 1.0/(s*1.45e-12); Z3 = 1.0/(s*1.45e-12)
        Zp = (Z1*Z2)/(Z1+Z2); Zrc = 15.78e3 + Z3
        Ztr = ((Zp*Zrc)/(Zp+Zrc)) * (Z3/Zrc)
    G = (Icp * Ztr * 343e6) / (1j * 2.0 * math.pi * f * 16.125)
    H_hp = 1.0 / (1.0 + G)
    return 20.0 * math.log10(max(1e-6, abs(H_hp)))

psrr_hi = [cl_psrr_db(f, True)  for f in freqs]
psrr_lo = [cl_psrr_db(f, False) for f in freqs]

p2 = svg_plot.Panel(
    title="Closed-Loop Supply Noise Transfer |H_HP(f)| (Measured VCO PEX Kvdd = 257.3 MHz/V Static / 257.7 MHz/V @ 10 MHz)",
    xlabel="AVDD Supply Ripple Frequency (Hz)",
    ylabel="Loop Attenuation |1 - H_CL(f)| (dB)",
    xlog=True, xlim=(1e3, 1e8), ylim=(-60.0, 10.0),
)
p2.plot(freqs, psrr_hi, "Gear-HI Mode (fBW = 989 kHz, PM = 60 deg)", "#3b82f6", width=2.4)
p2.plot(freqs, psrr_lo, "Gear-LO Mode (fBW = 318 kHz, PM = 57 deg)", "#10b981", width=2.4)
p2.hline(0.0, "#64748b", "0 dB (Unattenuated VCO Kvdd)")
p2.annotations = [
    f"VCO PEX AVDD Sweep: 360.1 MHz (1.62V) -> 410.4 MHz (1.80V) -> 453.2 MHz (1.98V)",
    f"10 MHz 50 mVpp Ripple (unregulated): +/-6.44 MHz FM (beta=0.644 -> -9.8 dBc); 1 mVpp LDO -> -43.8 dBc",
    f"In-band rejection @ 50 kHz: -26 dB (Gear-LO) / -36 dB (Gear-HI)",
]

# Panel 3: Monte Carlo 8:1 Gear Ratio Stability Across All 50 Trials
p3 = svg_plot.Panel(
    title="50-Run Sky130 Pelgrom Monte Carlo: 8:1 Unit-Finger Gear Ratio (I_HI / I_LO) Stability",
    xlabel="Monte Carlo Trial Index",
    ylabel="Gear Ratio (I_HI / I_LO)",
    xlim=(1, n), ylim=(7.4, 8.5),
)
p3.plot(trials, ratios, f"Simulated I_HI / I_LO (mean={mc['gear_ratio'][0]:.3f}x, 1-sigma={mc['gear_ratio'][1]:.3f}x)", "#8b5cf6", width=2.2)
p3.hline(8.0, "#0f172a", "Ideal 8.00x (1+7 unit fingers)")
p3.hline(mc["gear_ratio"][0] + 3*mc["gear_ratio"][1], "#f59e0b", "+3-sigma")
p3.hline(mc["gear_ratio"][0] - 3*mc["gear_ratio"][1], "#f59e0b", "-3-sigma")
p3.annotations = [
    f"Gear-HI I_UP/I_DN: {mc['iup_hi'][0]:.2f}+/-{mc['iup_hi'][1]:.2f} uA / {mc['idn_hi'][0]:.2f}+/-{mc['idn_hi'][1]:.2f} uA",
    f"Gear-LO I_UP/I_DN: {mc['iup_lo'][0]:.2f}+/-{mc['iup_lo'][1]:.2f} uA / {mc['idn_lo'][0]:.2f}+/-{mc['idn_lo'][1]:.2f} uA",
]

os.makedirs("docs/fracn", exist_ok=True)
svg_plot.save_svg(
    "docs/fracn/06_journal_mc_psrr.svg",
    [p1, p2, p3], width=1060, panel_height=295,
    title="SkyWater SKY130 Fractional-N PLL — 50-Run Monte Carlo Mismatch & Supply Noise Rejection (PSRR)",
)
print("Saved docs/fracn/06_journal_mc_psrr.svg")
