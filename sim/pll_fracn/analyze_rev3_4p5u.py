#!/usr/bin/env python3
"""
Step 4 Analysis: Extended 4.5 us Full-Chip TT PEX (4:1 & 8:1 LFSR-DEM)
Extracts:
  1. Actual en[7:0] activation counts over one full 31-cycle LFSR period (1.24 us)
     after Gear-LO stabilizes -> verifies exact 3/31 and 4/31 weights in PEX netlist!
  2. Two separate acquisition metrics:
     (a) First locked=1 assertion time (t_lock_det)
     (b) Uniform frequency settling time (t_settle_0p5pct, t_settle_1p0pct):
         earliest time after which 8-cycle moving-average frequency enters and stays
         within +/-0.5% (+/-1.0%) of 403.125 MHz through end of simulation!
  3. Steady-state frequency, Vctrl ripple, period jitter, c2c jitter, and Gear-LO continuity
     over the extended settled window.
Also runs the exact same uniform frequency-settling metric on FF, SS, wideband base, and
fixed-narrow 8:1 so every run is compared apples-to-apples!
"""
import json
import math
import os

F_TARGET = 403.125  # MHz

def load_cols(path):
    rows = []
    with open(path) as f:
        for line in f:
            p = line.split()
            if len(p) >= 6:
                try:
                    rows.append([float(x) for x in p])
                except ValueError:
                    pass
    return rows

def extract_edges(ts, vs, vth):
    edges = []
    for i in range(1, len(ts)):
        if vs[i-1] < vth <= vs[i]:
            tc = ts[i-1] + (vth - vs[i-1]) / (vs[i] - vs[i-1]) * (ts[i] - ts[i-1])
            edges.append(tc)
    return edges

def interp_at(ts, ys, tq):
    lo, hi = 0, len(ts) - 1
    if tq <= ts[0]: return ys[0]
    if tq >= ts[-1]: return ys[-1]
    while hi - lo > 1:
        mid = (lo + hi) // 2
        if ts[mid] <= tq: lo = mid
        else: hi = mid
    return ys[lo] + (tq - ts[lo]) / (ts[hi] - ts[lo]) * (ys[hi] - ys[lo])

