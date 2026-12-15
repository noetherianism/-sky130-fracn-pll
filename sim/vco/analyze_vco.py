#!/usr/bin/env python3
"""
Parse ngspice VCO tuning sweep & PVT corner results and generate SVG plots.
Also auto-runs model/pll_model.py to re-tune the loop filter using measured Kvco.
"""

from __future__ import annotations

import csv
import math
import os
import re
import sys

sys.path.insert(0, os.path.abspath("model"))
from svg_plot import Panel, save_svg


def parse_sweep_csv(path: str) -> list[dict[str, float]]:
    rows: list[dict[str, float]] = []
    with open(path, encoding="utf-8") as fh:
        reader = csv.DictReader(fh)
        for r in reader:
            rows.append({k: float(v) for k, v in r.items()})
    return rows


def compute_kvco(vctrls: list[float], freqs_mhz: list[float]) -> list[float]:
    """Central-difference derivative dF/dVctrl [MHz/V]."""
    n = len(vctrls)
    kv = []
    for i in range(n):
        if i == 0:
            kv.append((freqs_mhz[1] - freqs_mhz[0]) / (vctrls[1] - vctrls[0]))
        elif i == n - 1:
            kv.append((freqs_mhz[-1] - freqs_mhz[-2]) / (vctrls[-1] - vctrls[-2]))
        else:
            kv.append((freqs_mhz[i + 1] - freqs_mhz[i - 1]) / (vctrls[i + 1] - vctrls[i - 1]))
    return kv


def interpolate_at_freq(vctrls: list[float], freqs_mhz: list[float], target_mhz: float) -> tuple[float, float]:
    """Return (Vctrl_at_target, local_Kvco_MHz_V) via linear interpolation."""
    for i in range(len(freqs_mhz) - 1):
        f0, f1 = freqs_mhz[i], freqs_mhz[i + 1]
        if (f0 <= target_mhz <= f1) or (f1 <= target_mhz <= f0):
            frac = (target_mhz - f0) / (f1 - f0)
            vc = vctrls[i] + frac * (vctrls[i + 1] - vctrls[i])
            kv = (f1 - f0) / (vctrls[i + 1] - vctrls[i])
            return vc, kv
    return float("nan"), float("nan")


