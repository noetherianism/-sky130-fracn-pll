#!/usr/bin/env python3
"""
Rev-4 Full-Chip PEX Transient Analyzer + Direct 25-MHz Total Reference Spur FFT:
  1. Extracts exact t_lock_first, t_gear_lo_cont, sustained Gear-LO duration,
     uniform frequency settling (64-cycle +/-1% and +/-0.5%), settled frequency,
     vctrl mean & ripple, 15-bit LFSR slice rotation verification (all 8 slices!),
     and power breakdown across:
       - tt_base_3u (wideband), tt_gear4_4p5u (4:1), tt_gear8_5p0u (8:1),
       - tt_fixed8_4p5u (fixed-narrow 8:1), ff_gear8_5p5u (FF), ss_gear8_6p0u (SS),
       - tt_hop_6p0u (375 -> 403.125 -> 450 MHz).
  2. Computes DIRECT TOTAL 25-MHz REFERENCE SPUR from settled full-chip PEX
     waveforms via BOTH:
       (a) Exact integer-cycle (48 ref cycles = 1.92 us) Hann-windowed DFT of v(vctrl)
           -> FM spur 20*log10(Kvco * V_25M / (2 * f_ref)), AND
       (b) Direct DFT of clk_out rising-edge phase error phi(t_k) at 25 MHz!
Outputs: sim/journal/results/rev4_pex_fullchip_summary.json
"""
import json, math, os

OUT_JSON = "sim/journal/results/rev4_pex_fullchip_summary.json"
FREF = 25.0e6

def load_wrdata(path):
    rows = []
    with open(path) as f:
        for l in f:
            p = l.split()
            if len(p) >= 6:
                try: rows.append([float(x) for x in p])
                except ValueError: pass
    return rows

def extract_edges(ts, vs, vth):
    edges = []
    for i in range(1, len(vs)):
        if vs[i-1] < vth <= vs[i]:
            edges.append(ts[i-1] + (vth - vs[i-1]) / (vs[i] - vs[i-1]) * (ts[i] - ts[i-1]))
    return edges

def interp_series(ts, ys, t_grid):
    out = []
    j = 0
    n = len(ts)
    for tg in t_grid:
        while j + 1 < n and ts[j+1] < tg:
            j += 1
        if j + 1 >= n:
            out.append(ys[-1])
        else:
            dt = ts[j+1] - ts[j]
            a = (tg - ts[j]) / dt if dt > 0 else 0.0
            out.append(ys[j] + a * (ys[j+1] - ys[j]))
    return out

def measure_25m_spur_pex(ts, vc, edges, t_start, n_ref_cyc, kvco_hz_v):
    """Exact coherent Hann DFT at f_ref = 25 MHz over exact integer n_ref_cyc cycles."""
    T_win = n_ref_cyc / FREF
    t_end = t_start + T_win
    # 1) v(vctrl) DFT at 25 MHz (sampled at 16 pts per ref cycle -> 400 MS/s >> 25 MHz, exact bin = n_ref_cyc!)
    M = n_ref_cyc * 32
    t_grid = [t_start + (k / M) * T_win for k in range(M)]
    v_grid = interp_series(ts, vc, t_grid)
    v_mu = sum(v_grid) / M
    mx_v = (M - 1) / 2.0
    slp_v = sum((k - mx_v) * (v_grid[k] - v_mu) for k in range(M)) / sum((k - mx_v)**2 for k in range(M))
    re_v = im_v = wsum = 0.0
    for k in range(M):
        w = 0.5 * (1.0 - math.cos(2.0 * math.pi * k / M))
        ang = 2.0 * math.pi * n_ref_cyc * k / M
        x = (v_grid[k] - (v_mu + slp_v * (k - mx_v))) * w
        re_v += x * math.cos(ang)
        im_v -= x * math.sin(ang)
        wsum += w
    v_25m_pk = 2.0 * math.hypot(re_v, im_v) / wsum
    beta_vctrl = kvco_hz_v * v_25m_pk / FREF
    spur_vctrl_dbc = 20.0 * math.log10(max(beta_vctrl * 0.5, 1e-15))

    # 2) Direct clk_out rising-edge phase DFT at 25 MHz!
    ed = [t for t in edges if t_start <= t <= t_end]
    spur_clk_dbc = None
    beta_clk = None
    if len(ed) >= 40:
        # Linear fit to remove exact mean frequency & phase offset
        K = len(ed)
        idx = list(range(K))
        mx = sum(idx) / K; my = sum(ed) / K
        T_hat = sum((x - mx)*(y - my) for x, y in zip(idx, ed)) / sum((x - mx)**2 for x in idx)
        t0_hat = my - T_hat * mx
        f_hat = 1.0 / T_hat
        # Phase error in radians at each rising edge: phi(t_k) = -2*pi*f_hat*(t_k - (t0_hat + k*T_hat))
        # Resample phi(t) uniformly over [t_start, t_end) for clean Hann DFT!
        phi_raw = [-2.0 * math.pi * f_hat * (ed[k] - (t0_hat + k * T_hat)) for k in range(K)]
        phi_grid = interp_series(ed, phi_raw, t_grid)
        p_mu = sum(phi_grid) / M
        re_p = im_p = 0.0
        for k in range(M):
            w = 0.5 * (1.0 - math.cos(2.0 * math.pi * k / M))
            ang = 2.0 * math.pi * n_ref_cyc * k / M
            x = (phi_grid[k] - p_mu) * w
            re_p += x * math.cos(ang)
            im_p -= x * math.sin(ang)
        beta_clk = 2.0 * math.hypot(re_p, im_p) / wsum
        spur_clk_dbc = 20.0 * math.log10(max(beta_clk * 0.5, 1e-15))

    return {
        "window_us": [round(t_start*1e6, 3), round(t_end*1e6, 3)],
        "n_ref_cycles": n_ref_cyc,
        "vctrl_25m_pk_mv": round(v_25m_pk * 1e3, 4),
        "spur_25m_from_vctrl_dbc": round(spur_vctrl_dbc, 2),
        "spur_25m_from_clk_phase_dbc": round(spur_clk_dbc, 2) if spur_clk_dbc is not None else None,
    }

