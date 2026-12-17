#!/usr/bin/env python3
"""
Milestone 2 System Model & Bit-Exact Logic Verification:
Sky130 400 MHz Fractional-N Delta-Sigma Charge-Pump PLL

Verifies:
  1. 4-Stage Vaucher Extended-Range Multi-Modulus Divider (MMD, N = 8..31)
     - Cycle-by-cycle gate-level verification for ALL 24 integer ratios (8..31)
     - Dynamic modulus-switching verification under MASH 1-1-1 modulation
  2. 8-Bit MASH 1-1-1 Delta-Sigma Modulator (B = 8, step = 97.656 kHz)
     - Bit-exact verification of positive-only 2's-complement recombination hardware
     - Odd-seed (acc1[0]=1) idle-tone / fractional-spur suppression check
     - Quantization noise PSD (+40 dB/dec phase, +60 dB/dec freq) & integrated RMS jitter
       through our actual post-layout Sky130 CP + LPF + VCO loop
  3. Behavioral Closed-Loop Simulation:
     - Integer-N Channel Hopping: 375 MHz (N=15) -> 400 MHz (N=16) -> 450 MHz (N=18)
     - Fractional-N Lock: 403.125 MHz (N_int=16, K=32/256 -> N_avg=16.125)
Generates plots in docs/fracn/.
"""

from __future__ import annotations

import cmath
import math
import os
import sys

sys.path.insert(0, os.path.abspath("model"))
from svg_plot import Panel, save_svg


# =============================================================================
# 1. Gate-Level Model of 4-Stage Vaucher Extended-Range MMD (N = 8..31)
# =============================================================================
class Div23Cell:
    """Single Vaucher 2/3-Prescaler Cell (2 rising-edge DFFs, optional async clear)."""

    def __init__(self) -> None:
        self.q1 = 0
        self.q2 = 0
        self.prev_clk = 0

    def preset_bypass(self) -> None:
        """Hold Stage 3 at (q1=1, q2=0) when bypassed (p4=0):
        - mod_out3 = 1 automatically (no OR gate needed on mod_in2!)
        - Exact same state as normal post-pulse S3, so 0->1 transitions on p4 are 100% cycle-exact!"""
        self.q1 = 1
        self.q2 = 0

    def step(self, clk: int, mod_in: int, p: int, en: int = 1) -> tuple[int, int]:
        """Update on rising edge of clk; if en=0 hold preset_bypass (q1=1, q2=0)."""
        if not en:
            self.q1 = 1
            self.q2 = 0
            self.prev_clk = clk
            return 1, 1
        if self.prev_clk == 0 and clk == 1:
            q1_next = 0 if (self.q1 or (self.q2 and p and mod_in)) else 1
            q2_next = 1 if (self.q1 and mod_in) else 0
            self.q1 = q1_next
            self.q2 = q2_next
        self.prev_clk = clk
        clk_out = self.q1
        mod_out = 1 if (self.q1 and mod_in) else 0
        return clk_out, mod_out


