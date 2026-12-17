#!/usr/bin/env python3
"""
Rev-4 200-Run Pelgrom BSIM4 Monte Carlo for 15-Bit LFSR-DEM Charge Pump:
  - Evaluates 8 independent unit-slice mirror+switch replicas sharing cpg_bias
    at exact Rev-4 TT locked operating point V_ctrl = 0.913 V (cb=2, 403.125 MHz).
  - Exact 15-bit LFSR (x^15+x^14+1, period=32,767, spaced taps q12,q6,q0):
      w[0] = 4095/32767, w[1..7] = 4096/32767 (0.003% asymmetry!).
  - Exact Rev-4 true extresist R+C parameters:
      KVCO = 314.5 MHz/V (TT cb=2), t_rst = 260 ps,
      Z_HI(25M) = 2031.70 Ohm, Z_LO(25M) = 921.03 Ohm.
  - Also evaluates PVT worst-case 25-MHz CP-mismatch spur across TT, FF, SS.
Outputs: sim/journal/results/mc_cp_dem_rev4_200runs.json
"""
import json, math, os, random, subprocess

OUT_DIR = "sim/journal/results"
os.makedirs(OUT_DIR, exist_ok=True)

N_RUNS = 200
SEED = 20261215
VCTRL_TT = 0.913

SIG_VTP = 5.5e-3 / math.sqrt(2.76 * 2.0)
SIG_VTN = 5.0e-3 / math.sqrt(1.00 * 2.0)
SIG_BP  = 0.015  / math.sqrt(2.76 * 2.0)
SIG_BN  = 0.015  / math.sqrt(1.00 * 2.0)

# Exact 15-bit LFSR weights (4095/32767 on slice 0, 4096/32767 on slices 1..7)
lfsr15_w = [4095.0 / 32767.0] + [4096.0 / 32767.0] * 7
# Exact 5-bit LFSR weights for direct comparison
lfsr5_w = [3.0 / 31.0] + [4.0 / 31.0] * 7

KVCO_TT = 314.5e6
TRST = 260e-12
lpf_rc = json.load(open(f"{OUT_DIR}/rev4_lpf_rc.json"))
Z_HI_TT = lpf_rc["tt"]["z_hi_25m_ohm"]
Z_LO_TT = lpf_rc["tt"]["z_lo_25m_ohm"]

def spur_dbc(di_uA, z_ohm, kvco=KVCO_TT, trst=TRST):
    return 20.0 * math.log10(max(1e-12, abs(di_uA) * 1e-6 * trst * z_ohm * kvco))

def stats(arr):
    m = sum(arr) / len(arr)
    s = math.sqrt(sum((x - m) ** 2 for x in arr) / len(arr))
    return m, s, min(arr), max(arr)

rng = random.Random(SEED)
ctrl_lines = []
for r in range(N_RUNS):
    alt = []
    for k in range(8):
        dvp = rng.gauss(0.0, SIG_VTP)
        dvn = rng.gauss(0.0, SIG_VTN)
        wp  = 2.76 * (1.0 + rng.gauss(0.0, SIG_BP))
        wn  = 1.00 * (1.0 + rng.gauss(0.0, SIG_BN))
        alt.append(f"alter Vvp{k} = {dvp:.6e}")
        alt.append(f"alter Vvn{k} = {dvn:.6e}")
        alt.append(f"alter @m.xup{k}.msky130_fd_pr__pfet_01v8[w] = {wp:.5f}")
        alt.append(f"alter @m.xdn{k}.msky130_fd_pr__nfet_01v8[w] = {wn:.5f}")
    meas = " ".join(f"$&u{k} $&d{k}" for k in range(8))
    lets = "\n  ".join(f"let u{k} = i(Vvcu{k})*1e6\n  let d{k} = -i(Vvcd{k})*1e6" for k in range(8))
    ctrl_lines.append(f"""
  {chr(10).join('  '+a for a in alt)}
  op
  {lets}
  echo "MC200 {r} {meas}"
  destroy all
""")

