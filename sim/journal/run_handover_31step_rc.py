#!/usr/bin/env python3
"""
Step 2: Full 31-Step LFSR Handover Glitch Verification (Block-Level Full-R+C PEX)
Connects cp_dem_ctrl_rc + cp_dem_array_rc + lpf_gear_rc (TT, 27C, 1.80V).
Runs full 31-step LFSR sequence in both 8:1 (gear_mode=0) and 4:1 (gear_mode=1) modes,
plus matched static (dem_en=0) baselines to separate switching handover glitches from
steady-state PFD/CP DC offset.
Measures per-transition peak handover glitch on vcp and vctrl and residual disturbance
just before the next PFD pulse (19.5 ns after falling edge of ref).
"""
import concurrent.futures
import json
import os
import subprocess

OUT_DIR = "sim/journal/results"
os.makedirs(OUT_DIR, exist_ok=True)

def build_spice(mode_name, gear_mode_v, dem_en_v, out_txt):
    # 34 reference cycles (Tref = 40 ns -> 1.40 us total)
    # ref rises at 10, 50, 90, ... ns; falls at 30, 70, 110, ... ns
    # rst_b releases at 20 ns so first LFSR clock edge is falling edge at 30 ns (or rising? we log en[7:0] to verify!)
    return f"""
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" tt
.include "sim/journal/rc_pex/cp_dem_ctrl_rc.spice"
.include "sim/journal/rc_pex/cp_dem_array_rc.spice"
.include "sim/journal/rc_pex/lpf_gear_rc.spice"
.temp 27
.options reltol=2e-3 vntol=2e-6 abstol=1e-11

Vavdd avdd 0 DC 1.8
Vdvdd dvdd 0 DC 1.8
Vavss avss 0 DC 0
Vdvss dvss 0 DC 0

Vref   ref   0 PULSE(0 1.8 10n 80p 80p 19.92n 40n)
Vrst   rst_b 0 PWL(0 0 18n 0 18.2n 1.8)
Vgh    gh    0 DC 0
Vghb   ghb   0 DC 1.8
Vgmode gmode 0 DC {gear_mode_v}
Vdemen demen 0 DC {dem_en_v}

* Balanced 260 ps PFD reset pulses coincident with ref rising edges (10n, 50n, 90n, ...)
Vup up 0 PULSE(0 1.8 50n 60p 60p 260p 40n)
Vdn dn 0 PULSE(0 1.8 50n 60p 60p 260p 40n)

Xctrl ref rst_b gh gmode demen en0 en1 en2 en3 en4 en5 en6 en7 dvdd dvss cp_dem_ctrl
Xcp   up dn en0 en1 en2 en3 en4 en5 en6 en7 vcp avdd avss cp_dem_array
Xlpf  vcp vctrl gh ghb avdd avss lpf_gear_3rd

.ic v(vcp)=0.744 v(vctrl)=0.744 v(xlpf.xr1_5/R2)=0.744
.save v(vcp) v(vctrl) v(en0) v(en1) v(en2) v(en3) v(en4) v(en5) v(en6) v(en7) v(ref)

.control
  set num_threads=1
  set filetype=ascii
  set wr_singlescale
  tran 100p 1.40u uic
  wrdata {out_txt} v(vcp) v(vctrl) v(en0) v(en1) v(en2) v(en3) v(en4) v(en5) v(en6) v(en7)
  quit
.endc
.end
"""

def run_sim(mode_name, gear_mode_v, dem_en_v):
    out_txt = f"/tmp/ho31_{mode_name}.txt"
    sp_path = f"/tmp/ho31_{mode_name}.spice"
    with open(sp_path, "w") as f:
        f.write(build_spice(mode_name, gear_mode_v, dem_en_v, out_txt))
    r = subprocess.run(["ngspice", "-b", sp_path], capture_output=True, text=True)
    os.remove(sp_path)
    if r.returncode != 0:
        raise RuntimeError(f"ngspice failed for {mode_name}:\n{r.stderr}\n{r.stdout[-500:]}")
    return out_txt

