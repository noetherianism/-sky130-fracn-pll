#!/usr/bin/env python3
"""
Journal Verification 6B: 50-Run Sky130 Pelgrom Monte Carlo Mismatch on cp_gear_20u_2p5u
Single-load ngspice session (~12 seconds for all 50 trials!) using Sky130 Pelgrom constants:
  NFET: Avt = 5.0 mV*um, Abeta = 1.5%*um
  PFET: Avt = 5.5 mV*um, Abeta = 1.5%*um
"""
import math, os, random, subprocess, json

random.seed(20261215)
N_RUNS = 50
OUT_DIR = "sim/journal/results"
os.makedirs(OUT_DIR, exist_ok=True)

AVT_N, ABETA_N = 5.0e-3, 0.015
AVT_P, ABETA_P = 5.5e-3, 0.015

base_net = open("sim/cp/cp_gear_20u_2p5u.spice").read()
# Expose 5 Pelgrom mismatch gate-offset pins directly from top-level testbench (clean alter Vvt1..5!)
net = base_net.replace(
    ".subckt cpg_bias vbp_cp vbn_cp vdd vss",
    ".subckt cpg_bias vbp_cp vbn_cp dvt5 vdd vss"
).replace(
    "Xm_nmir vbp_cp vbn_cp vss vss sky130_fd_pr__nfet_01v8 l=2.0 w=8.0 nf=4",
    "Ebmir vbn_bmir vbn_cp dvt5 0 1.0\nXm_nmir vbp_cp vbn_bmir vss vss sky130_fd_pr__nfet_01v8 l=2.0 w=8.0 nf=4"
).replace(
    ".subckt cp_gear_20u_2p5u up upb dn dnb gear_hi gear_hib vctrl vdd vss",
    ".subckt cp_gear_20u_2p5u up upb dn dnb gear_hi gear_hib vctrl dvt1 dvt2 dvt3 dvt4 dvt5 vdd vss"
).replace(
    "Xbias vbp_cp vbn_cp vdd vss cpg_bias",
    "Xbias vbp_cp vbn_cp dvt5 vdd vss cpg_bias"
).replace(
    "Xm_iup_lo   n_up_lo vbp_cp vdd vdd sky130_fd_pr__pfet_01v8 l=2.0 w=3.0 nf=1",
    "Euplo vbp_uplo vbp_cp dvt1 0 1.0\nXm_iup_lo   n_up_lo vbp_uplo vdd vdd sky130_fd_pr__pfet_01v8 l=2.0 w=3.0 nf=1"
).replace(
    "Xm_idn_lo   n_dn_lo vbn_cp vss vss sky130_fd_pr__nfet_01v8 l=2.0 w=1.0 nf=1",
    "Ednlo vbn_dnlo vbn_cp dvt2 0 1.0\nXm_idn_lo   n_dn_lo vbn_dnlo vss vss sky130_fd_pr__nfet_01v8 l=2.0 w=1.0 nf=1"
).replace(
    "Xm_iup_hi   n_up_hi vbp_hi vdd vdd sky130_fd_pr__pfet_01v8 l=2.0 w=21.0 nf=7",
    "Euphi vbp_uphi vbp_hi dvt3 0 1.0\nXm_iup_hi   n_up_hi vbp_uphi vdd vdd sky130_fd_pr__pfet_01v8 l=2.0 w=21.0 nf=7"
).replace(
    "Xm_idn_hi   n_dn_hi vbn_hi vss vss sky130_fd_pr__nfet_01v8 l=2.0 w=7.0 nf=7",
    "Ednhi vbn_dnhi vbn_hi dvt4 0 1.0\nXm_idn_hi   n_dn_hi vbn_dnhi vss vss sky130_fd_pr__nfet_01v8 l=2.0 w=7.0 nf=7"
)
assert all(k in net for k in ["Ebmir", "Euplo", "Ednlo", "Euphi", "Ednhi"]), "MC substitution missed!"

def dv_eff(avt, abeta, w, l, vov):
    dvt = random.gauss(0.0, avt / math.sqrt(w * l))
    db  = random.gauss(0.0, abeta / math.sqrt(w * l))
    return dvt - 0.5 * vov * db

cmds = []
for i in range(N_RUNS):
    v1 = dv_eff(AVT_P, ABETA_P,  3.0, 2.0, 0.28)
    v2 = dv_eff(AVT_N, ABETA_N,  1.0, 2.0, 0.24)
    v3 = dv_eff(AVT_P, ABETA_P, 21.0, 2.0, 0.28)
    v4 = dv_eff(AVT_N, ABETA_N,  7.0, 2.0, 0.24)
    v5 = dv_eff(AVT_N, ABETA_N,  8.0, 2.0, 0.24)
    cmds.append(f"""
  alter Vvt1 = {v1:.6e}
  alter Vvt2 = {v2:.6e}
  alter Vvt3 = {v3:.6e}
  alter Vvt4 = {v4:.6e}
  alter Vvt5 = {v5:.6e}
  alter Vgh = 1.8
  alter Vghb = 0
  alter Vup = 1.8
  alter Vupb = 0
  alter Vdn = 0
  alter Vdnb = 1.8
  op
  let t1 = i(Vvc)*1e6
  set s1 = "$&t1"
  alter Vup = 0
  alter Vupb = 1.8
  alter Vdn = 1.8
  alter Vdnb = 0
  op
  let t2 = -i(Vvc)*1e6
  set s2 = "$&t2"
  alter Vgh = 0
  alter Vghb = 1.8
  op
  let t3 = -i(Vvc)*1e6
  set s3 = "$&t3"
  alter Vup = 1.8
  alter Vupb = 0
  alter Vdn = 0
  alter Vdnb = 1.8
  op
  let t4 = i(Vvc)*1e6
  set s4 = "$&t4"
  echo "MC_RES {i} $s1 $s2 $s4 $s3"
""")

