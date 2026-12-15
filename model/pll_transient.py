#!/usr/bin/env python3
"""
Event-Driven Exact-ODE Transient Behavioral Simulator for Sky130 CP-PLL
=======================================================================
Models:
  - Tri-state DFF PFD state machine (UP, DN, simultaneous reset pulse tau_rst)
  - Charge Pump with configurable UP/DN current mismatch and leakage current
  - Exact analytical 2nd-order passive LPF step (R + C1 || C2)
  - Clamped linear VCO (200-650 MHz across Vctrl in [0.23V, 1.73V] at TT)
  - Feedback divider (/N), including optional step change in N (Milestone 2 test)
  - Exact steady-state Vctrl ripple & Reference Spur extraction via DFT

Usage:
  python3 model/pll_transient.py
"""

from __future__ import annotations

import math
import os
from dataclasses import dataclass

from pll_model import LoopFilter, PLLSpec, synthesize_loop_filter
from svg_plot import Panel, save_svg


@dataclass
class TransientConfig:
    t_stop: float = 15e-6          # Total simulation duration [s]
    vctrl_init: float = 0.25       # Initial Vctrl [V] (near lower tuning bound)
    v0_nom: float = 0.90           # Vctrl at nominal f_out = 400 MHz [V]
    v_min: float = 0.05            # Supply rail lower clamp [V]
    v_max: float = 1.75            # Supply rail upper clamp [V]
    f_vco_min: float = 180e6       # VCO minimum frequency floor [Hz]
    f_vco_max: float = 700e6       # VCO maximum frequency ceiling [Hz]
    cp_mismatch: float = 0.05      # +5% UP/DN current mismatch (I_up = Icp*(1+m/2), I_dn = Icp*(1-m/2))
    i_leak: float = 5e-9           # LPF/CP leakage current [A]
    tau_rst: float = 200e-12       # PFD minimum reset pulse width [s]
    k_vco_scale: float = 1.0       # Corner multiplier for Kvco
    f0_shift_hz: float = 0.0       # Corner offset for f_vco(v0_nom) [Hz]
    n_step_time: float | None = None  # Optional time to switch N (Milestone 2 check)
    n_step_val: int | None = None


def _lpf_advance(
    v1: float,
    vc: float,
    i_in: float,
    dt: float,
    lpf: LoopFilter,
    v_min: float,
    v_max: float,
) -> tuple[float, float, float]:
    """Advance (v1, vc) analytically over dt under constant current i_in.

    Returns (v1_new, vc_new, integral_of_vc_over_dt).
    """
    if dt <= 0.0:
        return v1, vc, 0.0

    c_tot = lpf.C1 + lpf.C2
    tau_p = lpf.R * (lpf.C1 * lpf.C2) / c_tot
    v_avg0 = (lpf.C1 * v1 + lpf.C2 * vc) / c_tot
    d0 = vc - v1
    d_inf = i_in * lpf.R * (lpf.C1 / c_tot)

    exp_term = math.exp(-dt / tau_p) if dt / tau_p < 500.0 else 0.0
    v_avg1 = v_avg0 + (i_in / c_tot) * dt
    d1 = d_inf + (d0 - d_inf) * exp_term

    v1_new = v_avg1 - (lpf.C2 / c_tot) * d1
    vc_new = v_avg1 + (lpf.C1 / c_tot) * d1

    int_vavg = v_avg0 * dt + 0.5 * (i_in / c_tot) * dt * dt
    int_d = d_inf * dt + (d0 - d_inf) * tau_p * (1.0 - exp_term)
    int_vc = int_vavg + (lpf.C1 / c_tot) * int_d

    # Rail clamping
    if vc_new < v_min:
        vc_new = v_min
        v1_new = max(v1_new, v_min)
        int_vc = max(int_vc, v_min * dt)
    elif vc_new > v_max:
        vc_new = v_max
        v1_new = min(v1_new, v_max)
        int_vc = min(int_vc, v_max * dt)

    return v1_new, vc_new, int_vc


def _vco_freq(vc: float, spec: PLLSpec, cfg: TransientConfig) -> float:
    kv = spec.K_vco * cfg.k_vco_scale
    f = (spec.f_out + cfg.f0_shift_hz) + kv * (vc - cfg.v0_nom)
    return max(cfg.f_vco_min, min(cfg.f_vco_max, f))


