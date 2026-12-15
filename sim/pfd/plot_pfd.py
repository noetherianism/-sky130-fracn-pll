#!/usr/bin/env python3
"""Analyze and plot Sky130 Tri-State PFD phase transfer (dead-zone test) & waveforms."""

from __future__ import annotations

import csv
import os
import sys

sys.path.insert(0, os.path.abspath("model"))
from svg_plot import Panel, save_svg


def read_wave(path: str) -> list[list[float]]:
    rows = []
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            parts = line.strip().split()
            if len(parts) >= 7:
                try:
                    rows.append([float(x) for x in parts[:7]])
                except ValueError:
                    pass
    return rows


def main() -> None:
    out_dir = "docs/pfd"
    os.makedirs(out_dir, exist_ok=True)

    # 1. Transfer characteristic & dead-zone zoom
    dts, diffs, pw_up, pw_dn = [], [], [], []
    with open("sim/pfd/results/pfd_transfer_tt.csv", encoding="utf-8") as fh:
        for r in csv.DictReader(fh):
            dts.append(float(r["dt_ns"]))
            diffs.append(float(r["avg_diff_norm"]))
            pw_up.append(float(r["pw_up_ps"]))
            pw_dn.append(float(r["pw_dn_ps"]))

    # Ideal transfer: avg_diff_norm = dt / T_ref = dt_ns / 40.0
    ideal = [dt / 40.0 for dt in dts]
    net_pw_ps = [u - d for u, d in zip(pw_up, pw_dn)]

    p_full = Panel(
        "Tri-State PFD Phase Transfer Characteristic (Δt = -5 ns to +5 ns)",
        "Phase Error Δt = t_fb - t_ref [ns]",
        "Normalized Avg Output (UP - DN) / VDD",
    )
    p_full.plot(dts, ideal, label="Ideal Linear (Δt / Tref)", color="#94a3b8", width=1.8, dash="5,4")
    p_full.plot(dts, diffs, label="Sky130 PFD (ngspice TT)", color="#2563eb", width=2.4)
    p_full.hline(0.0, "#64748b", "")
    p_full.vline(0.0, "#64748b", "")

    # Zoomed dead-zone region: -200 ps to +200 ps
    z_dt = [dt * 1e3 for dt in dts if abs(dt) <= 0.21]
    z_net = [npw for dt, npw in zip(dts, net_pw_ps) if abs(dt) <= 0.21]
    z_up = [u for dt, u in zip(dts, pw_up) if abs(dt) <= 0.21]
    z_dn = [d for dt, d in zip(dts, pw_dn) if abs(dt) <= 0.21]

    p_dz = Panel(
        "Dead-Zone Zoom Around Δt = 0 (±200 ps): Net Effective Pulse Width",
        "Phase Error Δt [ps]",
        "Effective Pulse Width [ps]",
    )
    p_dz.plot(z_dt, z_dt, label="Ideal (PW_net = Δt)", color="#94a3b8", width=1.8, dash="5,4")
    p_dz.plot(z_dt, z_net, label="Net (PW_up - PW_dn)", color="#dc2626", width=2.4)
    p_dz.plot(z_dt, z_up, label="PW_up (min reset pulse)", color="#2563eb", width=1.6, dash="4,3")
    p_dz.plot(z_dt, z_dn, label="PW_dn (min reset pulse)", color="#16a34a", width=1.6, dash="4,3")
    p_dz.hline(0.0, "#64748b", "")
    p_dz.vline(0.0, "#64748b", "")

    # Print dead-zone table
    print("=" * 68)
    print("PFD DEAD-ZONE LINEARITY CHECK (TT, 27C, 1.8V, Tref=40ns)")
    print("=" * 68)
    print(f"{'dt [ps]':>10s} | {'PW_up [ps]':>10s} | {'PW_dn [ps]':>10s} | {'Net [ps]':>10s} | {'Error [ps]':>10s}")
    print("-" * 68)
    for dt, u, d, n in zip(z_dt, z_up, z_dn, z_net):
        print(f"{dt:10.1f} | {u:10.2f} | {d:10.2f} | {n:10.2f} | {n - dt:+10.2f}")
    print("=" * 68)

    save_svg(
        os.path.join(out_dir, "01_pfd_transfer_deadzone.svg"),
        [p_full, p_dz],
        panel_height=310,
        title="Sky130 Tri-State PFD — Phase Transfer & Dead-Zone Verification",
    )

    # 2. Waveforms: Lead (+2 ns) & Zero-error Reset Pulse Zoom
    w_lead = read_wave("sim/pfd/results/pfd_wave_lead.txt")
    w_zero = read_wave("sim/pfd/results/pfd_wave_zero.txt")

    p_w1 = Panel(
        "PFD Response When REF Leads FB by +2.0 ns (Stacked Logic)",
        "Time [ns]",
        "Stacked Voltage [V]",
        ylim=(-0.4, 9.8),
    )
    t1 = [r[0] * 1e9 for r in w_lead]
    p_w1.plot(t1, [r[1] + 7.2 for r in w_lead], label="REF (25 MHz)", color="#64748b", width=1.8)
    p_w1.plot(t1, [r[2] + 4.8 for r in w_lead], label="FB (delayed +2 ns)", color="#7c3aed", width=1.8)
    p_w1.plot(t1, [r[3] + 2.4 for r in w_lead], label="UP (~2.25 ns pulse)", color="#2563eb", width=2.0)
    p_w1.plot(t1, [r[5] + 0.0 for r in w_lead], label="DN (reset pulse only)", color="#dc2626", width=2.0)

    p_w0 = Panel(
        "Zero-Phase-Error Reset Pulse & Skew-Matched Complementary Outputs (Δt = 0)",
        "Time [ns]",
        "Voltage [V]",
        ylim=(-0.15, 1.95),
    )
    t0 = [r[0] * 1e9 for r in w_zero]
    p_w0.plot(t0, [r[1] for r in w_zero], label="REF & FB edge", color="#64748b", width=1.6, dash="5,4")
    p_w0.plot(t0, [r[3] for r in w_zero], label="UP", color="#2563eb", width=2.2)
    p_w0.plot(t0, [r[4] for r in w_zero], label="UPB (skew-matched)", color="#0284c7", width=1.8, dash="6,3")
    p_w0.plot(t0, [r[5] for r in w_zero], label="DN", color="#dc2626", width=1.8, dash="3,3")

    save_svg(
        os.path.join(out_dir, "02_pfd_waveforms_tt.svg"),
        [p_w1, p_w0],
        panel_height=310,
        title="Sky130 Tri-State PFD — Pulse Timing & Complementary Skew Verification",
    )
    print("Saved docs/pfd/01_pfd_transfer_deadzone.svg and 02_pfd_waveforms_tt.svg")


if __name__ == "__main__":
    main()