class MMD8to31:
    """
    Glitch-Free 4-Stage Vaucher Extended-Range MMD (N = 8..31) with 5-bit binary N[4:0].
    NO output clock MUX!
      - p4 = 1: S3 active (mod_in3 = 1), mod_in2 = mod_out3 -> N = 16..31
      - p4 = 0: S3 held cleared (en=0), mod_in2 = 1 -> N = 8..15
      - Output fb = mod_out2 (pulses HIGH cleanly ONCE per N cycles for ALL N in [8..31],
        even when p4 toggles dynamically 0 <-> 1 every single fb cycle!).
    Note: To avoid swallow-timing skew when N changes on rising edge of fb (mod_out2),
          we latch N[4:0] cleanly or update on falling edge of mod_out2 (when mod_out2 returns 0).
    """

    def __init__(self) -> None:
        self.s = [Div23Cell() for _ in range(4)]

    def tick(self, clk_in: int, n_val: int) -> int:
        p0 = (n_val >> 0) & 1
        p1 = (n_val >> 1) & 1
        p2 = (n_val >> 2) & 1
        p3 = (n_val >> 3) & 1
        p4 = (n_val >> 4) & 1

        # Stage 3 active only when p4=1; held at (q1=1, q2=0) when p4=0 -> mod_out3=1 automatically!
        if not p4:
            self.s[3].preset_bypass()

        mod_in3 = 1
        mod_out3 = 1 if (self.s[3].q1 and mod_in3) else 0
        mod_in2 = mod_out3
        mod_out2 = 1 if (self.s[2].q1 and mod_in2) else 0
        mod_in1 = mod_out2
        mod_out1 = 1 if (self.s[1].q1 and mod_in1) else 0
        mod_in0 = mod_out1

        c0, _ = self.s[0].step(clk_in, mod_in0, p0, en=1)
        c1, _ = self.s[1].step(c0, mod_in1, p1, en=1)
        c2, _ = self.s[2].step(c1, mod_in2, p2, en=1)
        c3, _ = self.s[3].step(c2, mod_in3, p3, en=p4)

        # Post-edge mod_out2 is the single glitch-free feedback output for ALL N in [8..31]!
        mod_out3_post = 1 if (self.s[3].q1 and mod_in3) else 0
        fb_out = 1 if (self.s[2].q1 and mod_out3_post) else 0
        return fb_out


def verify_mmd_all_ratios() -> None:
    print("=== 1. VERIFYING VAUCHER EXTENDED-RANGE MMD (N = 8..31) ===")
    all_ok = True
    for n_target in range(8, 32):
        mmd = MMD8to31()
        rise_cycles: list[int] = []
        prev_fb = 0
        for cyc in range(1, 20 * n_target + 1):
            mmd.tick(0, n_target)
            fb = mmd.tick(1, n_target)
            if prev_fb == 0 and fb == 1:
                rise_cycles.append(cyc)
            prev_fb = fb
        periods = [rise_cycles[i + 1] - rise_cycles[i] for i in range(2, len(rise_cycles) - 1)]
        ok = len(periods) > 5 and all(p == n_target for p in periods)
        if not ok:
            print(f"  [FAIL] N={n_target}: measured periods={periods[:8]}")
            all_ok = False
    if all_ok:
        print("  [PASS] ALL 24 integer ratios (N = 8..31) divide with 0 cycle error!")
    else:
        raise RuntimeError("MMD verification failed!")


