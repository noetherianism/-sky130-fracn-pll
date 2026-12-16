#!/usr/bin/env python3
"""
Step 3: lock_det_vco Full-R+C PEX Pulse-Arrival Phase & Width Sweep
At f_VCO = 400 MHz (T_VCO = 2.5 ns) across TT (27C, 1.80V), FF (-40C, 1.98V),
and SS (85C, 1.62V), sweeps the pulse arrival phase across one full VCO period
(8 phase points: 0, 0.3125, ..., 2.1875 ns) AND sweeps pulse width from 6.00 ns
to 13.00 ns in 0.25 ns steps (29 widths per phase in a single pulse-train run,
spaced by 25.0 ns = 10 * T_VCO so every pulse shares the exact same VCO phase!).

Reports two metrics per corner:
  - t_win_any_ns: shortest pulse width that EVER triggers at any arrival phase
                  (critical for false-unlock margin above 6.25 ns MASH peak)
  - t_win_all_ns: shortest pulse width that ALWAYS triggers across all 8 phases
"""
import concurrent.futures
import json
import os
import subprocess

OUT_DIR = "sim/journal/results"
os.makedirs(OUT_DIR, exist_ok=True)

CORNERS = [
    ("TT", "tt",  27, 1.80),
    ("FF", "ff", -40, 1.98),
    ("SS", "ss",  85, 1.62),
]

T_VCO = 2.5  # ns (400 MHz)
N_PHASES = 8
PHASES_NS = [round(i * T_VCO / N_PHASES, 4) for i in range(N_PHASES)]
WIDTHS_NS = [round(6.0 + 0.25 * k, 2) for k in range(29)]  # 6.00 .. 13.00 ns
SPACING_NS = 25.0  # exactly 10 * T_VCO!

def run_one(args):
    cname, lib, temp, vdd, ph_idx, phi_ns = args
    vth = vdd * 0.5
    # Build single-line PWL for Vup containing all 29 pulses spaced by 25.0 ns
    pwl_pts = ["0 0"]
    meas_lines = []
    echo_vars = []
    for k, pw in enumerate(WIDTHS_NS):
        t0 = 20.0 + phi_ns + k * SPACING_NS
        t1 = t0 + 0.06
        t2 = t0 + pw
        t3 = t2 + 0.06
        pwl_pts.append(f"{t0:.4f}n 0 {t1:.4f}n {vdd} {t2:.4f}n {vdd} {t3:.4f}n 0")
        t_m0 = t0 - 1.0
        t_m1 = t0 + 18.0
        meas_lines.append(f"  meas tran vq{k} min v(xld.xw3/qb) from={t_m0:.3f}n to={t_m1:.3f}n")
        echo_vars.append(f"$&vq{k}")

    t_end = 20.0 + phi_ns + len(WIDTHS_NS) * SPACING_NS + 10.0
    pwl_str = " ".join(pwl_pts)
    meas_str = "\n".join(meas_lines)
    # Chunk echo lines to avoid long-line ngspice limits
    echo_lines = []
    for i in range(0, len(echo_vars), 8):
        chunk = " ".join(echo_vars[i:i+8])
        echo_lines.append(f'  echo "ROW {i} {chunk}"')
    echo_str = "\n".join(echo_lines)

    sp = f"""
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" {lib}
.include "sim/journal/rc_pex/lock_det_vco_rc.spice"
.temp {temp}
.options reltol=3e-3 vntol=2e-5 abstol=1e-11
Vdd vdd 0 DC {vdd}
Vss vss 0 DC 0
Vref ref 0 DC 0
Vclk clk 0 PULSE(0 {vdd} 0.3n 60p 60p 1.19n 2.5n)
Vrst rst 0 PWL(0 0 8n 0 8.2n {vdd})
Vgauto gauto 0 DC {vdd}
Vup up 0 PWL({pwl_str})
Vdn dn 0 DC 0
Xld up dn clk ref rst gauto gh ghb lkd vdd vss lock_det_vco
.control
  set num_threads=1
  tran 80p {t_end:.1f}n uic
{meas_str}
{echo_str}
  quit
.endc
.end
"""
    sp_path = f"/tmp/ldph_{cname}_{ph_idx}.spice"
    with open(sp_path, "w") as f:
        f.write(sp)
    r = subprocess.run(["ngspice", "-b", sp_path], capture_output=True, text=True)
    os.remove(sp_path)
    if r.returncode != 0:
        raise RuntimeError(f"ngspice failed {cname} ph={ph_idx}: {r.stderr}")

    mins = [None] * len(WIDTHS_NS)
    for line in r.stdout.splitlines():
        if line.startswith("ROW "):
            parts = line.split()
            start_idx = int(parts[1])
            for j, val in enumerate(parts[2:]):
                mins[start_idx + j] = float(val)

    triggered = [m is not None and m < vth for m in mins]
    first_trig = next((WIDTHS_NS[k] for k, tr in enumerate(triggered) if tr), None)
    return cname, ph_idx, phi_ns, first_trig, {str(WIDTHS_NS[k]): triggered[k] for k in range(len(WIDTHS_NS))}

if __name__ == "__main__":
    tasks = []
    for cname, lib, temp, vdd in CORNERS:
        for ph_idx, phi_ns in enumerate(PHASES_NS):
            tasks.append((cname, lib, temp, vdd, ph_idx, phi_ns))

    print(f"Running {len(tasks)} phase-sweep simulations (3 corners x {N_PHASES} phases x {len(WIDTHS_NS)} widths)...", flush=True)
    raw = {c[0]: {} for c in CORNERS}
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as ex:
        for cname, ph_idx, phi_ns, first_trig, trig_map in ex.map(run_one, tasks):
            raw[cname][ph_idx] = {
                "phi_ns": phi_ns,
                "t_win_min_ns": first_trig,
                "triggered_by_width": trig_map,
            }

    summary = {}
    for cname, _, _, _ in CORNERS:
        per_phase_min = [raw[cname][i]["t_win_min_ns"] for i in range(N_PHASES)]
        # Shortest width that EVER triggers (at >=1 phase)
        t_any = next((w for w in WIDTHS_NS if any(raw[cname][i]["triggered_by_width"][str(w)] for i in range(N_PHASES))), None)
        # Shortest width that ALWAYS triggers (across all 8 phases)
        t_all = next((w for w in WIDTHS_NS if all(raw[cname][i]["triggered_by_width"][str(w)] for i in range(N_PHASES))), None)
        summary[cname] = {
            "t_win_ever_ns": t_any,
            "t_win_always_ns": t_all,
            "per_phase_min_ns": per_phase_min,
            "phases_ns": PHASES_NS,
            "margin_above_6p25ns_ever_ns": round(t_any - 6.25, 2) if t_any is not None else None,
            "details": [raw[cname][i] for i in range(N_PHASES)],
        }
        print(f"  {cname}: ever_triggers >= {t_any} ns (margin vs 6.25 ns: +{t_any-6.25:.2f} ns) | always_triggers >= {t_all} ns | per-phase: {per_phase_min}")

    out_path = f"{OUT_DIR}/lock_det_phase_sweep_rc.json"
    with open(out_path, "w") as f:
        json.dump(summary, f, indent=2)
    print(f"\nSaved {out_path}")