def generate_vco_plots(data_dir: str, out_dir: str) -> None:
    os.makedirs(out_dir, exist_ok=True)
    corners = [
        ("tt_27c", "TT (27°C, 1.8V)", "#2563eb", ""),
        ("ss_85c", "SS (85°C, 1.62V)", "#dc2626", "6,4"),
        ("ff_m40c", "FF (-40°C, 1.98V)", "#16a34a", "6,4"),
    ]

    p_f = Panel("4-Stage Differential Ring VCO: Tuning Curve Fout(Vctrl)", "Control Voltage Vctrl [V]", "Frequency [MHz]")
    p_kv = Panel("VCO Gain Kvco = dFout / dVctrl", "Control Voltage Vctrl [V]", "Kvco [MHz/V]", ylim=(0, 650))
    p_pwr = Panel("VCO + Replica Bias + D2S Total Power vs Vctrl", "Control Voltage Vctrl [V]", "Power [mW]", ylim=(0, 3.0))

    p_f.hline(400.0, "#64748b", "Target = 400 MHz")
    p_kv.hline(300.0, "#64748b", "Nominal Spec = 300 MHz/V")
    p_pwr.hline(2.5, "#dc2626", "Full PLL Core Budget = 2.5 mW")

    print("=" * 78)
    print("SKY130 4-STAGE DIFFERENTIAL RING VCO — PVT CHARACTERIZATION SUMMARY")
    print("=" * 78)
    for key, label, col, dash in corners:
        csv_path = os.path.join(data_dir, f"vco_sweep_{key}.csv")
        if not os.path.exists(csv_path):
            continue
        rows = parse_sweep_csv(csv_path)
        rows = [r for r in rows if math.isfinite(r["freq_mhz"]) and r["freq_mhz"] > 10.0]
        vc = [r["vctrl"] for r in rows]
        fm = [r["freq_mhz"] for r in rows]
        pw = [r["pwr_mw"] for r in rows]
        kv = compute_kvco(vc, fm)

        p_f.plot(vc, fm, label=label, color=col, width=2.2, dash=dash)
        p_kv.plot(vc, kv, label=label, color=col, width=2.0, dash=dash)
        p_pwr.plot(vc, pw, label=label, color=col, width=2.0, dash=dash)

        vc400, kv400 = interpolate_at_freq(vc, fm, 400.0)
        # Interpolate power at 400 MHz
        pw400 = float("nan")
        vsw400 = float("nan")
        iq400 = float("nan")
        for i in range(len(fm) - 1):
            if fm[i] <= 400.0 <= fm[i + 1]:
                frac = (400.0 - fm[i]) / (fm[i + 1] - fm[i])
                pw400 = pw[i] + frac * (pw[i + 1] - pw[i])
                vsw400 = rows[i]["vsw_mv"] + frac * (rows[i + 1]["vsw_mv"] - rows[i]["vsw_mv"])
                iq400 = rows[i]["iq_deg"] + frac * (rows[i + 1]["iq_deg"] - rows[i]["iq_deg"])
                break
        print(
            f"  {label:20s}: Range = {min(fm):5.1f} - {max(fm):5.1f} MHz | "
            f"@400MHz: Vctrl = {vc400:.3f} V, Kvco = {kv400:5.1f} MHz/V, "
            f"Pwr = {pw400:.2f} mW, Swing = {vsw400:.0f} mV, I/Q = {iq400:.1f} deg"
        )
    print("=" * 78)

    save_svg(
        os.path.join(out_dir, "01_vco_tuning_pvt.svg"),
        [p_f, p_kv, p_pwr],
        panel_height=270,
        title="Sky130 4-Stage Differential Ring VCO — Tuning, Kvco & Power Across PVT",
    )

    # Also plot I/Q quadrature + clk_out waveform if exported
    wf_path = os.path.join(data_dir, "vco_wave_tt.txt")
    if os.path.exists(wf_path):
        ts, clk, ip, inn, qp, qn = [], [], [], [], [], []
        with open(wf_path, encoding="utf-8") as fh:
            for line in fh:
                parts = line.strip().split()
                if len(parts) >= 6:
                    try:
                        t_val = float(parts[0])
                        ts.append(t_val * 1e9)
                        clk.append(float(parts[1]))
                        ip.append(float(parts[2]))
                        inn.append(float(parts[3]))
                        qp.append(float(parts[4]))
                        qn.append(float(parts[5]))
                    except ValueError:
                        pass
        if ts:
            t0 = ts[0]
            ts_rel = [t - t0 for t in ts]
            p_iq = Panel("Quadrature Differential Outputs (I+ - I- and Q+ - Q-) @ 400 MHz", "Time [ns]", "Vdiff [V]")
            p_iq.plot(ts_rel, [a - b for a, b in zip(ip, inn)], label="V(I+) - V(I-)", color="#2563eb", width=2.2)
            p_iq.plot(ts_rel, [a - b for a, b in zip(qp, qn)], label="V(Q+) - V(Q-)", color="#dc2626", width=2.2)
            p_iq.hline(0.0, "#64748b", "0 V")

            p_clk = Panel("Rail-to-Rail D2S Output Clock (clk_out) & Single-Ended Swing (I+)", "Time [ns]", "Voltage [V]", ylim=(-0.1, 1.95))
            p_clk.plot(ts_rel, clk, label="clk_out (D2S + Buffer)", color="#0f766e", width=2.2)
            p_clk.plot(ts_rel, ip, label="V(I+) single-ended", color="#d97706", width=1.8, dash="5,4")

            save_svg(
                os.path.join(out_dir, "02_vco_waveforms_tt.svg"),
                [p_iq, p_clk],
                panel_height=280,
                title="Sky130 4-Stage Differential Ring VCO — Steady-State Quadrature & Clock Waveforms",
            )


if __name__ == "__main__":
    generate_vco_plots("sim/vco/results", "docs/vco")