def analyze_run(name, path, vdd=1.80, has_en8=False, settled_t0_us=2.80):
    rows = load_cols(path)
    ts   = [r[0] for r in rows]
    vc   = [r[1] for r in rows]
    clk  = [r[2] for r in rows]
    fb   = [r[3] for r in rows]
    lkd  = [r[4] for r in rows]
    ghi  = [r[5] for r in rows]
    vth  = 0.5 * vdd

    # 1. First locked=1 time
    t_lock_first = None
    for i in range(1, len(ts)):
        if ts[i] > 0.15e-6 and lkd[i-1] < vth <= lkd[i]:
            t_lock_first = ts[i-1] + (vth - lkd[i-1]) / (lkd[i] - lkd[i-1]) * (ts[i] - ts[i-1])
            break

    # Continuous Gear-LO start: ONLY valid if gear_hi stays low (< vth) through t_end!
    ended_gear_lo = (ghi[-1] < vth)
    ended_locked  = (lkd[-1] >= vth)
    t_gear_lo_cont = None
    if ended_gear_lo:
        for i in range(1, len(ts)):
            if ts[i] > 0.15e-6 and ghi[i-1] >= vth > ghi[i]:
                t_gear_lo_cont = ts[i-1] + (vth - ghi[i-1]) / (ghi[i] - ghi[i-1]) * (ts[i] - ts[i-1])

    # Count Gear-HI re-triggers after first lock
    retriggers = 0
    if t_lock_first is not None:
        for i in range(1, len(ts)):
            if ts[i] > t_lock_first + 10e-9 and ghi[i-1] < vth <= ghi[i]:
                retriggers += 1

    # 2. VCO edges -> 8-cycle & 16-cycle moving-average frequency for uniform settling time
    edges = extract_edges(ts, clk, vth)
    def find_settle_time(win_cyc, tol_pct):
        t_f, f_m = [], []
        for i in range(len(edges) - win_cyc):
            dt = edges[i + win_cyc] - edges[i]
            t_f.append(0.5 * (edges[i] + edges[i + win_cyc]))
            f_m.append((win_cyc / dt) / 1e6)
        # Walk backwards from end to find earliest time after which |f - F_TARGET|/F_TARGET <= tol_pct%
        tol = tol_pct / 100.0
        if not f_m or abs(f_m[-1] - F_TARGET) / F_TARGET > tol:
            return None
        last_out = -1
        for i in range(len(f_m) - 1, -1, -1):
            if abs(f_m[i] - F_TARGET) / F_TARGET > tol:
                last_out = i
                break
        if last_out == len(f_m) - 1:
            return None
        return t_f[last_out + 1] * 1e6

    # Note: under MASH 1-1-1, instantaneous 1-cycle f_VCO has +/-0.5-1% deterministic ripple,
    # so use 32-cycle (~80 ns, ~2 ref cycles) and 64-cycle (~160 ns, ~4 ref cycles) window averages
    # to measure clean loop frequency settling!
    t_set_32_1p0 = find_settle_time(32, 1.0)
    t_set_64_0p5 = find_settle_time(64, 0.5)
    t_set_64_1p0 = find_settle_time(64, 1.0)

    # 3. Settled window stats [settled_t0_us, t_end - 0.02 us]
    t_end_us = ts[-1] * 1e6
    t0_s = settled_t0_us * 1e-6
    t1_s = (t_end_us - 0.02) * 1e-6
    vc_win = [v for t, v in zip(ts, vc) if t0_s <= t <= t1_s]
    vc_avg = sum(vc_win) / len(vc_win)
    vc_rip_mv = (max(vc_win) - min(vc_win)) * 1e3

    e_win = [e for e in edges if t0_s <= e <= t1_s]
    Ts = [e_win[i+1] - e_win[i] for i in range(len(e_win) - 1)]
    T_mean = sum(Ts) / len(Ts)
    f_mean = 1.0 / T_mean / 1e6
    sig_T_ps = math.sqrt(sum((x - T_mean)**2 for x in Ts) / len(Ts)) * 1e12
    c2c_ps = math.sqrt(sum((Ts[i+1] - Ts[i])**2 for i in range(len(Ts) - 1)) / (len(Ts) - 1)) * 1e12

    out = {
        "name": name,
        "t_end_us": round(t_end_us, 3),
        "ended_locked": ended_locked,
        "ended_gear_lo": ended_gear_lo,
        "t_lock_first_us": round(t_lock_first * 1e6, 4) if t_lock_first else None,
        "t_gear_lo_cont_us": round(t_gear_lo_cont * 1e6, 4) if t_gear_lo_cont else None,
        "sustained_gear_lo_us": round(t_end_us - t_gear_lo_cont * 1e6, 4) if t_gear_lo_cont else 0.0,
        "retriggers_after_lock": retriggers,
        "t_settle_64cyc_0p5pct_us": round(t_set_64_0p5, 4) if t_set_64_0p5 else None,
        "sustained_settle_0p5pct_us": round(t_end_us - t_set_64_0p5, 4) if t_set_64_0p5 else 0.0,
        "t_settle_64cyc_1p0pct_us": round(t_set_64_1p0, 4) if t_set_64_1p0 else None,
        "sustained_settle_1p0pct_us": round(t_end_us - t_set_64_1p0, 4) if t_set_64_1p0 else 0.0,
        "t_settle_32cyc_1p0pct_us": round(t_set_32_1p0, 4) if t_set_32_1p0 else None,
        "settled_window_us": [settled_t0_us, round(t_end_us - 0.02, 2)],
        "n_cycles_settled": len(Ts),
        "f_mean_mhz": round(f_mean, 3),
        "f_err_pct": round(100.0 * (f_mean - F_TARGET) / F_TARGET, 4),
        "vc_avg_V": round(vc_avg, 4),
        "vc_ripple_mVpp": round(vc_rip_mv, 2),
        "sigma_T_ps": round(sig_T_ps, 2),
        "sigma_c2c_ps": round(c2c_ps, 2),
    }

    # 4. If en[7:0] are present (columns 6..13), verify 31-cycle LFSR activation weights after continuous Gear-LO!
    if has_en8 and len(rows[0]) >= 14 and t_gear_lo_cont is not None:
        ens = [[r[6 + k] for r in rows] for k in range(8)]
        # Reference rising edges are at t_ref_rise = 10n + 40n * m;
        # LFSR updates on ref falling edges at 30n + 40n * m -> sample en[7:0] cleanly at ref rising edges (10n + 40n * m)
        # starting at the first ref rising edge >= t_gear_lo_cont + 40 ns!
        t_start = t_gear_lo_cont + 40e-9
        m0 = math.ceil((t_start - 10e-9) / 40e-9)
        seq_active = []
        counts_31 = [0] * 8
        for step in range(31):
            t_samp = (10e-9 + 40e-9 * (m0 + step))
            if t_samp > ts[-1] - 5e-9:
                break
            act = [k for k in range(8) if interp_at(ts, ens[k], t_samp) > vth]
            seq_active.append({"cycle": step + 1, "t_us": round(t_samp * 1e6, 3), "active": act})
            for k in act:
                counts_31[k] += 1
        # Also verify exact cycle-32 wrap-around matches cycle-1!
        t_wrap = (10e-9 + 40e-9 * (m0 + 31))
        wrap_act = [k for k in range(8) if interp_at(ts, ens[k], t_wrap) > vth] if t_wrap <= ts[-1] - 5e-9 else None
        out["lfsr_31cyc_verification"] = {
            "window_us": [round((10e-9 + 40e-9 * m0) * 1e6, 3), round((10e-9 + 40e-9 * (m0 + len(seq_active) - 1)) * 1e6, 3)],
            "n_ref_cycles_sampled": len(seq_active),
            "en_counts_31cyc": counts_31,
            "cycle1_active": seq_active[0]["active"] if seq_active else None,
            "cycle32_active": wrap_act,
            "exact_period31_wrap": (wrap_act == seq_active[0]["active"]) if (wrap_act is not None and seq_active) else None,
            "sequence": [x["active"] for x in seq_active],
        }
    return out