def load_wave(path):
    ts, vcp, vctrl, ens = [], [], [], [[] for _ in range(8)]
    with open(path) as f:
        for line in f:
            p = line.split()
            if len(p) >= 11:
                try:
                    ts.append(float(p[0]))
                    vcp.append(float(p[1]))
                    vctrl.append(float(p[2]))
                    for k in range(8):
                        ens[k].append(float(p[3 + k]))
                except ValueError:
                    pass
    return ts, vcp, vctrl, ens

def interp_at(ts, ys, tq):
    # Binary search
    lo, hi = 0, len(ts) - 1
    if tq <= ts[0]: return ys[0]
    if tq >= ts[-1]: return ys[-1]
    while hi - lo > 1:
        mid = (lo + hi) // 2
        if ts[mid] <= tq: lo = mid
        else: hi = mid
    frac = (tq - ts[lo]) / (ts[hi] - ts[lo])
    return ys[lo] + frac * (ys[hi] - ys[lo])

def analyze_mode(mode_label, dem_path, stat_path):
    ts_d, vcp_d, vc_d, ens_d = load_wave(dem_path)
    ts_s, vcp_s, vc_s, _     = load_wave(stat_path)

    # Falling edges of ref occur at 30n, 70n, 110n, ..., 1350n (34 edges)
    # Wait: verify transitions happen around 70n, 110n, ... (31 full steps: k=0..30 -> t_fall = 70n + 40n*k -> 70n..1270n)
    # Let's inspect states right before and 5 ns after each falling edge from 70n to 1270n (31 steps!)
    steps = []
    slice_counts = [0] * 8

    for k in range(31):
        t_edge = (70.0 + 40.0 * k) * 1e-9
        # Active slices before (t_edge - 1 ns) and after (t_edge + 5 ns)
        en_pre  = [i for i in range(8) if interp_at(ts_d, ens_d[i], t_edge - 1.0e-9) > 0.9]
        en_post = [i for i in range(8) if interp_at(ts_d, ens_d[i], t_edge + 5.0e-9) > 0.9]
        for s in en_post:
            slice_counts[s] += 1

        # Pre-handover values (t_edge - 0.5 ns)
        vcp_pre_d = interp_at(ts_d, vcp_d, t_edge - 0.5e-9)
        vc_pre_d  = interp_at(ts_d, vc_d,  t_edge - 0.5e-9)
        vcp_pre_s = interp_at(ts_s, vcp_s, t_edge - 0.5e-9)
        vc_pre_s  = interp_at(ts_s, vc_s,  t_edge - 0.5e-9)

        # Differential waveform delta(t) = (v_dem(t) - v_dem(t_pre)) - (v_stat(t) - v_stat(t_pre))
        # Evaluate across [t_edge - 0.1 ns, t_edge + 19.5 ns]
        t_win_start = t_edge - 0.1e-9
        t_win_peak_end = t_edge + 6.0e-9
        t_res = t_edge + 19.5e-9  # 0.5 ns before next PFD pulse at t_edge + 20 ns

        # Sample points in dem trace inside [t_win_start, t_win_peak_end]
        pk_vcp_abs = 0.0
        pk_vc_abs  = 0.0
        pk_vcp_diff = 0.0
        pk_vc_diff  = 0.0
        # Find start index by binary search
        lo, hi = 0, len(ts_d) - 1
        while hi - lo > 1:
            mid = (lo + hi) // 2
            if ts_d[mid] < t_win_start: lo = mid
            else: hi = mid
        idx = lo
        while idx < len(ts_d) and ts_d[idx] <= t_win_peak_end:
            t_cur = ts_d[idx]
            dvcp_d = vcp_d[idx] - vcp_pre_d
            dvc_d  = vc_d[idx]  - vc_pre_d
            dvcp_s = interp_at(ts_s, vcp_s, t_cur) - vcp_pre_s
            dvc_s  = interp_at(ts_s, vc_s,  t_cur) - vc_pre_s
            if abs(dvcp_d) > pk_vcp_abs: pk_vcp_abs = abs(dvcp_d)
            if abs(dvc_d)  > pk_vc_abs:  pk_vc_abs  = abs(dvc_d)
            if abs(dvcp_d - dvcp_s) > pk_vcp_diff: pk_vcp_diff = abs(dvcp_d - dvcp_s)
            if abs(dvc_d  - dvc_s)  > pk_vc_diff:  pk_vc_diff  = abs(dvc_d  - dvc_s)
            idx += 1

        # Residual right before next PFD pulse (t_edge + 19.5 ns)
        res_vcp_d = interp_at(ts_d, vcp_d, t_res) - vcp_pre_d
        res_vc_d  = interp_at(ts_d, vc_d,  t_res) - vc_pre_d
        res_vcp_s = interp_at(ts_s, vcp_s, t_res) - vcp_pre_s
        res_vc_s  = interp_at(ts_s, vc_s,  t_res) - vc_pre_s

        # Also measure inter-line skew on transitioning en lines (50% crossing time difference)
        fall_times, rise_times = [], []
        for s in set(en_pre) - set(en_post):
            # find 0.9V falling crossing in [t_edge, t_edge + 5ns]
            ii = lo
            while ii < len(ts_d) - 1 and ts_d[ii] <= t_edge + 5e-9:
                if ens_d[s][ii] >= 0.9 > ens_d[s][ii+1]:
                    tf = ts_d[ii] + (0.9 - ens_d[s][ii]) / (ens_d[s][ii+1] - ens_d[s][ii]) * (ts_d[ii+1] - ts_d[ii])
                    fall_times.append((s, (tf - t_edge) * 1e12))
                    break
                ii += 1
        for s in set(en_post) - set(en_pre):
            ii = lo
            while ii < len(ts_d) - 1 and ts_d[ii] <= t_edge + 5e-9:
                if ens_d[s][ii] <= 0.9 < ens_d[s][ii+1]:
                    tr = ts_d[ii] + (0.9 - ens_d[s][ii]) / (ens_d[s][ii+1] - ens_d[s][ii]) * (ts_d[ii+1] - ts_d[ii])
                    rise_times.append((s, (tr - t_edge) * 1e12))
                    break
                ii += 1

        steps.append({
            "step": k + 1,
            "t_edge_ns": round(t_edge * 1e9, 1),
            "en_pre": en_pre,
            "en_post": en_post,
            "pk_vcp_diff_mV": round(pk_vcp_diff * 1e3, 4),
            "pk_vctrl_diff_uV": round(pk_vc_diff * 1e6, 2),
            "res_vcp_diff_uV": round(abs(res_vcp_d - res_vcp_s) * 1e6, 2),
            "res_vctrl_diff_uV": round(abs(res_vc_d - res_vc_s) * 1e6, 2),
            "pk_vcp_raw_mV": round(pk_vcp_abs * 1e3, 4),
            "pk_vctrl_raw_uV": round(pk_vc_abs * 1e6, 2),
            "fall_delays_ps": fall_times,
            "rise_delays_ps": rise_times,
        })

    worst_vcp  = max(steps, key=lambda x: x["pk_vcp_diff_mV"])
    worst_vc   = max(steps, key=lambda x: x["pk_vctrl_diff_uV"])
    worst_rvcp = max(steps, key=lambda x: x["res_vcp_diff_uV"])
    worst_rvc  = max(steps, key=lambda x: x["res_vctrl_diff_uV"])

    # Compute mean & max skew between rising and falling en edges across transitions
    skews_ps = []
    for st in steps:
        if st["fall_delays_ps"] and st["rise_delays_ps"]:
            for _, tf in st["fall_delays_ps"]:
                for _, tr in st["rise_delays_ps"]:
                    skews_ps.append(tr - tf)

    summary = {
        "mode": mode_label,
        "slice_counts_31steps": slice_counts,
        "max_pk_vcp_diff_mV": worst_vcp["pk_vcp_diff_mV"],
        "max_pk_vcp_transition": f"{worst_vcp['en_pre']}->{worst_vcp['en_post']} (step {worst_vcp['step']})",
        "mean_pk_vcp_diff_mV": round(sum(x["pk_vcp_diff_mV"] for x in steps) / len(steps), 4),
        "max_pk_vctrl_diff_uV": worst_vc["pk_vctrl_diff_uV"],
        "max_pk_vctrl_transition": f"{worst_vc['en_pre']}->{worst_vc['en_post']} (step {worst_vc['step']})",
        "mean_pk_vctrl_diff_uV": round(sum(x["pk_vctrl_diff_uV"] for x in steps) / len(steps), 2),
        "max_res_vcp_diff_uV": worst_rvcp["res_vcp_diff_uV"],
        "max_res_vctrl_diff_uV": worst_rvc["res_vctrl_diff_uV"],
        "mean_res_vctrl_diff_uV": round(sum(x["res_vctrl_diff_uV"] for x in steps) / len(steps), 2),
        "rise_minus_fall_skew_ps_min_max": [round(min(skews_ps), 1), round(max(skews_ps), 1)] if skews_ps else None,
        "steps": steps,
    }
    print(f"\n=== 31-Step Full-R+C Handover ({mode_label}) ===")
    print(f"  Slice counts (31 steps): {slice_counts}")
    print(f"  Peak vcp   diff: max = {summary['max_pk_vcp_diff_mV']:.3f} mV ({summary['max_pk_vcp_transition']}), mean = {summary['mean_pk_vcp_diff_mV']:.3f} mV")
    print(f"  Peak vctrl diff: max = {summary['max_pk_vctrl_diff_uV']:.1f} uV ({summary['max_pk_vctrl_transition']}), mean = {summary['mean_pk_vctrl_diff_uV']:.1f} uV")
    print(f"  Residual @ next PFD (-0.5ns): max vcp = {summary['max_res_vcp_diff_uV']:.1f} uV, max vctrl = {summary['max_res_vctrl_diff_uV']:.1f} uV (mean {summary['mean_res_vctrl_diff_uV']:.1f} uV)")
    print(f"  en rise-minus-fall skew (ps): {summary['rise_minus_fall_skew_ps_min_max']}")
    return summary