tb = f"""* Single-Load 50-Run Sky130 Pelgrom Monte Carlo (cp_gear_20u_2p5u)
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" tt
{net}
.temp 27
.options gmin=1e-10 itl1=500
Vdd vdd 0 DC 1.8
Vss vss 0 DC 0
Vvc vc 0 DC 0.83
Vup up 0 DC 1.8
Vupb upb 0 DC 0
Vdn dn 0 DC 0
Vdnb dnb 0 DC 1.8
Vgh gh 0 DC 1.8
Vghb ghb 0 DC 0
Vvt1 dvt1 0 DC 0
Vvt2 dvt2 0 DC 0
Vvt3 dvt3 0 DC 0
Vvt4 dvt4 0 DC 0
Vvt5 dvt5 0 DC 0
Xcp up upb dn dnb gh ghb vc dvt1 dvt2 dvt3 dvt4 dvt5 vdd vss cp_gear_20u_2p5u

.control
{"".join(cmds)}
  quit
.endc
.end
"""

tb_path = f"{OUT_DIR}/tb_mc_cp_50.spice"
open(tb_path, "w").write(tb)
p = subprocess.run(["ngspice", "-b", tb_path], capture_output=True, text=True)

rows = []
for line in p.stdout.splitlines():
    if line.startswith("MC_RES"):
        parts = line.split()
        rows.append(tuple(float(x) for x in parts[2:6]))

if len(rows) != N_RUNS:
    print("STDERR:", p.stderr[-600:])
    print("STDOUT:", p.stdout[-600:])
    raise RuntimeError(f"Expected {N_RUNS} MC rows, got {len(rows)}")

def stats(arr):
    m = sum(arr) / len(arr)
    s = math.sqrt(sum((x - m)**2 for x in arr) / (len(arr) - 1))
    return m, s, min(arr), max(arr)

iup_hi = [r[0] for r in rows]
idn_hi = [r[1] for r in rows]
iup_lo = [r[2] for r in rows]
idn_lo = [r[3] for r in rows]
mis_hi = [100.0 * abs(r[0] - r[1]) / (0.5*(r[0]+r[1])) for r in rows]
mis_lo = [100.0 * abs(r[2] - r[3]) / (0.5*(r[2]+r[3])) for r in rows]
ratio  = [(r[0]+r[1]) / (r[2]+r[3]) for r in rows]

t_rst, fref, kvco = 260e-12, 25e6, 343e6
z_hi, z_lo = 2190.0, 1220.0
spur_hi = [20*math.log10(max(1e-12, (abs(r[0]-r[1])*1e-6 * t_rst * fref) * z_hi * kvco / (2*fref))) for r in rows]
spur_lo = [20*math.log10(max(1e-12, (abs(r[2]-r[3])*1e-6 * t_rst * fref) * z_lo * kvco / (2*fref))) for r in rows]

res = {
    "n_runs": N_RUNS,
    "rows": rows,
    "iup_hi": stats(iup_hi), "idn_hi": stats(idn_hi),
    "iup_lo": stats(iup_lo), "idn_lo": stats(idn_lo),
    "mis_hi_pct": stats(mis_hi), "mis_lo_pct": stats(mis_lo),
    "gear_ratio": stats(ratio),
    "spur_hi_dbc": stats(spur_hi), "spur_lo_dbc": stats(spur_lo),
}
json.dump(res, open(f"{OUT_DIR}/mc_cp_50runs.json", "w"), indent=2)
print(f"=== 50-RUN SKY130 PELGROM MONTE CARLO (cp_gear_20u_2p5u @ Vctrl=0.83V) ===")
print(f"  Gear-HI I_UP    : {res['iup_hi'][0]:.3f} +/- {res['iup_hi'][1]:.3f} uA (1-sigma)")
print(f"  Gear-HI I_DN    : {res['idn_hi'][0]:.3f} +/- {res['idn_hi'][1]:.3f} uA (1-sigma)")
print(f"  Gear-HI |dI/I|  : mean={res['mis_hi_pct'][0]:.2f}%, sigma={res['mis_hi_pct'][1]:.2f}%, max={res['mis_hi_pct'][3]:.2f}%")
print(f"  Gear-LO I_UP    : {res['iup_lo'][0]:.3f} +/- {res['iup_lo'][1]:.3f} uA (1-sigma)")
print(f"  Gear-LO I_DN    : {res['idn_lo'][0]:.3f} +/- {res['idn_lo'][1]:.3f} uA (1-sigma)")
print(f"  Gear-LO |dI/I|  : mean={res['mis_lo_pct'][0]:.2f}%, sigma={res['mis_lo_pct'][1]:.2f}%, max={res['mis_lo_pct'][3]:.2f}%")
print(f"  Gear Ratio HI/LO: {res['gear_ratio'][0]:.3f}x +/- {res['gear_ratio'][1]:.3f}x")
print(f"  Ref Spur (HI)   : mean={res['spur_hi_dbc'][0]:.1f} dBc, worst={res['spur_hi_dbc'][3]:.1f} dBc")
print(f"  Ref Spur (LO)   : mean={res['spur_lo_dbc'][0]:.1f} dBc, worst={res['spur_lo_dbc'][3]:.1f} dBc")
