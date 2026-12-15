"""Minimal zero-dependency SVG chart generator for PLL analysis plots."""

from __future__ import annotations

import math
from typing import Sequence


def _esc(text: str) -> str:
    return (
        text.replace("&", "&amp;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
        .replace('"', "&quot;")
    )


def _nice_ticks(vmin: float, vmax: float, count: int = 6) -> list[float]:
    if vmax <= vmin:
        return [vmin]
    span = vmax - vmin
    raw_step = span / max(count - 1, 1)
    mag = 10 ** math.floor(math.log10(raw_step))
    norm = raw_step / mag
    if norm <= 1.0:
        step = 1.0 * mag
    elif norm <= 2.0:
        step = 2.0 * mag
    elif norm <= 2.5:
        step = 2.5 * mag
    elif norm <= 5.0:
        step = 5.0 * mag
    else:
        step = 10.0 * mag
    start = math.ceil(vmin / step - 1e-9) * step
    ticks: list[float] = []
    val = start
    while val <= vmax + 1e-9 * step:
        ticks.append(round(val, 10))
        val += step
    return ticks


def _log_ticks(vmin: float, vmax: float) -> list[float]:
    p_min = math.floor(math.log10(vmin))
    p_max = math.ceil(math.log10(vmax))
    return [10.0 ** p for p in range(p_min, p_max + 1) if vmin * 0.999 <= 10.0 ** p <= vmax * 1.001]


def _fmt_eng(val: float, log: bool = False) -> str:
    if log and val > 0:
        exp = round(math.log10(val))
        if abs(val - 10.0 ** exp) / val < 1e-6:
            if exp == 0:
                return "1"
            if exp == 3:
                return "1k"
            if exp == 6:
                return "1M"
            if exp == 9:
                return "1G"
            return f"1e{exp}"
    if abs(val) < 1e-12:
        return "0"
    if abs(val) >= 1000 or abs(val) < 0.01:
        return f"{val:.2g}"
    if abs(val - round(val)) < 1e-6:
        return f"{int(round(val))}"
    return f"{val:.3g}"


class Panel:
    """Single 2D axes panel rendered inside an SVG canvas."""

    def __init__(
        self,
        title: str,
        xlabel: str,
        ylabel: str,
        xlog: bool = False,
        ylim: tuple[float, float] | None = None,
        xlim: tuple[float, float] | None = None,
    ) -> None:
        self.title = title
        self.xlabel = xlabel
        self.ylabel = ylabel
        self.xlog = xlog
        self.ylim = ylim
        self.xlim = xlim
        self.series: list[dict] = []
        self.hlines: list[tuple[float, str, str]] = []
        self.vlines: list[tuple[float, str, str]] = []
        self.annotations: list[str] = []

    def plot(
        self,
        x: Sequence[float],
        y: Sequence[float],
        label: str = "",
        color: str = "#1f77b4",
        width: float = 2.0,
        dash: str = "",
    ) -> None:
        self.series.append(
            {
                "x": list(x),
                "y": list(y),
                "label": label,
                "color": color,
                "width": width,
                "dash": dash,
            }
        )

    def hline(self, y: float, color: str = "#888", label: str = "") -> None:
        self.hlines.append((y, color, label))

    def vline(self, x: float, color: str = "#888", label: str = "") -> None:
        self.vlines.append((x, color, label))

    def annotate(self, text: str) -> None:
        self.annotations.append(text)

    def render(self, x0: float, y0: float, w: float, h: float, clip_id: str) -> str:
        ml, mr, mt, mb = 88, 24, 42, 58
        px, py = x0 + ml, y0 + mt
        pw, ph = w - ml - mr, h - mt - mb

        all_x = [v for s in self.series for v in s["x"] if math.isfinite(v) and (not self.xlog or v > 0)]
        all_y = [v for s in self.series for v in s["y"] if math.isfinite(v)]
        if not all_x or not all_y:
            return ""

        xmin, xmax = self.xlim if self.xlim else (min(all_x), max(all_x))
        ymin, ymax = self.ylim if self.ylim else (min(all_y), max(all_y))
        if ymin == ymax:
            ymin -= 1.0
            ymax += 1.0
        elif self.ylim is None:
            pad = 0.08 * (ymax - ymin)
            ymin -= pad
            ymax += pad

        def sx(val: float) -> float:
            if self.xlog:
                lo, hi = math.log10(xmin), math.log10(xmax)
                return px + (math.log10(max(val, 1e-30)) - lo) / (hi - lo) * pw
            return px + (val - xmin) / (xmax - xmin) * pw

        def sy(val: float) -> float:
            return py + ph - (val - ymin) / (ymax - ymin) * ph

        out: list[str] = []
        out.append(f'<rect x="{px:.1f}" y="{py:.1f}" width="{pw:.1f}" height="{ph:.1f}" fill="#ffffff" stroke="#94a3b8" stroke-width="1.4"/>')
        out.append(f'<defs><clipPath id="{clip_id}"><rect x="{px:.1f}" y="{py:.1f}" width="{pw:.1f}" height="{ph:.1f}"/></clipPath></defs>')

        # Grid & ticks (IEEE high-legibility print typography)
        xticks = _log_ticks(xmin, xmax) if self.xlog else _nice_ticks(xmin, xmax, 6)
        yticks = _nice_ticks(ymin, ymax, 5)

        for xt in xticks:
            xx = sx(xt)
            out.append(f'<line x1="{xx:.1f}" y1="{py:.1f}" x2="{xx:.1f}" y2="{py + ph:.1f}" stroke="#e2e8f0" stroke-width="1.1"/>')
            out.append(f'<text x="{xx:.1f}" y="{py + ph + 21:.1f}" text-anchor="middle" font-size="14.5" fill="#1e293b">{_esc(_fmt_eng(xt, self.xlog))}</text>')

        for yt in yticks:
            yy = sy(yt)
            out.append(f'<line x1="{px:.1f}" y1="{yy:.1f}" x2="{px + pw:.1f}" y2="{yy:.1f}" stroke="#e2e8f0" stroke-width="1.1"/>')
            out.append(f'<text x="{px - 10:.1f}" y="{yy + 5:.1f}" text-anchor="end" font-size="14.5" fill="#1e293b">{_esc(_fmt_eng(yt))}</text>')

        # Compute legend box early so vline labels never collide with legend!
        legend_items = [s for s in self.series if s["label"]]
        leg_x0 = px + pw + 100
        leg_y1 = py
        if legend_items:
            lw = max(len(s["label"]) for s in legend_items) * 7.8 + 44
            lh = len(legend_items) * 20 + 12
            lx = px + pw - lw - 10
            ly = py + 8
            leg_x0 = lx
            leg_y1 = ly + lh

        # Clipped content
        out.append(f'<g clip-path="url(#{clip_id})">')
        for yv, col, lbl in self.hlines:
            yy = sy(yv)
            out.append(f'<line x1="{px:.1f}" y1="{yy:.1f}" x2="{px + pw:.1f}" y2="{yy:.1f}" stroke="{col}" stroke-width="1.5" stroke-dasharray="6,4"/>')
            if lbl:
                out.append(f'<text x="{px + 8:.1f}" y="{yy - 6:.1f}" font-size="13" font-weight="600" fill="{col}">{_esc(lbl)}</text>')

        for vi, (xv, col, lbl) in enumerate(self.vlines):
            if (not self.xlog or xv > 0) and xmin <= xv <= xmax:
                xx = sx(xv)
                out.append(f'<line x1="{xx:.1f}" y1="{py:.1f}" x2="{xx:.1f}" y2="{py + ph:.1f}" stroke="{col}" stroke-width="1.5" stroke-dasharray="6,4"/>')
                if lbl:
                    lbl_w = len(lbl) * 7.8 + 12
                    if xx >= leg_x0 - 8:
                        # Vline passes underneath legend box -> place label cleanly BELOW legend box!
                        vy = leg_y1 + 16 + (vi % 2) * 16
                        anchor = "end" if xx + lbl_w > px + pw - 6 else "start"
                        tx_pos = xx - 6 if anchor == "end" else xx + 6
                        out.append(f'<text x="{tx_pos:.1f}" y="{vy:.1f}" text-anchor="{anchor}" font-size="13" font-weight="600" fill="{col}">{_esc(lbl)}</text>')
                    elif xx + lbl_w > leg_x0 - 6:
                        vy = py + 19 + (vi % 2) * 18
                        out.append(f'<text x="{xx - 6:.1f}" y="{vy:.1f}" text-anchor="end" font-size="13" font-weight="600" fill="{col}">{_esc(lbl)}</text>')
                    else:
                        vy = py + 19 + (vi % 2) * 18
                        out.append(f'<text x="{xx + 6:.1f}" y="{vy:.1f}" font-size="13" font-weight="600" fill="{col}">{_esc(lbl)}</text>')

        for s in self.series:
            pts: list[str] = []
            for xv, yv in zip(s["x"], s["y"]):
                if not (math.isfinite(xv) and math.isfinite(yv)):
                    continue
                if self.xlog and xv <= 0:
                    continue
                xx = sx(xv)
                yy = max(py - 50, min(py + ph + 50, sy(yv)))
                pts.append(f"{xx:.2f},{yy:.2f}")
            if len(pts) >= 2:
                dash_attr = f' stroke-dasharray="{s["dash"]}"' if s["dash"] else ""
                sw = max(2.2, float(s["width"]) * 1.15)
                out.append(
                    f'<polyline fill="none" stroke="{s["color"]}" stroke-width="{sw:.2f}"'
                    f'{dash_attr} points="{" ".join(pts)}"/>'
                )
        out.append("</g>")

        # Legend (top-right, high legibility)
        if legend_items:
            out.append(f'<rect x="{lx:.1f}" y="{ly:.1f}" width="{lw:.1f}" height="{lh:.1f}" rx="4" fill="#ffffff" fill-opacity="0.93" stroke="#94a3b8" stroke-width="1.1"/>')
            for i, s in enumerate(legend_items):
                iy = ly + 19 + i * 20
                dash_attr = f' stroke-dasharray="{s["dash"]}"' if s["dash"] else ""
                sw = max(2.2, float(s["width"]) * 1.15)
                out.append(f'<line x1="{lx + 10:.1f}" y1="{iy - 4:.1f}" x2="{lx + 30:.1f}" y2="{iy - 4:.1f}" stroke="{s["color"]}" stroke-width="{sw:.2f}"{dash_attr}/>')
                out.append(f'<text x="{lx + 36:.1f}" y="{iy:.1f}" font-size="13.5" fill="#0f172a">{_esc(s["label"])}</text>')

        # Annotations box (bottom-left, high legibility)
        if self.annotations:
            aw = max(len(t) for t in self.annotations) * 7.6 + 20
            ah = len(self.annotations) * 19 + 12
            ax = px + 10
            ay = py + ph - ah - 8
            out.append(f'<rect x="{ax:.1f}" y="{ay:.1f}" width="{aw:.1f}" height="{ah:.1f}" rx="4" fill="#f8fafc" fill-opacity="0.94" stroke="#94a3b8" stroke-width="1.1"/>')
            for i, txt in enumerate(self.annotations):
                out.append(f'<text x="{ax + 10:.1f}" y="{ay + 19 + i * 19:.1f}" font-size="13.5" fill="#0f172a">{_esc(txt)}</text>')

        # Titles & Axis labels
        out.append(f'<text x="{px + pw / 2:.1f}" y="{y0 + 27:.1f}" text-anchor="middle" font-size="16.5" font-weight="700" fill="#0f172a">{_esc(self.title)}</text>')
        out.append(f'<text x="{px + pw / 2:.1f}" y="{py + ph + 45:.1f}" text-anchor="middle" font-size="15" font-weight="600" fill="#0f172a">{_esc(self.xlabel)}</text>')
        out.append(
            f'<text x="{x0 + 22:.1f}" y="{py + ph / 2:.1f}" text-anchor="middle" font-size="15" font-weight="600" fill="#0f172a"'
            f' transform="rotate(-90 {x0 + 22:.1f} {py + ph / 2:.1f})">{_esc(self.ylabel)}</text>'
        )
        return "\n".join(out)


def save_svg(path: str, panels: Sequence[Panel], width: int = 920, panel_height: int = 320, title: str = "") -> None:
    top_pad = 42 if title else 10
    total_h = top_pad + len(panels) * panel_height + 10
    parts = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{total_h}" viewBox="0 0 {width} {total_h}" style="background:#ffffff;font-family:Helvetica,Arial,sans-serif;">'
    ]
    if title:
        parts.append(f'<text x="{width / 2:.1f}" y="30" text-anchor="middle" font-size="19" font-weight="700" fill="#0f172a">{_esc(title)}</text>')
    for idx, panel in enumerate(panels):
        parts.append(panel.render(0, top_pad + idx * panel_height, width, panel_height, f"clip_{idx}"))
    parts.append("</svg>")
    with open(path, "w", encoding="utf-8") as fh:
        fh.write("\n".join(parts))
