#!/usr/bin/env python3
"""
Step 1 (Final Patch): 200-Run Pelgrom Monte Carlo Sensitivity & Bias Synchronization
Runs identical 200-trial Sky130 BSIM4 Pelgrom MC (SEED=20261215; Avt_n=5.0 mV*um,
Avt_p=5.5 mV*um, Abeta=1.5%*um) on 8 independent unit-slice mirror+switch replicas
sharing cpg_bias at BOTH V_ctrl = 0.744 V (locked TT 400 MHz operating point) and
V_ctrl = 0.800 V (legacy bias point).
Also synchronizes analytical 25-MHz spur parameters to Rev-3 TT full-R+C PEX
(KVCO = 513.82 MHz/V, t_rst = 260 ps, Z_HI = 2032.51 Ohm, Z_LO = 922.51 Ohm).
Saves primary 0.744 V results to sim/journal/results/mc_cp_dem_200runs.json and
full 0.744 V vs. 0.800 V comparison to sim/journal/results/mc_cp_dem_200_0744_vs_080.json.
"""
import json
import math
import os
import random
import subprocess

OUT_DIR = "sim/journal/results"
os.makedirs(OUT_DIR, exist_ok=True)

N_RUNS = 200
SEED = 20261215

# Pelgrom parameters for Sky130 1.8V FETs (W_p=2.76, L=2.0 -> 5.52 um^2; W_n=1.00, L=2.0 -> 2.00 um^2)
SIG_VTP = 5.5e-3 / math.sqrt(2.76 * 2.0)   # 2.341 mV
SIG_VTN = 5.0e-3 / math.sqrt(1.00 * 2.0)   # 3.536 mV
SIG_BP  = 0.015  / math.sqrt(2.76 * 2.0)   # 0.638%
SIG_BN  = 0.015  / math.sqrt(1.00 * 2.0)   # 1.061%

# Exact 31-state 5-bit maximal-length LFSR sequence (x^5 + x^2 + 1, seed=00001)
lfsr_seq = []
st = 1
for _ in range(31):
    lfsr_seq.append(st & 7)
    fb = ((st >> 4) ^ (st >> 1)) & 1
    st = ((st << 1) & 0x1F) | fb
lfsr_w = [lfsr_seq.count(k) / 31.0 for k in range(8)]

# Load exact Rev-3 TT full-R+C PEX parameters
pvt = json.load(open(f"{OUT_DIR}/pvt_rc_rev3.json"))
KVCO = pvt["vco_pvt_rc"]["TT_27C_1p80V"]["kvco_400_mhz_v"] * 1e6  # 513.82e6 Hz/V
TRST = 260e-12
Z_HI = pvt["lpf_rc_ac"]["Z_HI_Ohm"]["25M"]  # 2032.51 Ohm
Z_LO = pvt["lpf_rc_ac"]["Z_LO_Ohm"]["25M"]  # 922.514 Ohm

def spur_dbc(di_uA, z_ohm, kvco=KVCO, trst=TRST):
    return 20.0 * math.log10(max(1e-12, abs(di_uA) * 1e-6 * trst * z_ohm * kvco))

def stats(arr):
    m = sum(arr) / len(arr)
    s = math.sqrt(sum((x - m) ** 2 for x in arr) / len(arr))
    return m, s, min(arr), max(arr)

def run_mc_at_vctrl(vc_val):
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
Vvcu{k} vcu{k} 0 DC {vc_val:.4f}
Vvcd{k} vcd{k} 0 DC {vc_val:.4f}
Xup{k} nup{k} vbp_{k} vdd vdd sky130_fd_pr__pfet_01v8 l=2.0 w=2.76 nf=1
Xsu{k} vcu{k} vss nup{k} vdd sky130_fd_pr__pfet_01v8 l=0.18 w=2.0 nf=1
Xdn{k} ndn{k} vbn_{k} vss vss sky130_fd_pr__nfet_01v8 l=2.0 w=1.00 nf=1
Xsd{k} vcd{k} vdd ndn{k} vss sky130_fd_pr__nfet_01v8 l=0.18 w=1.0 nf=1
""")

    spice = f"""* 200-Run Pelgrom Monte Carlo on 8 Independent CP Slice Replicas (TT 27C, 1.80V, Vctrl={vc_val:.3f}V)
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" tt
.include "sim/cp/cp_dem_gear.spice"
.temp 27
Vdd vdd 0 DC 1.8
Vss vss 0 DC 0
Xbias vbp vbn vdd vss cpg_bias
{''.join(slices_spice)}
.control
  set num_threads=2
{''.join(ctrl_lines)}
  quit