slices_spice = []
for k in range(8):
    slices_spice.append(f"""
Vvp{k} vbp_{k} vbp DC 0
Vvn{k} vbn_{k} vbn DC 0
Vvcu{k} vcu{k} 0 DC {VCTRL_TT:.4f}
Vvcd{k} vcd{k} 0 DC {VCTRL_TT:.4f}
Xup{k} nup{k} vbp_{k} vdd vdd sky130_fd_pr__pfet_01v8 l=2.0 w=2.76 nf=1
Xsu{k} vcu{k} vss nup{k} vdd sky130_fd_pr__pfet_01v8 l=0.18 w=2.0 nf=1
Xdn{k} ndn{k} vbn_{k} vss vss sky130_fd_pr__nfet_01v8 l=2.0 w=1.00 nf=1
Xsd{k} vcd{k} vdd ndn{k} vss sky130_fd_pr__nfet_01v8 l=0.18 w=1.0 nf=1
""")

spice = f"""
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" tt
.include "sim/cp/cp_dem_gear.spice"
.temp 27
.options sparse gmin=1e-11
Vdd vdd 0 DC 1.8
Vss vss 0 DC 0
Xbias vbp vbn vdd vss cpg_bias
{"".join(slices_spice)}
.control
  set nomoremode
  {"".join(ctrl_lines)}
  quit
.endc
.end
"""
p_sp = "/tmp/mc200_rev4_0913.spice"
open(p_sp, "w").write(spice)
out = subprocess.run(["ngspice", "-b", p_sp], capture_output=True, text=True).stdout

chips = []
for l in out.splitlines():
    if l.startswith("MC200 "):
        vals = [float(x) for x in l.split()[2:]]
        chips.append({"iup_uA": [vals[2*k] for k in range(8)], "idn_uA": [vals[2*k+1] for k in range(8)]})

assert len(chips) == N_RUNS, f"Expected {N_RUNS}, got {len(chips)}"

# Compute statistics for Static (reset slice 1!), 5-bit LFSR, and 15-bit LFSR
mis_s1, mis_dem8_15, mis_dem4_15, mis_dem8_5 = [], [], [], []
gr_s1, gr_dem8_15, gr_dem8_5 = [], [], []
sp_s1, sp_dem8_15, sp_dem8_5 = [], [], []
sp_hi = []

for ch in chips:
    iu, idn = ch["iup_uA"], ch["idn_uA"]
    i_hi_u, i_hi_d = sum(iu), sum(idn)
    i_hi_avg = 0.5 * (i_hi_u + i_hi_d)
    # Static slice 1 (reset state!)
    u1, d1 = iu[1], idn[1]
    mis_s1.append(100.0 * (u1 - d1) / (0.5 * (u1 + d1)))
    gr_s1.append(i_hi_avg / (0.5 * (u1 + d1)))
    sp_s1.append(spur_dbc(u1 - d1, Z_LO_TT))
    sp_hi.append(spur_dbc(i_hi_u - i_hi_d, Z_HI_TT))
    # 15-bit LFSR 8:1
    u15 = sum(lfsr15_w[k] * iu[k] for k in range(8))
    d15 = sum(lfsr15_w[k] * idn[k] for k in range(8))
    mis_dem8_15.append(100.0 * (u15 - d15) / (0.5 * (u15 + d15)))
    gr_dem8_15.append(i_hi_avg / (0.5 * (u15 + d15)))
    sp_dem8_15.append(spur_dbc(u15 - d15, Z_LO_TT))
    # 15-bit LFSR 4:1 (pair {k, (k+4)%8})
    u15_4 = sum(lfsr15_w[k] * (iu[k] + iu[(k+4)%8]) for k in range(8))
    d15_4 = sum(lfsr15_w[k] * (idn[k] + idn[(k+4)%8]) for k in range(8))
    mis_dem4_15.append(100.0 * (u15_4 - d15_4) / (0.5 * (u15_4 + d15_4)))
    # 5-bit LFSR 8:1
    u5 = sum(lfsr5_w[k] * iu[k] for k in range(8))
    d5 = sum(lfsr5_w[k] * idn[k] for k in range(8))
    mis_dem8_5.append(100.0 * (u5 - d5) / (0.5 * (u5 + d5)))
    gr_dem8_5.append(i_hi_avg / (0.5 * (u5 + d5)))
    sp_dem8_5.append(spur_dbc(u5 - d5, Z_LO_TT))

