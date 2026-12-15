#!/usr/bin/env python3
"""Analyze and plot Sky130 20 uA Charge Pump DC matching (PVT) & PFD+CP transient."""

from __future__ import annotations

import os
import sys

sys.path.insert(0, os.path.abspath("model"))
from svg_plot import Panel, save_svg


def read_cols(path: str, ncols: int) -> list[list[float]]:
    rows = []
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            parts = line.strip().split()
            if len(parts) >= ncols:
                try:
                    rows.append([float(x) for x in parts[:ncols]])
                except ValueError:
                    pass
    return rows


def main() -> None:
    out_dir = "docs/cp"
    os.makedirs(out_dir, exist_ok=True)

    corners = [
        ("tt_27c", "TT (27°C, 1.8V)", "#2563eb", ""),
        ("ss_85c", "SS (85°C, 1.62V)", "#dc2626", "6,4"),
        ("ff_m40c", "FF (-40°C, 1.98V)", "#16a34a", "6,4"),
    ]

    p_i = Panel("Charge Pump Current I_UP & I_DN vs Vctrl Across PVT", "Vctrl [V]", "Current [uA]", ylim=(10, 26))
    p_m = Panel("UP/DN Current Mismatch vs Vctrl (Spec < ±5% in [0.4V, 1.4V])", "Vctrl [V]", "Mismatch [%]", ylim=(-10, 10))
    p_e = Panel("Unity-Gain Buffer Tracking Error (V_dum - Vctrl)", "Vctrl [V]", "Error [mV]", ylim=(-50, 50))

    p_m.hline(5.0, "#f59e0b", "+5% Spec")
    p_m.hline(-5.0, "#f59e0b", "-5% Spec")
    p_m.vline(0.4, "#94a3b8", "0.4V")
    p_m.vline(1.4, "#94a3b8", "1.4V")
    p_e.hline(0.0, "#64748b", "0 mV")

    print("=" * 78)
    print("SKY130 20 uA CHARGE PUMP — DC MATCHING & BUFFER SUMMARY")
    print("=" * 78)
    for key, label, col, dash in corners:
        path = f"sim/cp/results/cp_dc_{key}.txt"
        if not os.path.exists(path):
            continue
        rows = read_cols(path, 7)
        vc = [r[0] for r in rows]
        iu = [r[1] for r in rows]
        idn = [r[2] for r in rows]
        mm = [r[3] for r in rows]
        err = [r[5] for r in rows]
        pwr = [r[6] for r in rows]

        p_i.plot(vc, iu, label=f"{label} I_UP", color=col, width=2.1, dash=dash)
        p_i.plot(vc, idn, label=f"{label} I_DN", color=col, width=1.4, dash="2,3")
        p_m.plot(vc, mm, label=label, color=col, width=2.2, dash=dash)
        p_e.plot(vc, err, label=label, color=col, width=2.0, dash=dash)

        # Stats in [0.40, 1.40] (capped at VDD-0.25 for SS 1.62V -> 1.35V)
        hi_lim = 1.35 if key == "ss_85c" else 1.40
        in_rng = [(v, u, d, m, e, p) for v, u, d, m, e, p in zip(vc, iu, idn, mm, err, pwr) if 0.40 <= v <= hi_lim]
        max_mm = max(abs(x[3]) for x in in_rng)
        in_buf = [abs(x[4]) for x in in_rng if x[0] >= 0.65]
        max_buf = max(in_buf) if in_buf else float("nan")
        mid = min(in_rng, key=lambda x: abs(x[0] - 0.95))
        print(
            f"  {label:18s}: @0.95V Iup={mid[1]:.2f}uA, Idn={mid[2]:.2f}uA ({mid[3]:+.2f}%) | "
            f"Max|MM| [0.4..{hi_lim:.2f}V]={max_mm:.2f}% | Max|Vdum-Vc| [>=0.65V]={max_buf:.2f}mV | Pwr={mid[5]:.1f}uW"
        )
    print("=" * 78)

    save_svg(
        os.path.join(out_dir, "01_cp_dc_matching_pvt.svg"),
        [p_i, p_m, p_e],
        panel_height=265,
        title="Sky130 20 uA Current-Steering Charge Pump — DC Matching & Buffer Tracking",
    )

    # 2. PFD + CP + LPF Transient waveforms
    z_path = "sim/cp/results/pfd_cp_zero.txt"
    l_path = "sim/cp/results/pfd_cp_lead.txt"
    if os.path.exists(z_path) and os.path.exists(l_path):
        wz = [r for r in read_cols(z_path, 6) if 50e-9 <= r[0] <= 105e-9]
        wl = [r for r in read_cols(l_path, 6) if 50e-9 <= r[0] <= 105e-9]

        tz = [r[0] * 1e9 for r in wz]
        p_z1 = Panel("Zero-Phase-Error (Δt = 0): Instantaneous CP Output Current I_cp(t)", "Time [ns]", "I_cp [uA]")
        p_z1.plot(tz, [r[3] * 1e6 for r in wz], label="I_cp(t) into LPF", color="#2563eb", width=2.0)
        p_z1.hline(0.0, "#64748b", "0 uA")

        p_z2 = Panel("Zero-Phase-Error (Δt = 0): LPF Vctrl(t) Ripple & Buffer V_dum(t)", "Time [ns]", "Voltage [mV]")
        p_z2.plot(tz, [r[4] * 1e3 for r in wz], label="Vctrl [mV]", color="#0f766e", width=2.2)
        p_z2.plot(tz, [r[5] * 1e3 for r in wz], label="V_dum [mV] (buffer)", color="#d97706", width=1.6, dash="5,4")

        tl = [r[0] * 1e9 for r in wl]
        p_l = Panel("REF Leads FB (+2 ns): CP Current Pulses & Vctrl Step-Up on LPF", "Time [ns]", "Vctrl [mV]")
        p_l.plot(tl, [r[4] * 1e3 for r in wl], label="Vctrl [mV] (pumping UP)", color="#dc2626", width=2.2)

        save_svg(
            os.path.join(out_dir, "02_pfd_cp_lpf_transient.svg"),
            [p_z1, p_z2, p_l],
            panel_height=260,
            title="Sky130 PFD + 20 uA Charge Pump + Passive LPF — Dynamic Switching Verification",
        )
        print("Saved docs/cp/01_cp_dc_matching_pvt.svg and 02_pfd_cp_lpf_transient.svg")


if __name__ == "__main__":
    main()
