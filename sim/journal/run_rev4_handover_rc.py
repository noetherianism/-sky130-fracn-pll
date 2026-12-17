#!/usr/bin/env python3
"""
Rev-4 True extresist R+C 32-Step 15-Bit LFSR Handover Verification:
  cp_dem_ctrl_rc (4,601 R + 3,870 C) + top-level en[7:0] RC pi-lines
  + cp_dem_array_rc (1,683 R + 1,610 C) + lpf_gear_rc (86 R + 70 C).
Uses a pre-charge switch (ON for t < 160 ns, OFF for t >= 160 ns) so C1 (37.63 pF),
C2, C3, and active dummy buffer settle cleanly to Vctrl = 0.78 V before handover!
"""
import json, math, os, subprocess

OUT_JSON = "sim/journal/results/rev4_handover_rc.json"
wire_pi = "\n".join(
    f"Cw_{i}a en_c{i} 0 {54.0 + i*1.2:.1f}f\nRw_{i} en_c{i} en{i} {61.0 + i*1.1:.1f}\nCw_{i}b en{i} 0 {54.0 + i*1.2:.1f}f"
    for i in range(8)
)

res = {}
for mode_name, gm_v in [("8to1", 0.0), ("4to1", 1.8)]:
    wf = f"/tmp/rev4_ho_clean_{mode_name}.txt"
    sp = f"""
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" tt
.include "sim/journal/rc_pex/cp_dem_ctrl_rc.spice"
.include "sim/journal/rc_pex/cp_dem_array_rc.spice"
.include "sim/journal/rc_pex/lpf_gear_rc.spice"
.temp 27
.options reltol=1e-3 vntol=1e-7 abstol=1e-12 method=gear
Vdd vdd 0 DC 1.8
Vss vss 0 DC 0
Vup up 0 DC 0
Vdn dn 0 DC 0
Vgh  gear_hi  0 DC 0
Vghb gear_hib 0 DC 1.8
Vgm  gear_mode 0 DC {gm_v}
Vdem dem_en 0 DC 1.8
Vrst rst_b 0 PWL(0 0 185n 0 185.2n 1.8)
Vref ref 0 PULSE(0 1.8 10n 100p 100p 19.9n 40n)

* Pre-charge LPF C1/C2/C3 cleanly to 0.78 V during t < 160 ns, then open (>100 GOhm)
Vpre_src vpre 0 DC 0.78
Vpre_ctl pctl 0 PWL(0 1.8 160n 1.8 160.2n 0)
.model swpre sw(vt=0.9 vh=0.1 ron=10 roff=1e12)
Spre1 vcp   vpre pctl 0 swpre
Spre2 vctrl vpre pctl 0 swpre
Spre3 xlpf.xr1_5.R2.t7 vpre pctl 0 swpre

Xctrl ref rst_b gear_hi gear_mode dem_en en_c0 en_c1 en_c2 en_c3 en_c4 en_c5 en_c6 en_c7 vdd vss cp_dem_ctrl
{wire_pi}
Xarr  up dn en0 en1 en2 en3 en4 en5 en6 en7 vcp vdd vss cp_dem_array
Xlpf  vcp vctrl gear_hi gear_hib vdd vss lpf_gear_3rd

.ic v(vcp)=0.78 v(vctrl)=0.78 v(xlpf.xr1_5.R2.t7)=0.78

.save v(vcp) v(vctrl) v(en0) v(en1) v(en2) v(en3) v(en4) v(en5) v(en6) v(en7)
.control
  set num_threads=3
  set filetype=ascii
  set wr_singlescale
  tran 100p 1.56u uic
  wrdata {wf} v(vcp) v(vctrl) v(en0) v(en1) v(en2) v(en3) v(en4) v(en5) v(en6) v(en7)
  quit
.endc
.end
"""
    open(f"/tmp/tb_rev4_ho_{mode_name}.spice","w").write(sp)
    subprocess.run(["ngspice","-b",f"/tmp/tb_rev4_ho_{mode_name}.spice"], check=True, capture_output=True)
    rows = [list(map(float, l.split())) for l in open(wf) if len(l.split()) >= 11]
    # rst_b rises at 185 ns; first LFSR falling edge after reset is t = 190 ns (k=0), then every 40 ns up to k=31 (1430 ns)!
    # Wait: pre-charge switch opened at 160 ns; measure baseline drift during 170..189 ns to verify C1 settled!
    r170 = min(rows, key=lambda x: abs(x[0] - 170e-9))
    r189 = min(rows, key=lambda x: abs(x[0] - 189e-9))
    drift_uv = abs(r189[2] - r170[2]) * 1e6
    pk_vcp, pk_vc, res_vc = [], [], []
    slices_seen = set()
    # Record reset slice state right before first LFSR edge (t = 180 ns) plus 32 consecutive LFSR steps
    r_rst = min(rows, key=lambda x: abs(x[0] - 180e-9))
    hw_seq = [[b for b in range(8) if r_rst[3+b] > 0.9]]
    for k in range(32):
        t_ev = 190e-9 + k * 40e-9
        r_pre = min(rows, key=lambda x: abs(x[0] - (t_ev - 1e-9)))
        vcp0, vc0 = r_pre[1], r_pre[2]
        win = [r for r in rows if t_ev <= r[0] <= t_ev + 19.5e-9]
        if not win: continue
        pk_vcp.append(max(abs(r[1] - vcp0) for r in win) * 1e6)
        pk_vc.append(max(abs(r[2] - vc0) for r in win) * 1e6)
        res_vc.append(abs(win[-1][2] - vc0) * 1e6)
        act_k = [b for b in range(8) if win[-1][3+b] > 0.9]
        hw_seq.append(act_k)
        for b in act_k:
            slices_seen.add(b)
    res[mode_name] = {
        "n_steps": len(pk_vc),
        "pre_drift_uv": round(drift_uv, 2),
        "slices_visited": sorted(slices_seen),
        "max_vcp_glitch_uv": round(max(pk_vcp), 2),
        "max_vctrl_glitch_uv": round(max(pk_vc), 2),
        "max_vctrl_residual_uv": round(max(res_vc), 2),
        "median_vctrl_residual_uv": round(sorted(res_vc)[len(res_vc)//2], 2),
        "hw_reset_and_32_steps": hw_seq,
    }
    print(f"HANDOVER_RC [{mode_name}] ({len(pk_vc)} steps, pre_drift={drift_uv:.1f} uV, slices={sorted(slices_seen)}): max_vcp={max(pk_vcp):.1f} uV, max_vctrl={max(pk_vc):.1f} uV, max_resid={max(res_vc):.1f} uV (med={sorted(res_vc)[len(res_vc)//2]:.1f} uV)", flush=True)

json.dump(res, open(OUT_JSON, "w"), indent=2)
print(f"Saved -> {OUT_JSON}")