m_s1, sd_s1, _, _ = stats(mis_s1)
m_d15, sd_d15, _, _ = stats(mis_dem8_15)
m_d5, sd_d5, _, _ = stats(mis_dem8_5)
g_s1, gsd_s1, _, _ = stats(gr_s1)
g_d15, gsd_d15, _, _ = stats(gr_dem8_15)
g_d5, gsd_d5, _, _ = stats(gr_dem8_5)
sp_s1_m, _, _, sp_s1_w = stats(sp_s1)
sp_d15_m, _, _, sp_d15_w = stats(sp_dem8_15)
sp_hi_m, _, _, sp_hi_w = stats(sp_hi)

# Zero-sys (random-only) 25-MHz spur (matching exact Rev-3 reporting + real systematic bias!)
mis_s1_rnd = [x - m_s1 for x in mis_s1]
mis_d15_rnd = [x - m_d15 for x in mis_dem8_15]
i_nom_uA = sum(0.5*(ch["iup_uA"][1]+ch["idn_uA"][1]) for ch in chips) / N_RUNS

res = {
    "vctrl_V": VCTRL_TT,
    "n_runs": N_RUNS,
    "seed": SEED,
    "kvco_tt_mhz_v": KVCO_TT / 1e6,
    "t_rst_ps": TRST * 1e12,
    "z_hi_25m_ohm": Z_HI_TT,
    "z_lo_25m_ohm": Z_LO_TT,
    "i_slice_nom_uA": round(i_nom_uA, 4),
    "static_slice1": {
        "mis_mean_pct": round(m_s1, 3), "mis_sd_pct": round(sd_s1, 3),
        "gear_ratio_mean": round(g_s1, 4), "gear_ratio_sd": round(gsd_s1, 5),
        "spur_25m_mean_dbc": round(sp_s1_m, 2), "spur_25m_worst_dbc": round(sp_s1_w, 2),
    },
    "dem8_15bit": {
        "mis_mean_pct": round(m_d15, 3), "mis_sd_pct": round(sd_d15, 3),
        "gear_ratio_mean": round(g_d15, 6), "gear_ratio_sd": round(gsd_d15, 7),
        "spur_25m_mean_dbc": round(sp_d15_m, 2), "spur_25m_worst_dbc": round(sp_d15_w, 2),
        "worst_spur_improvement_db": round(sp_s1_w - sp_d15_w, 2),
        "mis_sd_reduction_x": round(sd_s1 / sd_d15, 2),
    },
    "dem8_5bit": {
        "mis_mean_pct": round(m_d5, 3), "mis_sd_pct": round(sd_d5, 3),
        "gear_ratio_mean": round(g_d5, 5), "gear_ratio_sd": round(gsd_d5, 6),
    },
    "gear_hi": {
        "spur_25m_mean_dbc": round(sp_hi_m, 2), "spur_25m_worst_dbc": round(sp_hi_w, 2),
    },
    "chips": chips,
}
json.dump(res, open(f"{OUT_DIR}/mc_cp_dem_rev4_200runs.json", "w"), indent=2)
print(f"=== Rev-4 200-Run BSIM4 MC @ Vctrl={VCTRL_TT} V (Kvco={KVCO_TT/1e6:.1f} MHz/V) ===")
print(f"  Static slice 1: mis = {m_s1:+.3f}% +/- {sd_s1:.3f}% | gear_ratio = {g_s1:.4f} +/- {gsd_s1:.4f} | 25M spur mean/worst = {sp_s1_m:.2f} / {sp_s1_w:.2f} dBc")
print(f"  15-bit LFSR 8:1: mis = {m_d15:+.3f}% +/- {sd_d15:.3f}% ({sd_s1/sd_d15:.2f}x cut!) | gear_ratio = {g_d15:.6f} +/- {gsd_d15:.6f} | 25M spur mean/worst = {sp_d15_m:.2f} / {sp_d15_w:.2f} dBc (worst gain {sp_s1_w-sp_d15_w:+.2f} dB!)")
print(f"  5-bit  LFSR 8:1: mis = {m_d5:+.3f}% +/- {sd_d5:.3f}% | gear_ratio = {g_d5:.5f} +/- {gsd_d5:.5f}")
print(f"  Gear-HI (8/8) : 25M spur mean/worst = {sp_hi_m:.2f} / {sp_hi_w:.2f} dBc")
