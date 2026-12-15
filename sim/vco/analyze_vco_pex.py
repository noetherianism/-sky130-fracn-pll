#!/usr/bin/env python3
"""
Compare Pre-Layout TT vs Post-Layout PEX (TT, SS 85C 1.62V, FF -40C 1.98V)
for the 4-stage differential ring VCO (vco_diff4, Magic full C + coupling extraction).
Generates docs/vco/03_vco_pre_vs_post_pex.svg.
"""

from __future__ import annotations

import csv
import os
import sys

sys.path.insert(0, os.path.abspath("model"))
from svg_plot import Panel, save_svg


def load_csv(path: str) -> list[dict[str, float]]:
    rows: list[dict[str, float]] = []
    with open(path, encoding="utf-8") as fh:
        for r in csv.DictReader(fh):
            rows.append({k: float(v) for k, v in r.items()})
    return rows


def interp_at_freq(rows: list[dict[str, float]], f_target: float) -> dict[str, float]:
    for i in range(len(rows) - 1):
        f0, f1 = rows[i]["freq_mhz"], rows[i + 1]["freq_mhz"]
        if (f0 <= f_target <= f1) or (f1 <= f_target <= f0):
            frac = (f_target - f0) / (f1 - f0)
            out = {}
            for k in rows[i]:
                out[k] = rows[i][k] + frac * (rows[i + 1][k] - rows[i][k])
            out["kvco"] = (f1 - f0) / (rows[i + 1]["vctrl"] - rows[i]["vctrl"])
            return out
    return {"vctrl": float("nan"), "kvco": float("nan"), "pwr_mw": float("nan"),
            "vsw_mv": float("nan"), "iq_deg": float("nan"), "duty_pct": float("nan")}


def compute_kvco(rows: list[dict[str, float]]) -> list[float]:
    vc = [r["vctrl"] for r in rows]
    fr = [r["freq_mhz"] for r in rows]
    kv = []
    for i in range(len(vc)):
        if i == 0:
            kv.append((fr[1] - fr[0]) / (vc[1] - vc[0]))
        elif i == len(vc) - 1:
            kv.append((fr[-1] - fr[-2]) / (vc[-1] - vc[-2]))
        else:
            kv.append((fr[i + 1] - fr[i - 1]) / (vc[i + 1] - vc[i - 1]))
    return kv


def main() -> None:
    res_dir = "sim/vco/results"
    out_dir = "docs/vco"
    os.makedirs(out_dir, exist_ok=True)

    pre_tt = load_csv(os.path.join(res_dir, "vco_pre_tt.csv"))
    pex_tt = load_csv(os.path.join(res_dir, "vco_pex_tt.csv"))
    pex_ss = load_csv(os.path.join(res_dir, "vco_pex_ss.csv"))
    pex_ff = load_csv(os.path.join(res_dir, "vco_pex_ff.csv"))

    print("=== VCO Pre-Layout vs Post-Layout PEX PVT Signoff ===")
    for label, rows in [
        ("Pre-Layout TT (27C, 1.80V)", pre_tt),
        ("Post-PEX   TT (27C, 1.80V)", pex_tt),
        ("Post-PEX   SS (85C, 1.62V)", pex_ss),
        ("Post-PEX   FF (-40C,1.98V)", pex_ff),
    ]:
        at400 = interp_at_freq(rows, 400.0)
        fmin = min(r["freq_mhz"] for r in rows)
        fmax = max(r["freq_mhz"] for r in rows)
        print(
            f"{label:28s}: Range={fmin:5.1f}..{fmax:5.1f} MHz | "
            f"@400MHz: Vctrl={at400['vctrl']:.3f}V, Kvco={at400['kvco']:5.1f} MHz/V, "
            f"P={at400['pwr_mw']:.2f} mW, I/Q={at400['iq_deg']:.1f} deg, Duty={at400['duty_pct']:.1f}%"
        )

    df_tt = [100.0 * (p["freq_mhz"] - r["freq_mhz"]) / r["freq_mhz"] for r, p in zip(pre_tt, pex_tt)]
    print(f"\nTT Parasitic Freq Shift (Post-PEX vs Pre-Layout): avg={sum(df_tt)/len(df_tt):+.2f}%, @0.9V={df_tt[6]:+.2f}%")

    vc = [r["vctrl"] for r in pre_tt]

    # Panel 1: Tuning Curves (Post-Layout PEX TT/SS/FF vs Pre-Layout TT)
    p1 = Panel(
        "Tuning Curve: Post-Layout PEX (TT / SS / FF) vs Pre-Layout TT",
        "Control Voltage Vctrl [V]",
        "Frequency [MHz]",
        ylim=(200, 1450),
    )
    p1.hline(400.0, "#64748b", "Target = 400 MHz")
    p1.plot(vc, [r["freq_mhz"] for r in pre_tt], label="TT Pre-Layout (No Metal C)", color="#94a3b8", width=1.8, dash="6,4")
    p1.plot(vc, [r["freq_mhz"] for r in pex_tt], label="TT (27C, 1.80V) Post-PEX", color="#2563eb", width=2.5)
    p1.plot(vc, [r["freq_mhz"] for r in pex_ss], label="SS (85C, 1.62V) Post-PEX", color="#dc2626", width=2.5)
    p1.plot(vc, [r["freq_mhz"] for r in pex_ff], label="FF (-40C, 1.98V) Post-PEX", color="#16a34a", width=2.5)

    # Panel 2: Local Kvco vs Vctrl (Post-Layout PEX PVT)
    p2 = Panel(
        "Post-Layout PEX VCO Gain Kvco = dF/dVctrl (TT / SS / FF)",
        "Control Voltage Vctrl [V]",
        "Kvco [MHz/V]",
        ylim=(0, 700),
    )
    p2.plot(vc, compute_kvco(pex_tt), label="TT Post-PEX", color="#2563eb", width=2.4)
    p2.plot(vc, compute_kvco(pex_ss), label="SS Post-PEX", color="#dc2626", width=2.4)
    p2.plot(vc, compute_kvco(pex_ff), label="FF Post-PEX", color="#16a34a", width=2.4)

    # Panel 3: Power Consumption vs Vctrl (Post-Layout PEX PVT)
    p3 = Panel(
        "Post-Layout PEX VCO Core Power Consumption (TT / SS / FF)",
        "Control Voltage Vctrl [V]",
        "Power [mW]",
        ylim=(0.5, 2.8),
    )
    p3.hline(2.5, "#dc2626", "Full PLL Core Budget = 2.5 mW")
    p3.plot(vc, [r["pwr_mw"] for r in pex_tt], label="TT Post-PEX", color="#2563eb", width=2.4)
    p3.plot(vc, [r["pwr_mw"] for r in pex_ss], label="SS Post-PEX", color="#dc2626", width=2.4)
    p3.plot(vc, [r["pwr_mw"] for r in pex_ff], label="FF Post-PEX", color="#16a34a", width=2.4)

    out_path = os.path.join(out_dir, "03_vco_pre_vs_post_pex.svg")
    save_svg(
        out_path,
        [p1, p2, p3],
        panel_height=275,
        title="Sky130 4-Stage Differential Ring VCO (vco_diff4) — Post-Layout PEX PVT Signoff",
    )
    print(f"\nSaved plot: {out_path}")


if __name__ == "__main__":
    main()