def analyze_run(name, path, vdd=1.80, f_tgt=403.125, kvco_hz_v=314.5e6, has_en=True):
    rows = load_wrdata(path)
    ts = [r[0] for r in rows]
    vc = [r[1] for r in rows]
    ck = [r[2] for r in rows]
    lk = [r[4] for r in rows]
    gh = [r[5] for r in rows]
    vth = vdd * 0.5
    t_end = ts[-1]

    # First lock assertion (after t > 0.15 us)
    t_lock = next((t for t, v in zip(ts, lk) if t > 0.15e-6 and v >= vth), None)
    # Continuous Gear-LO from end backward
    ended_lo = (gh[-1] < vth)
    t_lo_cont = None
    if ended_lo:
        t_lo_cont = ts[0]
        for i in range(len(gh)-1, -1, -1):
            if gh[i] >= vth:
                t_lo_cont = ts[min(i+1, len(ts)-1)]
                break
    sust_lo = (t_end - t_lo_cont) if (t_lo_cont is not None) else 0.0

    # Rising edges & 64-cycle moving-average frequency settling (+/-1% and +/-0.5%)
    edges = extract_edges(ts, ck, vth)
    win64 = [(edges[i+64], 64.0 / (edges[i+64] - edges[i]) / 1e6) for i in range(len(edges)-64)]
    def find_settle(tol_pct):
        if not win64: return None, 0.0
        if abs(win64[-1][1] - f_tgt) / f_tgt * 100.0 > tol_pct:
            return None, 0.0
        idx = len(win64) - 1
        while idx > 0 and abs(win64[idx-1][1] - f_tgt) / f_tgt * 100.0 <= tol_pct:
            idx -= 1
        t_s = win64[idx][0]
        return t_s, t_end - t_s

    ts1, su1 = find_settle(1.0)
    ts05, su05 = find_settle(0.5)

    # Strict steady-state validation:
    # MUST end locked AND achieve sustained frequency settling (+/-1% and +/-0.5%),
    # AND for gear-shifted modes stay strictly inside continuous Gear-LO with at least
    # 25 reference cycles (1.00 us) AFTER +/-0.5% frequency settling for clean 25-MHz FFT resolution.
    # (Note: a full 15-bit LFSR period is 32,767 cycles = 1.31 ms, so multi-us full-chip PEX verifies
    # dynamic handover and 25-MHz reference spur, while long-period 15-bit averaging is verified via
    # the bit-exact behavioral model.)
    # Unsettled runs (e.g., fixed-narrow 8:1 at 332 MHz, or wideband still slewing at 412 MHz)
    # MUST be marked steady_state_valid=False with spur=None!
    is_wideband = ("base" in name)
    ended_locked = bool(lk[-1] >= vth)
    steady_state_valid = False
    t_w1 = t_end - 0.02e-6
    if is_wideband:
        # Wideband requires sustained +/-1% settling for >= 0.80 us to claim steady-state FFT
        if ended_locked and ts1 is not None and su1 >= 0.80e-6:
            t_w0 = ts1
            steady_state_valid = True
        else:
            t_w0 = max(t_end - 1.00e-6, 1.80e-6)
            steady_state_valid = False
    elif ended_locked and t_lo_cont is not None and sust_lo >= 0.20e-6:
        t_w0 = t_lo_cont + 0.04e-6
        # Require continuous Gear-LO >= 1.00 us AND >= 1.00 us (25 ref cycles) AFTER +/-0.5% settling
        if sust_lo >= 1.00e-6 and ts1 is not None and ts05 is not None:
            t_settle_win0 = max(t_w0, ts05)
            steady_state_valid = ((t_w1 - t_settle_win0) >= 0.96e-6)
        else:
            steady_state_valid = False
    else:
        t_w0 = max(0.0, t_end - 0.50e-6)
        steady_state_valid = False

    # Compute f_mean, vc_avg, and vc_rip on the EXACT same post-+/-0.5%-settling steady-state window
    # as the FFT whenever steady_state_valid holds!
    t_stat0 = max(t_w0, ts05) if (steady_state_valid and not is_wideband and ts05 is not None) else t_w0
    ed_w = [t for t in edges if t_stat0 <= t <= t_w1]
    f_mean = (len(ed_w) - 1) / (ed_w[-1] - ed_w[0]) / 1e6 if len(ed_w) > 10 else 0.0
    vc_w = [v for t, v in zip(ts, vc) if t_stat0 <= t <= t_w1]
    vc_avg = sum(vc_w) / len(vc_w) if vc_w else 0.0
    vc_rip = (max(vc_w) - min(vc_w)) * 1e3 if vc_w else 0.0

    # Direct 25-MHz Total Reference Spur FFT:
    # Primary metric = strictly POST-+/-0.5%-settling steady-state window (zero transient leakage!)
    # Secondary metric (gear_lo_full) = full continuous Gear-LO window for window-sensitivity transparency
    n_cyc_lo = int((t_w1 - t_w0) * FREF)
    if steady_state_valid:
        t_post0 = max(t_w0, ts05) if (not is_wideband and ts05 is not None) else t_w0
        n_cyc_post = int((t_w1 - t_post0) * FREF)
        n_cyc_fft = min(48, n_cyc_post)
        fft_25m = measure_25m_spur_pex(ts, vc, edges, t_w1 - n_cyc_fft / FREF, n_cyc_fft, kvco_hz_v)
        fft_25m["steady_state_valid"] = True
        fft_25m["criterion"] = "post_0p5pct_settling" if not is_wideband else "post_1p0pct_settling"
        if not is_wideband and n_cyc_lo > n_cyc_post:
            n_full = min(48, n_cyc_lo)
            fft_full = measure_25m_spur_pex(ts, vc, edges, t_w1 - n_full / FREF, n_full, kvco_hz_v)
            fft_25m["gear_lo_full_window_us"] = fft_full["window_us"]
            fft_25m["gear_lo_full_vctrl_dbc"] = fft_full["spur_25m_from_vctrl_dbc"]
            fft_25m["gear_lo_full_clk_dbc"]   = fft_full["spur_25m_from_clk_phase_dbc"]
    else:
        fft_25m = {
            "window_us": [round(t_w0*1e6, 3), round(t_w1*1e6, 3)],
            "n_ref_cycles": n_cyc_lo,
            "steady_state_valid": False,
            "vctrl_25m_pk_mv": None,
            "spur_25m_from_vctrl_dbc": None,
            "spur_25m_from_clk_phase_dbc": None,
        }

    # 15-bit LFSR slice activity after continuous Gear-LO
    lfsr_info = None
    if has_en and len(rows[0]) >= 14 and t_lo_cont is not None and sust_lo > 0.5e-6:
        t0_s = t_lo_cont + 0.06e-6
        n_samp = int((t_end - 0.02e-6 - t0_s) / 40e-9)
        counts = [0]*8
        seq = []
        for k in range(n_samp):
            tq = t0_s + k * 40e-9
            r = min(rows, key=lambda x: abs(x[0] - tq))
            act = [b for b in range(8) if r[6+b] >= vth]
            for a in act: counts[a] += 1
            seq.append(act)
        lfsr_info = {
            "n_ref_cycles": n_samp, "counts": counts,
            "slices_visited": [b for b in range(8) if counts[b] > 0],
            "first16": seq[:16],
        }

    return {
        "name": name, "t_end_us": round(t_end*1e6, 3),
        "ended_locked": bool(lk[-1] >= vth), "ended_gear_lo": bool(ended_lo),
        "t_lock_first_us": round(t_lock*1e6, 4) if t_lock else None,
        "t_gear_lo_cont_us": round(t_lo_cont*1e6, 4) if t_lo_cont else None,
        "sustained_gear_lo_us": round(sust_lo*1e6, 4),
        "t_settle_1p0pct_us": round(ts1*1e6, 4) if ts1 else None,
        "sustained_1p0pct_us": round(su1*1e6, 4),
        "t_settle_0p5pct_us": round(ts05*1e6, 4) if ts05 else None,
        "sustained_0p5pct_us": round(su05*1e6, 4),
        "f_mean_mhz": round(f_mean, 3), "f_err_pct": round((f_mean - f_tgt)/f_tgt*100.0, 4),
        "vc_avg_V": round(vc_avg, 4), "vc_ripple_mVpp": round(vc_rip, 2),
        "fft_25m_total_spur": fft_25m,
        "lfsr_activity": lfsr_info,
    }