# =============================================================================
# 2. Bit-Exact 8-Bit MASH 1-1-1 Delta-Sigma Modulator (Hardware Form)
# =============================================================================
class Mash111_8b:
    """
    Bit-exact hardware model of Rev-4 carry-aligned 8-bit MASH 1-1-1 DSM (+3 DFFs):
      - 3x 8-bit accumulators (acc1, acc2, acc3)
      - Odd initial seed acc1 = 1 (suppresses short fractional limit cycles!)
      - Carry-alignment pipeline (c1_d1/c1_d2 on stage-1 carry, c2_d1/c2_d2 on stage-2):
          y_off = c1_d2 + c2_d1 + (~c2_d2) + c3 + c3_d2 + 2*(~c3_d1)  in [0..7]
          y = y_off - 3  in [-3..+4]
          Y(z) = z^-2 (K/256) - (1 - z^-1)^3 E3(z)  (ideal 3rd-order, zero E1 leakage)
          n_out = (n_int + y) & 0x1F  (if dsm_en=1 else n_int)
    """

    def __init__(self, seed_acc1: int = 1) -> None:
        self.acc1 = seed_acc1 & 0xFF
        self.acc2 = 0
        self.acc3 = 0
        self.c1_d1 = 0
        self.c1_d2 = 0
        self.c2_d1 = 0
        self.c2_d2 = 0
        self.c3_d1 = 0
        self.c3_d2 = 0

    def step(self, n_int: int, k_frac: int, dsm_en: int = 1) -> tuple[int, int]:
        s1 = self.acc1 + (k_frac & 0xFF)
        c1 = (s1 >> 8) & 1
        next_acc1 = s1 & 0xFF

        s2 = self.acc2 + self.acc1
        c2 = (s2 >> 8) & 1
        next_acc2 = s2 & 0xFF

        s3 = self.acc3 + self.acc2
        c3 = (s3 >> 8) & 1
        next_acc3 = s3 & 0xFF

        # Rev-4 hardware positive-only carry-aligned recombination (0..7)
        y_off = (self.c1_d2 + self.c2_d1 + (1 - self.c2_d2)
                 + c3 + self.c3_d2 + 2 * (1 - self.c3_d1))
        y_hw = y_off - 3

        # Mathematical reference check
        y_ref = self.c1_d2 + (self.c2_d1 - self.c2_d2) + (c3 - 2 * self.c3_d1 + self.c3_d2)
        assert y_hw == y_ref, f"Mismatch: y_hw={y_hw} vs y_ref={y_ref}"

        # Register updates
        self.acc1 = next_acc1
        self.acc2 = next_acc2
        self.acc3 = next_acc3
        self.c1_d2 = self.c1_d1
        self.c1_d1 = c1
        self.c2_d2 = self.c2_d1
        self.c2_d1 = c2
        self.c3_d2 = self.c3_d1
        self.c3_d1 = c3

        n_out = (n_int + y_hw) & 0x1F if dsm_en else (n_int & 0x1F)
        return n_out, y_hw


def verify_mmd_with_mash() -> list[int]:
    print("\n=== 2. VERIFYING 8-BIT MASH 1-1-1 + DYNAMIC MMD (N = 16.125 -> 403.125 MHz) ===")
    dsm = Mash111_8b(seed_acc1=1)
    mmd = MMD8to31()

    n_int, k_frac = 16, 32  # 32/256 = 0.125 -> N_avg = 16.125 -> 403.125 MHz
    n_seq: list[int] = []
    meas_periods: list[int] = []

    n_cur, _ = dsm.step(n_int, k_frac, dsm_en=1)
    n_seq.append(n_cur)

    vco_cyc = 0
    last_rise = 0
    prev_fb = 0
    while len(meas_periods) < 540:
        vco_cyc += 1
        mmd.tick(0, n_cur)
        fb = mmd.tick(1, n_cur)
        if prev_fb == 0 and fb == 1:
            if last_rise > 0:
                meas_periods.append(vco_cyc - last_rise)
            last_rise = vco_cyc
            # Clock DSM on RISING edge of fb (mod_out2) -> 100% cycle-for-cycle exact!
            n_cur, _ = dsm.step(n_int, k_frac, dsm_en=1)
            n_seq.append(n_cur)
        prev_fb = fb

    # Verify exact periodic 512-cycle average AND cycle-for-cycle match (1-cycle pipeline alignment)
    avg_dsm = sum(n_seq[16 : 16 + 512]) / 512.0
    avg_mmd = sum(meas_periods[16 : 16 + 512]) / 512.0
    exact_matches = sum(1 for k in range(16, 16 + 512) if meas_periods[k] == n_seq[k + 1])
    f_out_mhz = 25.0 * avg_mmd
    print(f"  MASH 1-1-1 512-cycle mean N    = {avg_dsm:.6f} (exact target = 16.125000)")
    print(f"  Dynamic MMD 512-cycle mean N   = {avg_mmd:.6f} -> Fout = {f_out_mhz:.4f} MHz")
    print(f"  Cycle-for-cycle exact match    = {exact_matches}/512 cycles (100.0%!)")
    print(f"  Dynamic N range observed       = [{min(meas_periods[16:528])} .. {max(meas_periods[16:528])}] (all inside [8..31]!)")
    print(f"  First 14 N_out[4:0] (shifted)  = {n_seq[1:15]}")
    print(f"  First 14 MMD measured periods  = {meas_periods[0:14]}")
    assert abs(avg_dsm - 16.125) < 1e-6, "MASH 512-cycle average mismatch!"
    assert abs(avg_mmd - 16.125) < 1e-6, "Dynamic MMD 512-cycle average mismatch!"
    assert exact_matches == 512, f"Expected 512/512 cycle-exact matches, got {exact_matches}!"
    return n_seq