def _solve_div_edge_dt(
    phi_rem: float,
    v1: float,
    vc: float,
    i_in: float,
    dt_max: float,
    n_curr: int,
    spec: PLLSpec,
    lpf: LoopFilter,
    cfg: TransientConfig,
) -> float | None:
    """Find dt in (0, dt_max] where divider phase advances by phi_rem (cycles)."""
    kv = spec.K_vco * cfg.k_vco_scale
    f_base = spec.f_out + cfg.f0_shift_hz

    def delta_phi(dt: float) -> float:
        _, vc_end, int_vc = _lpf_advance(v1, vc, i_in, dt, lpf, cfg.v_min, cfg.v_max)
        # If operating strictly within linear VCO region, use exact integral; else midpoint
        f_start = f_base + kv * (vc - cfg.v0_nom)
        f_end = f_base + kv * (vc_end - cfg.v0_nom)
        if cfg.f_vco_min <= f_start <= cfg.f_vco_max and cfg.f_vco_min <= f_end <= cfg.f_vco_max:
            int_f = (f_base - kv * cfg.v0_nom) * dt + kv * int_vc
        else:
            f_mid = _vco_freq(int_vc / dt, spec, cfg) if dt > 0 else _vco_freq(vc, spec, cfg)
            int_f = f_mid * dt
        return int_f / n_curr

    if delta_phi(dt_max) < phi_rem:
        return None

    # Bracketed bisection + secant for guaranteed convergence to < 1e-16 s
    lo, hi = 0.0, dt_max
    for _ in range(45):
        mid = 0.5 * (lo + hi)
        if delta_phi(mid) >= phi_rem:
            hi = mid
        else:
            lo = mid
        if hi - lo < 1e-15:
            break
    return 0.5 * (lo + hi)