if __name__ == "__main__":
    results = {}
    targets = [
        ("tt_base_3u",   "sim/pll_fracn/results/rev3_pex_base.txt",            1.80, False, 2.00),
        ("tt_fixed8_4p5u","sim/pll_fracn/results/rev3_pex_fixed8.txt",         1.80, False, 4.00),
        ("tt_gear4_4p5u","sim/pll_fracn/results/rev3_pex_gear4_dem_4p5u.txt",  1.80, True,  2.50),
        ("tt_gear8_4p5u","sim/pll_fracn/results/rev3_pex_gear8_dem_4p5u.txt",  1.80, True,  2.90),
        ("ff_gear8_3u",  "sim/pll_fracn/results/rev3_pex_ff_dem.txt",          1.98, False, 2.50),
        ("ff_gear8_5p5u","sim/pll_fracn/results/rev3_pex_ff_dem_5p5u.txt",     1.98, True,  3.80),
        ("ss_gear8_4p5u","sim/pll_fracn/results/rev3_pex_ss_dem.txt",          1.62, False, 4.00),
        ("ss_gear8_6p0u","sim/pll_fracn/results/rev3_pex_ss_dem_6p0u.txt",     1.62, True,  4.40),
    ]
    for nm, path, vdd, has_en8, t0 in targets:
        if os.path.exists(path):
            results[nm] = analyze_run(nm, path, vdd=vdd, has_en8=has_en8, settled_t0_us=t0)
            r = results[nm]
            print(f"\n=== {nm} ({r['t_end_us']} us) ===")
            print(f"  t_lock_first = {r['t_lock_first_us']} us | t_gear_lo_cont = {r['t_gear_lo_cont_us']} us | retriggers = {r['retriggers_after_lock']}")
            print(f"  t_settle (64-cyc 0.5% / 1.0%, 32-cyc 1.0%) = {r['t_settle_64cyc_0p5pct_us']} / {r['t_settle_64cyc_1p0pct_us']} / {r['t_settle_32cyc_1p0pct_us']} us")
            print(f"  Settled [{r['settled_window_us'][0]}-{r['settled_window_us'][1]} us, {r['n_cycles_settled']} cyc]: f={r['f_mean_mhz']} MHz ({r['f_err_pct']:+.3f}%), Vc={r['vc_avg_V']} V, rip={r['vc_ripple_mVpp']} mVpp, sigT={r['sigma_T_ps']} ps, c2c={r['sigma_c2c_ps']} ps")
            if "lfsr_31cyc_verification" in r:
                lv = r["lfsr_31cyc_verification"]
                print(f"  31-cyc LFSR [{lv['window_us'][0]}-{lv['window_us'][1]} us]: counts en[0..7] = {lv['en_counts_31cyc']} | wrap32==cyc1: {lv['exact_period31_wrap']}")
        else:
            print(f"MISSING: {path}")

    out_json = "sim/journal/results/rev3_pex_4p5u_summary.json"
    with open(out_json, "w") as f:
        json.dump(results, f, indent=2)
    print(f"\nSaved {out_json}")