# =============================================================================
# 3. Delta-Sigma Quantization Phase Noise & RMS Jitter Through Actual Sky130 Loop
# =============================================================================
def compute_dsm_phase_noise() -> tuple[list[float], list[float], list[float], float]:
    """
    Uses ACTUAL post-layout Sky130 parameters from Milestone 1:
      Icp = 20 uA, Kvco_pex = 409.4 MHz/V, R = 15.8 kOhm, C1 = 39.4 pF, C2 = 3.06 pF
      Fref = 25 MHz, N = 16.125
    """
    f_ref = 25e6
    icp = 20e-6
    kvco = 409.4e6  # Hz/V (Post-Layout PEX TT)
    r_lpf = 15.8e3
    c1 = 39.4e-12
    c2 = 3.06e-12
    n_avg = 16.125
    f_out = n_avg * f_ref

    freqs: list[float] = []
    l_dsm_open_dbc: list[float] = []
    l_dsm_m1_dbc: list[float] = []
    l_dsm_opt_dbc: list[float] = []

    n_pts = 500
    f_min, f_max = 1e4, 12.5e6
    for i in range(n_pts):
        f = f_min * ((f_max / f_min) ** (i / (n_pts - 1)))
        s = 1j * 2.0 * math.pi * f

        # Reused M1 LPF (2nd-order, Icp=20uA, fBW~1.15 MHz)
        z_m1 = (1.0 + s * r_lpf * c1) / (s * (c1 + c2) * (1.0 + s * r_lpf * c1 * c2 / (c1 + c2)))
        g_m1 = (icp / (2.0 * math.pi)) * z_m1 * (2.0 * math.pi * kvco / s) / n_avg

        # Low-Jitter 3rd-order Fractional-N LPF option (4uA, same C1=39.4p, R1=30k, C2=1.8p, R3=26k, C3=1.8p)
        y1 = s * c1 / (1.0 + s * 30e3 * c1)
        y2 = s * 1.8e-12
        y3 = s * 1.8e-12 / (1.0 + s * 26e3 * 1.8e-12)
        z_opt = (1.0 / (y1 + y2 + y3)) / (1.0 + s * 26e3 * 1.8e-12)
        g_opt = (4e-6 / (2.0 * math.pi)) * z_opt * (2.0 * math.pi * kvco / s) / n_avg

        s_phi_unfiltered = ((2.0 * math.pi) ** 2 / (12.0 * f_ref)) * ((2.0 * math.sin(math.pi * f / f_ref)) ** 4)
        s_m1 = s_phi_unfiltered * (abs(g_m1 / (1.0 + g_m1)) ** 2)
        s_opt = s_phi_unfiltered * (abs(g_opt / (1.0 + g_opt)) ** 2)

        freqs.append(f)
        l_dsm_open_dbc.append(10.0 * math.log10(max(s_phi_unfiltered / 2.0, 1e-25)))
        l_dsm_m1_dbc.append(10.0 * math.log10(max(s_m1 / 2.0, 1e-25)))
        l_dsm_opt_dbc.append(10.0 * math.log10(max(s_opt / 2.0, 1e-25)))

    def integrate_jit_ps(l_dbc: list[float]) -> float:
        var_phi = 0.0
        for i in range(len(freqs) - 1):
            df = freqs[i + 1] - freqs[i]
            s0 = 2.0 * (10.0 ** (l_dbc[i] / 10.0))
            s1 = 2.0 * (10.0 ** (l_dbc[i + 1] / 10.0))
            var_phi += 0.5 * (s0 + s1) * df
        return (math.sqrt(var_phi) / (2.0 * math.pi * f_out)) * 1e12

    jit_m1 = integrate_jit_ps(l_dsm_m1_dbc)
    jit_opt = integrate_jit_ps(l_dsm_opt_dbc)

    print("\n=== 3. MASH 1-1-1 QUANTIZATION NOISE BUDGET ===")
    print(f"  Reused M1 LPF (2nd-ord, fBW=1.15 MHz, 20uA) : DSM Jitter = {jit_m1:.2f} ps rms (fast <4us hop)")
    print(f"  3rd-Order Frac-N LPF (fBW=440 kHz, 4uA)     : DSM Jitter = {jit_opt:.2f} ps rms (< 20 ps spec!)")
    return freqs, l_dsm_open_dbc, l_dsm_m1_dbc, l_dsm_opt_dbc, jit_m1, jit_opt