def simulate_transient(spec: PLLSpec, lpf: LoopFilter, cfg: TransientConfig) -> dict:
    """Run event-driven transient CP-PLL simulation."""
    t = 0.0
    v1 = cfg.vctrl_init
    vc = cfg.vctrl_init
    phi_div = 0.0  # Divider phase in cycles [0, 1)

    up = False
    dn = False
    t_reset = float("inf")
    t_next_ref = spec.t_ref  # First rising edge at t = T_ref
    n_curr = spec.N

    i_up = spec.I_cp * (1.0 + 0.5 * cfg.cp_mismatch)
    i_dn = spec.I_cp * (1.0 - 0.5 * cfg.cp_mismatch)

    times: list[float] = [0.0]
    vctrls: list[float] = [vc]
    freqs_mhz: list[float] = [_vco_freq(vc, spec, cfg) / 1e6]
    # Also record high-res last 2 reference cycles for ripple / spur extraction
    ss_t: list[float] = []
    ss_vc: list[float] = []
    t_ss_start = cfg.t_stop - 2.5 * spec.t_ref

    def current_cp() -> float:
        i_val = -cfg.i_leak
        if up:
            i_val += i_up
        if dn:
            i_val -= i_dn
        return i_val

    while t < cfg.t_stop:
        if cfg.n_step_time is not None and cfg.n_step_val is not None and t >= cfg.n_step_time:
            n_curr = cfg.n_step_val

        i_in = current_cp()
        t_step_event = (
            cfg.n_step_time
            if (cfg.n_step_time is not None and t < cfg.n_step_time)
            else float("inf")
        )
        t_bound = min(t_next_ref, t_reset, t_step_event, cfg.t_stop)
        dt_max = t_bound - t

        dt_div = _solve_div_edge_dt(1.0 - phi_div, v1, vc, i_in, dt_max, n_curr, spec, lpf, cfg)
        if dt_div is not None:
            dt = dt_div
            event = "DIV"
        else:
            dt = dt_max
            if t_bound == t_reset:
                event = "RST"
            elif t_bound == t_next_ref:
                event = "REF"
            elif t_bound == t_step_event:
                event = "NSTEP"
            else:
                event = "END"

        # If inside steady-state observation window, log fine sub-points for exact DFT
        if t + dt >= t_ss_start and dt > 0:
            n_sub = 8 if dt > 1e-9 else 2
            v1_s, vc_s = v1, vc
            for k in range(1, n_sub + 1):
                sub_dt = dt / n_sub
                v1_s, vc_s, _ = _lpf_advance(v1_s, vc_s, i_in, sub_dt, lpf, cfg.v_min, cfg.v_max)
                ts = t + k * sub_dt
                if ts >= t_ss_start:
                    ss_t.append(ts)
                    ss_vc.append(vc_s)

        # Advance state to event
        v1_new, vc_new, int_vc = _lpf_advance(v1, vc, i_in, dt, lpf, cfg.v_min, cfg.v_max)
        if event == "DIV":
            phi_div = 0.0
        else:
            kv = spec.K_vco * cfg.k_vco_scale
            f_base = spec.f_out + cfg.f0_shift_hz
            f_start = f_base + kv * (vc - cfg.v0_nom)
            f_end = f_base + kv * (vc_new - cfg.v0_nom)
            if dt > 0:
                if cfg.f_vco_min <= f_start <= cfg.f_vco_max and cfg.f_vco_min <= f_end <= cfg.f_vco_max:
                    int_f = (f_base - kv * cfg.v0_nom) * dt + kv * int_vc
                else:
                    int_f = _vco_freq(int_vc / dt, spec, cfg) * dt
                phi_div += int_f / n_curr

        t += dt
        v1, vc = v1_new, vc_new

        # Handle PFD state transition
        if event == "REF":
            up = True
            t_next_ref += spec.t_ref
            if up and dn and math.isinf(t_reset):
                t_reset = t + cfg.tau_rst
        elif event == "DIV":
            dn = True
            if up and dn and math.isinf(t_reset):
                t_reset = t + cfg.tau_rst
        elif event == "RST":
            up = False
            dn = False
            t_reset = float("inf")
        elif event == "NSTEP" and cfg.n_step_val is not None:
            n_curr = cfg.n_step_val

        # Log on REF edges (and NSTEP) for clean waveform plotting
        if event in ("REF", "NSTEP", "END"):
            times.append(t)
            vctrls.append(vc)
            freqs_mhz.append(_vco_freq(vc, spec, cfg) / 1e6)

    # Compute lock time (last time |f_out - f_target| > 0.1% of f_target)
    f_target_mhz = (spec.f_ref * (cfg.n_step_val if cfg.n_step_val else spec.N)) / 1e6
    tol_mhz = 0.001 * f_target_mhz  # +/- 0.1% (+/- 400 kHz at 400 MHz)
    t_lock_start = cfg.n_step_time if cfg.n_step_time is not None else 0.0
    t_lock = float("nan")
    for idx in range(len(times) - 1, -1, -1):
        if times[idx] < t_lock_start:
            break
        if abs(freqs_mhz[idx] - f_target_mhz) > tol_mhz:
            t_lock = (times[min(idx + 1, len(times) - 1)] - t_lock_start)
            break
    if math.isnan(t_lock):
        t_lock = 0.0

    # Extract steady-state Vctrl ripple & fundamental reference spur at f_ref
    t_end = ss_t[-1]
    t_win_start = t_end - spec.t_ref
    win_t = [tv for tv in ss_t if tv >= t_win_start]
    win_v = [vv for tv, vv in zip(ss_t, ss_vc) if tv >= t_win_start]
    v_ripple_pp = (max(win_v) - min(win_v)) if win_v else 0.0

    # Compute exact Fourier coefficient of Vctrl(t) at f_ref via trapezoidal integration
    a1, b1 = 0.0, 0.0
    w_ref = 2.0 * math.pi * spec.f_ref
    for i in range(len(win_t) - 1):
        dt_i = win_t[i + 1] - win_t[i]
        tm = 0.5 * (win_t[i] + win_t[i + 1]) - t_win_start
        vm = 0.5 * (win_v[i] + win_v[i + 1])
        a1 += vm * math.cos(w_ref * tm) * dt_i
        b1 += vm * math.sin(w_ref * tm) * dt_i
    v_m1 = (2.0 / spec.t_ref) * math.hypot(a1, b1)  # Peak amplitude at f_ref [V]
    kv_eff = spec.K_vco * cfg.k_vco_scale
    beta = (kv_eff * v_m1) / spec.f_ref  # FM modulation index
    ref_spur_dbc = 20.0 * math.log10(max(beta / 2.0, 1e-12))

    return {
        "times_us": [tv * 1e6 for tv in times],
        "vctrls": vctrls,
        "freqs_mhz": freqs_mhz,
        "ss_t_ns": [(tv - t_win_start) * 1e9 for tv in win_t],
        "ss_vc_mv": [vv * 1e3 for vv in win_v],
        "lock_time_us": t_lock * 1e6,
        "v_ripple_pp_mv": v_ripple_pp * 1e3,
        "v_m1_uv": v_m1 * 1e6,
        "ref_spur_dbc": ref_spur_dbc,
        "vctrl_final": vctrls[-1],
        "fout_final_mhz": freqs_mhz[-1],
    }