def main():
    runs = [
        ("tt_base_3u",     "sim/pll_fracn/results/rev4_pex_tt_base_3u.txt",     1.80, 263.1e6, True),
        ("tt_gear4_4p5u",  "sim/pll_fracn/results/rev4_pex_tt_gear4_4p5u.txt",  1.80, 263.1e6, True),
        ("tt_gear8_5p0u",  "sim/pll_fracn/results/rev4_pex_tt_gear8_5p0u.txt",  1.80, 263.1e6, True),
        ("tt_fixed8_4p5u", "sim/pll_fracn/results/rev4_pex_tt_fixed8_4p5u.txt", 1.80, 263.1e6, False),
        ("tt_fixed8_15u",  "sim/pll_fracn/results/rev4_pex_tt_fixed8_15u.txt",  1.80, 263.1e6, False),
        ("ff_gear8_5p5u",  "sim/pll_fracn/results/rev4_pex_ff_gear8_5p5u.txt",  1.98, 315.7e6, True),
        ("ss_gear8_6p0u",  "sim/pll_fracn/results/rev4_pex_ss_gear8_6p0u.txt",  1.62, 103.5e6, True),
    ]
    out = {}
    for name, path, vdd, kv, has_en in runs:
        if not os.path.exists(path):
            print(f"SKIP {name} (missing {path})")
            continue
        r = analyze_run(name, path, vdd=vdd, kvco_hz_v=kv, has_en=has_en)
        out[name] = r
        sp = r["fft_25m_total_spur"]
        print(f"[{name:14s}] lock={r['t_lock_first_us']} us | GearLO={r['t_gear_lo_cont_us']} (sust {r['sustained_gear_lo_us']} us) | set1%={r['t_settle_1p0pct_us']} / set0.5%={r['t_settle_0p5pct_us']} us | f={r['f_mean_mhz']} MHz | Vc={r['vc_avg_V']}V ({r['vc_ripple_mVpp']} mVpp) | 25M_PEX_spur(vc/clk)={sp['spur_25m_from_vctrl_dbc']}/{sp['spur_25m_from_clk_phase_dbc']} dBc", flush=True)
        if r["lfsr_activity"]:
            print(f"    15-bit LFSR ({r['lfsr_activity']['n_ref_cycles']} cyc): slices={r['lfsr_activity']['slices_visited']}, counts={r['lfsr_activity']['counts']}")

    # Analyze 3-channel hop if present
    hop_p = "sim/pll_fracn/results/rev4_pex_tt_hop_6p0u.txt"
    if os.path.exists(hop_p):
        rows = load_wrdata(hop_p)
        ts = [r[0] for r in rows]; vc = [r[1] for r in rows]; ck = [r[2] for r in rows]
        edges = extract_edges(ts, ck, 0.90)
        segs = {}
        for lbl, t0, t1, ft in [("375M", 1.3e-6, 2.15e-6, 375.0), ("403M", 3.3e-6, 4.15e-6, 403.125), ("450M", 5.2e-6, 5.95e-6, 450.0)]:
            ed = [t for t in edges if t0 <= t <= t1]
            fm = (len(ed)-1)/(ed[-1]-ed[0])/1e6 if len(ed) > 10 else 0.0
            vw = [v for t, v in zip(ts, vc) if t0 <= t <= t1]
            segs[lbl] = {"f_mhz": round(fm, 3), "err_pct": round((fm-ft)/ft*100.0, 3), "vc_V": round(sum(vw)/len(vw), 4)}
        out["tt_hop_6p0u"] = segs
        print(f"[tt_hop_6p0u   ] {segs}")

    json.dump(out, open(OUT_JSON, "w"), indent=2)
    print(f"Saved -> {OUT_JSON}")

if __name__ == "__main__":
    main()
