#!/usr/bin/env python3
"""
Fast Exhaustive Full R+C PEX Verification of Rev-2 Registered-Modulus MMD (mmd_8to31_rc.spice)
Tests ALL 24 programmable ratios N = 8..31 at f_in = 550 MHz across TT, FF, and SS corners.
Uses .save v(fb) + destroy all + OMP_NUM_THREADS=2 for minimal RAM and zero thread thrashing.
"""
import concurrent.futures, json, os, subprocess

OUT_DIR = "sim/journal/results"
os.makedirs(OUT_DIR, exist_ok=True)

CORNERS = [
    ("TT_27C_1p80V",  "tt",  27, 1.80),
    ("FF_m40C_1p98V", "ff", -40, 1.98),
    ("SS_85C_1p62V",  "ss",  85, 1.62),
]

T_CLK = 1.0 / 550e6  # 1.8181818 ns

def run_corner(corner):
    cname, lib, temp, vdd = corner
    vth = vdd / 2.0
    half_pw = (T_CLK / 2.0) - 80e-12
    ctrl_lines = []
    for n in range(8, 32):
        bits = [(n >> b) & 1 for b in range(5)]
        t_stop_ns = max(95.0, 22.0 + 5.2 * n * T_CLK * 1e9)
        ctrl_lines.append(f"""
  alter Vp0 = {vdd if bits[0] else 0}
  alter Vp1 = {vdd if bits[1] else 0}
  alter Vp2 = {vdd if bits[2] else 0}
  alter Vp3 = {vdd if bits[3] else 0}
  alter Vp4 = {vdd if bits[4] else 0}
  tran 80p {t_stop_ns:.1f}n uic
  meas tran t1 when v(fb)={vth:.3f} rise=2 td=16n
  meas tran t2 when v(fb)={vth:.3f} rise=4 td=16n
  let ratio = (t2 - t1) / (2 * {T_CLK:.10e})
  echo "MMD550 {n} $&ratio"
  destroy all
""")
    spice = f"""* Exhaustive Rev-2 MMD Full R+C PEX @ 550 MHz ({cname})
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" {lib}
.include "sim/journal/rc_pex/mmd_8to31_rc.spice"
.temp {temp}
.options reltol=4e-3 vntol=3e-5 abstol=1e-11 gmin=1e-10
.save v(fb)

Vdd vdd 0 DC {vdd}
Vss vss 0 DC 0
Vclk clk 0 PULSE(0 {vdd} 0.5n 80p 80p {half_pw*1e9:.6f}n {T_CLK*1e9:.6f}n)
Vp0 p0 0 DC 0
Vp1 p1 0 DC 0
Vp2 p2 0 DC 0
Vp3 p3 0 DC 0
Vp4 p4 0 DC 0
Xmmd clk p0 p1 p2 p3 p4 fb vdd vss mmd_8to31
Cload fb 0 15f

.control
  set num_threads=2
{''.join(ctrl_lines)}
  quit
.endc
.end
"""
    path = f"{OUT_DIR}/tmp_mmd550_{cname}.spice"
    open(path, "w").write(spice)
    env = dict(os.environ, OMP_NUM_THREADS="2")
    r = subprocess.run(["ngspice", "-b", path], capture_output=True, text=True, env=env)
    os.remove(path)
    ratios = {}
    for line in r.stdout.splitlines():
        if line.startswith("MMD550 "):
            parts = line.split()
            if len(parts) >= 3:
                try:
                    ratios[int(parts[1])] = round(float(parts[2]), 4)
                except ValueError:
                    ratios[int(parts[1])] = None
    return cname, ratios

if __name__ == "__main__":
    all_res = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as ex:
        for cname, ratios in ex.map(run_corner, CORNERS):
            all_res[cname] = ratios
            passed = sum(1 for n in range(8, 32) if ratios.get(n) is not None and abs(ratios[n] - n) < 0.02)
            max_err = max((abs(ratios[n] - n) for n in range(8, 32) if ratios.get(n) is not None), default=99.0)
            fails = [(n, ratios.get(n)) for n in range(8, 32) if ratios.get(n) is None or abs(ratios[n] - n) >= 0.02]
            print(f"[{cname}] 550 MHz R+C PEX: {passed}/24 EXACT (max err = {max_err:.4f}, fails = {fails})", flush=True)
    out_path = f"{OUT_DIR}/mmd_exhaustive_550mhz_rc.json"
    json.dump({"freq_mhz": 550.0, "ratios_tested": list(range(8, 32)), "corners": all_res}, open(out_path, "w"), indent=2)
    print(f"Saved {out_path}", flush=True)
