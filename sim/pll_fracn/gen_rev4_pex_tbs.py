#!/usr/bin/env python3
"""
Generate all Rev-4 Full-Chip PEX Closed-Loop Transient Testbenches
(layout/pll_fracn/pll_fracn_top_pex_sim.spice — 3,844 FETs, 5,837 net caps):
  1. tb_rev4_tt_base.spice   : TT wideband 2nd-order (cb=3, 3.0 us)
  2. tb_rev4_tt_gear4.spice  : TT auto 4:1 + 15-bit LFSR-DEM (cb=3, 4.5 us)
  3. tb_rev4_tt_gear8.spice  : TT auto 8:1 + 15-bit LFSR-DEM (cb=3, 5.0 us -> FFT 25MHz spur!)
  4. tb_rev4_tt_fixed8.spice : TT contention-free fixed-narrow 8:1 (cb=3, 4.5 us; generated via gen_fixedlo_pex.py)
  5. tb_rev4_tt_hop.spice    : TT 3-channel hop 375->403.125->450 MHz (cb=3, 6.0 us)
  6. tb_rev4_ff_gear8.spice  : FF (-40C, 1.98V) auto 8:1 + 15-bit LFSR-DEM (cb=3, 5.0 us)
  7. tb_rev4_ss_gear8.spice  : SS (+85C, 1.62V) auto 8:1 + 15-bit LFSR-DEM (cb=6, 5.5 us)
Note: Top-level C+CC PEX omits rail resistance vs. block extresist R+C, shifting optimal
coarse code by +1 step (cb=3 in TT/FF, cb=6 in SS) to lock 403.125 MHz near Vctrl=0.87-0.92V.
"""
import os

os.makedirs("sim/pll_fracn/results", exist_ok=True)

def make_tb(fname, title, corner, temp, vdd, cb, t_stop_us, v_ic,
            gear_auto=1, gear_mode=0, dem_en=1, dsm_en=1, out_txt="", hop=False, t_meas_start=None):
    b0 = vdd if (cb & 1) else 0.0
    b1 = vdd if (cb & 2) else 0.0
    b2 = vdd if (cb & 4) else 0.0
    ga = vdd if gear_auto else 0.0
    gm = vdd if gear_mode else 0.0
    de = vdd if dem_en else 0.0
    ds = vdd if dsm_en else 0.0
    vth = vdd * 0.5
    t_m0 = t_meas_start if t_meas_start is not None else (t_stop_us - 1.2)

    if not hop:
        k_ni = f"""Vk0 k0 0 DC 0
Vk1 k1 0 DC 0
Vk2 k2 0 DC 0
Vk3 k3 0 DC 0
Vk4 k4 0 DC 0
Vk5 k5 0 DC {vdd}
Vk6 k6 0 DC 0
Vk7 k7 0 DC 0
Vni0 ni0 0 DC 0
Vni1 ni1 0 DC 0
Vni2 ni2 0 DC 0
Vni3 ni3 0 DC 0
Vni4 ni4 0 DC {vdd}"""
    else:
        # Channel hop: 0..2.2us: N=15, K=0 (375 MHz); 2.2..4.2us: N=16, K=32 (403.125 MHz); 4.2..6.0us: N=18, K=0 (450 MHz)
        k_ni = f"""Vk0 k0 0 DC 0
Vk1 k1 0 DC 0
Vk2 k2 0 DC 0
Vk3 k3 0 DC 0
Vk4 k4 0 DC 0
Vk5 k5 0 PWL(0 0 2.199u 0 2.201u {vdd} 4.199u {vdd} 4.201u 0)
Vk6 k6 0 DC 0
Vk7 k7 0 DC 0
Vni0 ni0 0 PWL(0 {vdd} 2.199u {vdd} 2.201u 0)
Vni1 ni1 0 PWL(0 {vdd} 2.199u {vdd} 2.201u 0 4.199u 0 4.201u {vdd})
Vni2 ni2 0 PWL(0 {vdd} 2.199u {vdd} 2.201u 0)
Vni3 ni3 0 PWL(0 {vdd} 2.199u {vdd} 2.201u 0)
Vni4 ni4 0 PWL(0 0 2.199u 0 2.201u {vdd})"""

    # Note: for fixed-narrow (gear_auto=0, gear_mode=0), lock_det_vco forces gear_hi=0 only if gear_auto=0?
    # WAIT: check how tb_rev3_fixed_narrow8_4p5u.spice forced fixed-narrow 8:1!
    # In lock_det_vco: gear_auto=0 -> gear_hi=1 (wideband!), while fixed-narrow forced xdut.xld/gear_hi = 0 via .nodeset/override!
    txt = f"""* ============================================================================
* Rev-4 Full-Chip PEX Closed-Loop: {title}
* Corner={corner.upper()} ({temp}C, {vdd}V), cb={cb}, t_stop={t_stop_us} us
* ============================================================================
.lib "/home/raihan/.ciel/sky130A/libs.tech/ngspice/sky130.lib.spice" {corner}
.include "layout/pll_fracn/pll_fracn_top_pex_sim.spice"

.temp {temp}
.options reltol=5e-3 vntol=5e-5 abstol=1e-11 method=gear

Vavdd avdd 0 DC {vdd}
Vdvdd dvdd 0 DC {vdd}
Vavss avss 0 DC 0
Vdvss dvss 0 DC 0

Vref   ref       0 PULSE(0 {vdd} 10n 80p 80p 19.92n 40n)
Vrst   rst_b     0 PWL(0 0 28n 0 30n {vdd})
Vdsmen dsm_en    0 DC {ds}
Vgauto gear_auto 0 DC {ga}
Vgmode gear_mode 0 DC {gm}
Vdemen dem_en    0 DC {de}
Vcb0   cb0       0 DC {b0}
Vcb1   cb1       0 DC {b1}
Vcb2   cb2       0 DC {b2}

{k_ni}

Xdut ref rst_b dsm_en gear_auto gear_mode dem_en cb0 cb1 cb2
+ k0 k1 k2 k3 k4 k5 k6 k7
+ ni0 ni1 ni2 ni3 ni4
+ clk_out i_p i_n q_p q_n vctrl fb locked
+ avdd avss dvdd dvss pll_fracn_top

Cload clk_out 0 20f

.ic v(vctrl)={v_ic} v(xdut.xlpf/vcp)={v_ic} v(xdut.xlpf/xr1_5/R2)={v_ic}
+ v(xdut.xcp_arr/xbr7/vbp_cp)=0.58 v(xdut.xcp_arr/xbr7/vbn_cp)=0.76
+ v(i_p)={vdd*0.95:.3f} v(i_n)=0.09 v(q_p)={vth:.3f} v(q_n)={vth:.3f}

.save v(vctrl) v(clk_out) v(fb) v(locked) v(xdut.xld/gear_hi)
+ v(xdut.xcp_arr/en0) v(xdut.xcp_arr/en1) v(xdut.xcp_arr/en2) v(xdut.xcp_arr/en3)
+ v(xdut.xcp_arr/en4) v(xdut.xcp_arr/en5) v(xdut.xcp_arr/en6) v(xdut.xcp_arr/en7)
+ i(Vavdd) i(Vdvdd)

.control
  set num_threads=3
  set filetype=ascii
  set wr_singlescale
  tran 150p {t_stop_us}u uic
  meas tran iav avg i(Vavdd) from={t_m0:.2f}u to={t_stop_us-0.02:.2f}u
  meas tran idv avg i(Vdvdd) from={t_m0:.2f}u to={t_stop_us-0.02:.2f}u
  let p_ana = -iav * {vdd} * 1e3
  let p_dig = -idv * {vdd} * 1e3
  let p_tot = p_ana + p_dig
  echo "REV4_PWR {fname} p_ana=$&p_ana p_dig=$&p_dig p_tot=$&p_tot"
  wrdata sim/pll_fracn/results/{out_txt} v(vctrl) v(clk_out) v(fb) v(locked) v(xdut.xld/gear_hi) v(xdut.xcp_arr/en0) v(xdut.xcp_arr/en1) v(xdut.xcp_arr/en2) v(xdut.xcp_arr/en3) v(xdut.xcp_arr/en4) v(xdut.xcp_arr/en5) v(xdut.xcp_arr/en6) v(xdut.xcp_arr/en7)
  quit
.endc
.end
"""
    open(f"sim/pll_fracn/{fname}", "w").write(txt)
    print(f"Wrote sim/pll_fracn/{fname}")