def main() -> None:
    out_dir = "docs/model"
    os.makedirs(out_dir, exist_ok=True)
    spec = PLLSpec()
    lpf = synthesize_loop_filter(spec)

    # 1. Startup Lock across TT / SS / FF VCO corners
    res_tt = simulate_transient(spec, lpf, TransientConfig(k_vco_scale=1.0, f0_shift_hz=0.0))
    res_ss = simulate_transient(spec, lpf, TransientConfig(k_vco_scale=0.75, f0_shift_hz=-80e6))
    res_ff = simulate_transient(spec, lpf, TransientConfig(k_vco_scale=1.30, f0_shift_hz=+90e6))

    # 2. Frequency step test (preview of Milestone 2 programmable divider N=16 -> 18)
    res_step = simulate_transient(
        spec,
        lpf,
        TransientConfig(t_stop=15e-6, vctrl_init=0.90, n_step_time=5e-6, n_step_val=18),
    )

    p_vc = Panel(
        "PLL Startup Transient: Control Voltage Vctrl(t) Across Corners",
        "Time [us]",
        "Vctrl [V]",
        ylim=(0.1, 1.5),
    )
    p_vc.plot(res_tt["times_us"], res_tt["vctrls"], label=f"TT (Kvco=300M, lock={res_tt['lock_time_us']:.2f} us)", color="#2563eb", width=2.4)
    p_vc.plot(res_ss["times_us"], res_ss["vctrls"], label=f"SS (Kvco=225M, -80MHz, lock={res_ss['lock_time_us']:.2f} us)", color="#dc2626", width=1.9, dash="6,4")
    p_vc.plot(res_ff["times_us"], res_ff["vctrls"], label=f"FF (Kvco=390M, +90MHz, lock={res_ff['lock_time_us']:.2f} us)", color="#16a34a", width=1.9, dash="6,4")
    p_vc.vline(10.0, "#f59e0b", "Spec Lock < 10 us")

    p_f = Panel(
        "PLL Output Frequency Acquisition Fout(t) (Target = 400 MHz ± 0.1%)",
        "Time [us]",
        "Fout [MHz]",
        ylim=(180, 480),
    )
    p_f.plot(res_tt["times_us"], res_tt["freqs_mhz"], label="TT Startup (N=16)", color="#2563eb", width=2.4)
    p_f.plot(res_ss["times_us"], res_ss["freqs_mhz"], label="SS Startup (N=16)", color="#dc2626", width=1.8, dash="6,4")
    p_f.plot(res_ff["times_us"], res_ff["freqs_mhz"], label="FF Startup (N=16)", color="#16a34a", width=1.8, dash="6,4")
    p_f.plot(res_step["times_us"], res_step["freqs_mhz"], label=f"N Step 16->18 (400->450M, lock={res_step['lock_time_us']:.2f} us)", color="#7c3aed", width=1.8)
    p_f.hline(400.0, "#64748b", "400 MHz")

    p_rip = Panel(
        "Steady-State Vctrl Ripple Over One Reference Period (5% CP Mismatch, tau_rst=200ps, Ileak=5nA)",
        "Time Within Period [ns]",
        "Vctrl [mV]",
    )
    p_rip.plot(res_tt["ss_t_ns"], res_tt["ss_vc_mv"], label="TT Steady-State Vctrl", color="#0f766e", width=2.2)
    p_rip.annotate(
        f"Ripple_pp = {res_tt['v_ripple_pp_mv']:.3f} mV | Vm1(@25MHz) = {res_tt['v_m1_uv']:.1f} uV | Est. Ref Spur = {res_tt['ref_spur_dbc']:.1f} dBc (Spec < -45 dBc)"
    )

    save_svg(
        os.path.join(out_dir, "04_transient_lock_and_spur.svg"),
        [p_vc, p_f, p_rip],
        panel_height=280,
        title="Sky130 400 MHz CP-PLL Event-Driven Transient Lock & Reference Spur",
    )

    print("=" * 72)
    print("EVENT-DRIVEN TRANSIENT LOCK & REFERENCE SPUR SIMULATION")
    print("=" * 72)
    for name, r in [("TT (Nominal)", res_tt), ("SS (Slow VCO)", res_ss), ("FF (Fast VCO)", res_ff)]:
        print(
            f"  {name:14s}: Lock = {r['lock_time_us']:5.2f} us | "
            f"Vctrl_ss = {r['vctrl_final']:.3f} V | Fout = {r['fout_final_mhz']:.3f} MHz | "
            f"Ripple_pp = {r['v_ripple_pp_mv']:.3f} mV | Ref Spur = {r['ref_spur_dbc']:.1f} dBc"
        )
    print(
        f"  {'N: 16 -> 18':14s}: Lock = {res_step['lock_time_us']:5.2f} us | "
        f"Vctrl_ss = {res_step['vctrl_final']:.3f} V | Fout = {res_step['fout_final_mhz']:.3f} MHz"
    )
    print("=" * 72)


if __name__ == "__main__":
    main()