if __name__ == "__main__":
    print("Running 4 simulations in parallel (8:1 DEM, 8:1 static, 4:1 DEM, 4:1 static)...", flush=True)
    jobs = [
        ("8to1_dem",  0.0, 1.8),
        ("8to1_stat", 0.0, 0.0),
        ("4to1_dem",  1.8, 1.8),
        ("4to1_stat", 1.8, 0.0),
    ]
    paths = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:
        futs = {ex.submit(run_sim, nm, gm, de): nm for nm, gm, de in jobs}
        for fut in concurrent.futures.as_completed(futs):
            nm = futs[fut]
            paths[nm] = fut.result()
            print(f"  Completed {nm}", flush=True)
    p_8d, p_8s, p_4d, p_4s = paths["8to1_dem"], paths["8to1_stat"], paths["4to1_dem"], paths["4to1_stat"]

    res = {
        "8to1": analyze_mode("8:1", p_8d, p_8s),
        "4to1": analyze_mode("4:1", p_4d, p_4s),
    }
    for fn in (p_8d, p_8s, p_4d, p_4s):
        if os.path.exists(fn):
            os.remove(fn)

    out_json = f"{OUT_DIR}/handover_31step_rc.json"
    with open(out_json, "w") as f:
        json.dump(res, f, indent=2)
    print(f"\nSaved {out_json}")