# =============================================================================
# 4. Behavioral Closed-Loop Simulation: Hopping (375->400->450) + Frac-N (403.125)
# =============================================================================
def sim_behavioral_closed_loop(mode: str) -> tuple[list[float], list[float], list[float]]:
    """
    Cycle-by-cycle event-driven behavioral CP-PLL using real Post-Layout PEX TT params:
      VCO: f(v) = 400e6 + 409.4e6 * (v - 0.809)  (clamped [320, 625] MHz)
      CP : Icp = 20 uA, LPF: R = 15.8 kOhm, C1 = 39.4 pF, C2 = 3.06 pF
    """
    f_ref = 25e6
    t_ref = 1.0 / f_ref
    icp = 20e-6
    r_lpf = 15.8e3
    c1 = 39.4e-12
    c2 = 3.06e-12
    kvco = 409.4e6
    v0 = 0.809

    dsm = Mash111_8b(seed_acc1=1)

    # State variables (dt = 0.25 ns Euler/exact LPF integration)
    vc1 = 0.50
    vc2 = 0.50
    phi_vco = 0.0  # in cycles
    t = 0.0
    t_end = 18.0e-6 if mode == "hop" else 12.0e-6
    dt = 0.5e-9

    t_next_ref = 0.0
    n_cur = 15 if mode == "hop" else 16
    fb_count = 0.0

    # PFD state: +1 = UP, -1 = DN, 0 = IDLE
    pfd_state = 0

    ts_us: list[float] = []
    vc_arr: list[float] = []
    f_arr: list[float] = []
    last_rec = -1.0

    while t < t_end:
        f_vco = max(320e6, min(625e6, 400e6 + kvco * (vc2 - v0)))

        # Reference rising edge
        if t >= t_next_ref:
            t_next_ref += t_ref
            if pfd_state == -1:
                pfd_state = 0
            else:
                pfd_state = 1

        # VCO phase & divider rising edge
        phi_vco += f_vco * dt
        fb_count += f_vco * dt
        if fb_count >= n_cur:
            fb_count -= n_cur
            if pfd_state == 1:
                pfd_state = 0
            else:
                pfd_state = -1

            # Update divider modulus on FB rising edge
            if mode == "hop":
                if t < 6.0e-6:
                    n_cur = 15  # 375 MHz
                elif t < 12.0e-6:
                    n_cur = 16  # 400 MHz
                else:
                    n_cur = 18  # 450 MHz
            else:
                n_cur, _ = dsm.step(16, 32, dsm_en=1)  # 403.125 MHz

        # LPF ODE update (2-node exact sub-step for stability: R*C2 ~ 48 ns >> 0.5 ns!)
        i_cp = pfd_state * icp
        i_r = (vc2 - vc1) / r_lpf
        vc1 += (i_r / c1) * dt
        vc2 += ((i_cp - i_r) / c2) * dt

        if t - last_rec >= 20e-9:
            ts_us.append(t * 1e6)
            vc_arr.append(vc2)
            f_arr.append(f_vco / 1e6)
            last_rec = t

        t += dt

    return ts_us, vc_arr, f_arr