make_tb("tb_rev4_tt_base.spice",  "TT Wideband 2nd-Order", "tt", 27, 1.80, cb=3, t_stop_us=3.0, v_ic=0.70, gear_auto=0, gear_mode=0, dem_en=0, out_txt="rev4_pex_tt_base_3u.txt")
make_tb("tb_rev4_tt_gear4.spice", "TT Auto 4:1 + 15-bit LFSR-DEM", "tt", 27, 1.80, cb=3, t_stop_us=4.5, v_ic=0.70, gear_auto=1, gear_mode=1, dem_en=1, out_txt="rev4_pex_tt_gear4_4p5u.txt")
make_tb("tb_rev4_tt_gear8.spice", "TT Auto 8:1 + 15-bit LFSR-DEM", "tt", 27, 1.80, cb=3, t_stop_us=5.0, v_ic=0.70, gear_auto=1, gear_mode=0, dem_en=1, out_txt="rev4_pex_tt_gear8_5p0u.txt")
make_tb("tb_rev4_tt_hop.spice",   "TT 3-Channel Hop (375->403.125->450 MHz)", "tt", 27, 1.80, cb=3, t_stop_us=6.0, v_ic=0.80, gear_auto=1, gear_mode=0, dem_en=1, out_txt="rev4_pex_tt_hop_6p0u.txt", hop=True)
make_tb("tb_rev4_ff_gear8.spice", "FF (-40C, 1.98V) Auto 8:1 + 15-bit LFSR-DEM", "ff", -40, 1.98, cb=3, t_stop_us=5.0, v_ic=0.78, gear_auto=1, gear_mode=0, dem_en=1, out_txt="rev4_pex_ff_gear8_5p5u.txt")
make_tb("tb_rev4_ss_gear8.spice", "SS (+85C, 1.62V) Auto 8:1 + 15-bit LFSR-DEM", "ss",  85, 1.62, cb=6, t_stop_us=5.5, v_ic=0.62, gear_auto=1, gear_mode=0, dem_en=1, out_txt="rev4_pex_ss_gear8_6p0u.txt", t_meas_start=4.20)