.endc
.end
"""
    tb_path = f"/tmp/tb_mc_cp_dem_200_{vc_val:.3f}.spice"
    with open(tb_path, "w") as f:
        f.write(spice)
    res = subprocess.run(["ngspice", "-b", tb_path], capture_output=True, text=True)
    os.remove(tb_path)
    if res.returncode != 0:
        raise RuntimeError(f"ngspice failed @ {vc_val}V: {res.stderr[:400]}")

    trials = []
    for line in res.stdout.splitlines():
        if line.startswith("MC200 "):
            p = line.split()
            vals = [float(x) for x in p[2:]]
            trials.append((vals[0::2], vals[1::2]))
    if len(trials) != N_RUNS:
        raise RuntimeError(f"Expected {N_RUNS} trials, got {len(trials)}")

    mis_81_stat_pct, mis_81_dem_pct, mis_41_stat_pct, mis_41_dem_pct = [], [], [], []
    sp_hi, sp_81_stat, sp_81_dem, sp_41_stat, sp_41_dem = [], [], [], [], []
    ratio_81_stat, ratio_81_dem, ratio_41_stat, ratio_41_dem = [], [], [], []

    for ups, dns in trials:
        u_hi, d_hi = sum(ups), sum(dns)
        u8s, d8s = ups[1], dns[1]
        u8d = sum(w * u for w, u in zip(lfsr_w, ups))
        d8d = sum(w * d for w, d in zip(lfsr_w, dns))
        u4s, d4s = ups[1] + ups[5], dns[1] + dns[5]
        u4d = sum(w * (ups[k] + ups[(k + 4) % 8]) for k, w in enumerate(lfsr_w))
        d4d = sum(w * (dns[k] + dns[(k + 4) % 8]) for k, w in enumerate(lfsr_w))

        mis_81_stat_pct.append(100.0 * (u8s - d8s) / (0.5 * (u8s + d8s)))
        mis_81_dem_pct.append(100.0 * (u8d - d8d) / (0.5 * (u8d + d8d)))
        mis_41_stat_pct.append(100.0 * (u4s - d4s) / (0.5 * (u4s + d4s)))
        mis_41_dem_pct.append(100.0 * (u4d - d4d) / (0.5 * (u4d + d4d)))

        sp_hi.append(spur_dbc(u_hi - d_hi, Z_HI))
        sp_81_stat.append(spur_dbc(u8s - d8s, Z_LO))
        sp_81_dem.append(spur_dbc(u8d - d8d, Z_LO))
        sp_41_stat.append(spur_dbc(u4s - d4s, Z_LO))
        sp_41_dem.append(spur_dbc(u4d - d4d, Z_LO))

        ratio_81_stat.append((u_hi + d_hi) / (u8s + d8s))
        ratio_81_dem.append((u_hi + d_hi) / (u8d + d8d))
        ratio_41_stat.append((u_hi + d_hi) / (u4s + d4s))
        ratio_41_dem.append((u_hi + d_hi) / (u4d + d4d))

    return {
        "vctrl_V": vc_val,
        "topology": "8 independent unit-slice mirror+switch replicas sharing cpg_bias (DC op)",
        "spur_params": {"kvco_hz_v": KVCO, "t_rst_s": TRST, "z_hi_ohm": Z_HI, "z_lo_ohm": Z_LO},
        "n_runs": len(trials),
        "seed": SEED,
        "lfsr_weights": lfsr_w,
        "mis_pct": {
            "8to1_static": stats(mis_81_stat_pct),
            "8to1_dem":    stats(mis_81_dem_pct),
            "4to1_static": stats(mis_41_stat_pct),
            "4to1_dem":    stats(mis_41_dem_pct),
        },
        "spur_25m_dbc": {
            "gear_hi":     stats(sp_hi),
            "8to1_static": stats(sp_81_stat),
            "8to1_dem":    stats(sp_81_dem),
            "4to1_static": stats(sp_41_stat),
            "4to1_dem":    stats(sp_41_dem),
        },
        "gear_ratio": {
            "8to1_static": stats(ratio_81_stat),
            "8to1_dem":    stats(ratio_81_dem),
            "4to1_static": stats(ratio_41_stat),
            "4to1_dem":    stats(ratio_41_dem),
        },
        "raw_spurs": {
            "gear_hi":     sorted(sp_hi),
            "8to1_static": sorted(sp_81_stat),
            "8to1_dem":    sorted(sp_81_dem),
            "4to1_dem":    sorted(sp_41_dem),
        },
        "raw_ratios": {
            "8to1_static": ratio_81_stat,
            "8to1_dem":    ratio_81_dem,
        },
        "raw_branch_uA": [{"ups": [round(x, 6) for x in u], "dns": [round(x, 6) for x in d]} for u, d in trials],
    }

if __name__ == "__main__":
    print("Running 200-trial BSIM4 Pelgrom MC at V_ctrl = 0.744 V and 0.800 V...", flush=True)
    r_744 = run_mc_at_vctrl(0.744)
    r_800 = run_mc_at_vctrl(0.800)

    # Save primary 0.744 V dataset to mc_cp_dem_200runs.json
    with open(f"{OUT_DIR}/mc_cp_dem_200runs.json", "w") as f:
        json.dump(r_744, f, indent=2)

    # Save side-by-side comparison (without bulky raw_branch_uA)
    cmp_out = {}
    for lbl, r in [("0.744V", r_744), ("0.800V", r_800)]:
        cmp_out[lbl] = {k: r[k] for k in ("vctrl_V", "spur_params", "mis_pct", "spur_25m_dbc", "gear_ratio")}
    with open(f"{OUT_DIR}/mc_cp_dem_200_0744_vs_080.json", "w") as f:
        json.dump(cmp_out, f, indent=2)

    for lbl, r in [("0.744 V (PRIMARY, Rev-3 Kvco/trst)", r_744), ("0.800 V (COMPARE, Rev-3 Kvco/trst)", r_800)]:
        print(f"\n=== {lbl} ===")
        for k in ("8to1_static", "8to1_dem", "4to1_static", "4to1_dem"):
            m, s, lo, hi = r["mis_pct"][k]
            print(f"  Mis%  [{k:11s}]: mean={m:+.3f}%, std={s:.3f}%, range=[{lo:+.2f}%, {hi:+.2f}%]")
        red = r["mis_pct"]["8to1_static"][1] / r["mis_pct"]["8to1_dem"][1]
        print(f"  --> 8:1 SD reduction: {red:.2f}x")
        for k in ("gear_hi", "8to1_static", "8to1_dem", "4to1_dem"):
            m, s, lo, hi = r["spur_25m_dbc"][k]
            print(f"  25MHz [{k:11s}]: mean={m:6.2f} dBc, worst={hi:6.2f} dBc")
        print(f"  --> 8:1 25-MHz worst gain: {r['spur_25m_dbc']['8to1_static'][3] - r['spur_25m_dbc']['8to1_dem'][3]:.2f} dB, mean gain: {r['spur_25m_dbc']['8to1_static'][0] - r['spur_25m_dbc']['8to1_dem'][0]:.2f} dB")
        for k in ("8to1_static", "8to1_dem", "4to1_static", "4to1_dem"):
            m, s, lo, hi = r["gear_ratio"][k]
            print(f"  Ratio [{k:11s}]: {m:.4f} +/- {s:.4f} ({100*s/m:.3f}% SD)")
    print(f"\nSaved {OUT_DIR}/mc_cp_dem_200runs.json and {OUT_DIR}/mc_cp_dem_200_0744_vs_080.json")