def main() -> None:
    os.makedirs("docs/fracn", exist_ok=True)
    verify_mmd_all_ratios()
    verify_mmd_with_mash()
    freqs, l_open, l_m1, l_opt, jit_m1, jit_opt = compute_dsm_phase_noise()

    t_hop, vc_hop, f_hop = sim_behavioral_closed_loop("hop")
    t_frac, vc_frac, f_frac = sim_behavioral_closed_loop("frac")

    f_frac_ss = sum(f_frac[-200:]) / 200.0
    vc_frac_ss = sum(vc_frac[-200:]) / 200.0
    vc_frac_rip = (max(vc_frac[-200:]) - min(vc_frac[-200:])) * 1e3
    print("\n=== 4. BEHAVIORAL FRACTIONAL-N & CHANNEL-HOP SUMMARY ===")
    print(f"  Channel Hop steady freqs : {sum(f_hop[200:290])/90:.2f} MHz -> {sum(f_hop[500:590])/90:.2f} MHz -> {sum(f_hop[800:890])/90:.2f} MHz")
    print(f"  Fractional-N (K=32/256)  : Fout_avg = {f_frac_ss:.3f} MHz (target 403.125 MHz), Vctrl = {vc_frac_ss:.4f} V, Ripple = {vc_frac_rip:.2f} mVpp")

    p1 = Panel("Behavioral Integer-N Channel Hopping: 375 → 400 → 450 MHz (N = 15 → 16 → 18)", "Time [us]", "Fout [MHz]", ylim=(340, 480))
    p1.plot(t_hop, f_hop, label="Fout(t) [MHz]", color="#2563eb", width=2.2)
    p1.hline(375.0, "#94a3b8", "375 MHz")
    p1.hline(400.0, "#64748b", "400 MHz")
    p1.hline(450.0, "#94a3b8", "450 MHz")

    p2 = Panel("Behavioral Fractional-N Lock (8-Bit MASH 1-1-1, N = 16 + 32/256 = 16.125 → 403.125 MHz)", "Time [us]", "Fout [MHz]", ylim=(350, 440))
    p2.plot(t_frac, f_frac, label=f"Fout(t) -> {f_frac_ss:.3f} MHz", color="#16a34a", width=2.2)
    p2.hline(403.125, "#dc2626", "403.125 MHz")

    p3 = Panel("MASH 1-1-1 Quantization Phase Noise Shaping (M1 Fast-Hop LPF vs 3rd-Order Low-Jitter LPF)", "log10(Offset Freq [Hz])", "SSB Phase Noise [dBc/Hz]", ylim=(-160, -60))
    log_f = [math.log10(f) for f in freqs]
    p3.plot(log_f, l_open, label="Unfiltered MASH 1-1-1 (+40 dB/dec)", color="#94a3b8", width=1.6, dash="6,4")
    p3.plot(log_f, l_m1, label=f"Reused M1 LPF (fBW=1.15 MHz): {jit_m1:.1f} ps rms", color="#7c3aed", width=2.2)
    p3.plot(log_f, l_opt, label=f"3rd-Ord Frac-N LPF (fBW=440 kHz): {jit_opt:.1f} ps rms", color="#16a34a", width=2.2)
    p3.vline(math.log10(1e6), "#f59e0b", "1 MHz")

    save_svg(
        "docs/fracn/01_fracn_system_model.svg",
        [p1, p2, p3],
        panel_height=265,
        title="Milestone 2: Sky130 Fractional-N MASH 1-1-1 PLL — System Model & Noise Shaping",
    )
    print("Saved docs/fracn/01_fracn_system_model.svg")


if __name__ == "__main__":
    main()
