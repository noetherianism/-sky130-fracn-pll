# ============================================================================
# Parametric Magic Layout Generator: 8:1 Gear-Shifting Charge Pump
# (cp_gear_20u_2p5u) — 1-to-1 LVS with sim/cp/cp_gear_20u_2p5u.spice
#   - cpg_bias (38.6 x 16.8 um) + cpg_buf (69.0 x 18.6 um)
#   - Leaf control gates: cpg_inv, cpg_nand2, cpg_tg (from sky130_m2_cells.tcl)
#   - Base 2.5 uA (1 finger) + Turbo 17.5 uA (7 fingers) + zero-glitch clamps
#   - Outer P-Tap Guard Ring [94.0 x 62.0 um]
# ============================================================================

source layout/lib/sky130_m2_cells.tcl

proc drop_m3_to_m2 {px py y_trk} {
    sky_via_m1_m2 $px $py
    sky_via_m2_m3 $px $py
    sky_wire metal3 0.32 [list [list $px $py] [list $px $y_trk]]
    sky_via_m2_m3 $px $y_trk
}

proc cpg_hv {x_pin y_pin x_col y_trk} {
    if {abs($x_pin - $x_col) > 0.01} {
        sky_wire metal2 0.22 [list [list $x_pin $y_pin] [list $x_col $y_pin]]
    }
    sky_via_m2_m3 $x_col $y_pin
    sky_wire metal3 0.36 [list [list $x_col $y_pin] [list $x_col $y_trk]]
    sky_via_m3_m4 $x_col $y_trk
}

# --- 1. cpg_bias (identical to verified M1 cp_bias!) ---
proc build_cpg_bias {} {
    cellname create cpg_bias
    load cpg_bias
    set W 38.60
    sky_draw_tap ptap 0.0 0.00 $W 0.48
    sky_rect metal1 0.0 0.04 $W 0.44
    sky_via_m1_m2 0.30 0.24; sky_via_m1_m2 19.00 0.24; sky_via_m1_m2 [expr {$W - 0.30}] 0.24
    sky_rect metal2 0.0 0.04 $W 0.44

    sky_draw_tap ntap 0.0 16.32 $W 16.80
    sky_rect metal1 0.0 16.36 $W 16.76
    sky_via_m1_m2 0.30 16.56; sky_via_m1_m2 19.00 16.56; sky_via_m1_m2 [expr {$W - 0.30}] 16.56
    sky_rect metal2 0.0 16.36 $W 16.76
    sky_rect nwell 15.20 11.95 [expr {$W + 0.25}] 17.00

    set r1 [sky_place_xhigh_res xr_ref1  2.00 8.40 8.90]
    set r2 [sky_place_xhigh_res xr_ref2  5.60 8.40 8.90]
    set r3 [sky_place_xhigh_res xr_ref3  9.20 8.40 8.90]
    set r4 [sky_place_xhigh_res xr_ref4 12.80 8.40 8.90]
    foreach r [list $r1 $r2 $r3 $r4] {
        sky_wire metal1 0.30 [list [list [dict get $r bx] [dict get $r by]] [list [dict get $r bx] 0.24]]
    }
    set y_r1 [dict get $r1 r1y]; set y_r2 [dict get $r1 r2y]
    foreach r [list $r1 $r2 $r3 $r4] {
        sky_via_m1_m2 [dict get $r r1x] $y_r1
        sky_via_m1_m2 [dict get $r r2x] $y_r2
    }
    sky_wire metal2 0.30 [list [list 2.00 $y_r1] [list 2.00 16.56]]
    sky_wire metal2 0.30 [list [list 2.00 $y_r2] [list 5.60 $y_r2]]
    sky_wire metal2 0.30 [list [list 5.60 $y_r1] [list 9.20 $y_r1]]
    sky_wire metal2 0.30 [list [list 9.20 $y_r2] [list 12.80 $y_r2]]

    set m_pref [sky_draw_fet pfet 16.00 12.20 3.00 2.00 8 bot]
    set m_nref [sky_draw_fet nfet 16.00  1.60 2.00 2.00 4 top]
    set m_nmir [sky_draw_fet nfet 27.20  1.60 2.00 2.00 4 top]
    sky_wire metal1 0.34 [list [list [dict get $m_pref sx] [dict get $m_pref sy]] [list [dict get $m_pref sx] 16.56]]
    foreach dev [list $m_nref $m_nmir] {
        sky_wire metal1 0.34 [list [list [dict get $dev sx] [dict get $dev sy]] [list [dict get $dev sx] 0.24]]
    }

    set y_vbn 7.00; set y_vbp 9.00
    sky_wire metal2 0.28 [list [list 12.80 $y_r1] [list 14.60 $y_r1] [list 14.60 $y_vbn] [list [expr {$W - 0.15}] $y_vbn]]
    drop_m3_to_m2 16.20 [dict get $m_nref dy] $y_vbn
    drop_m3_to_m2 [dict get $m_nref gx] [dict get $m_nref gy] $y_vbn
    drop_m3_to_m2 [dict get $m_nmir gx] [dict get $m_nmir gy] $y_vbn

    sky_wire metal2 0.28 [list [list 18.68 $y_vbp] [list [expr {$W - 0.15}] $y_vbp]]
    drop_m3_to_m2 18.68 [dict get $m_pref dy] $y_vbp
    drop_m3_to_m2 [dict get $m_pref gx] [dict get $m_pref gy] $y_vbp
    drop_m3_to_m2 27.40 [dict get $m_nmir dy] $y_vbp

    sky_label metal2 vbp_cp [expr {$W - 0.20}] $y_vbp 1
    sky_label metal2 vbn_cp [expr {$W - 0.20}] $y_vbn 2
    sky_label metal2 vdd    0.30 16.56 3
    sky_label metal2 vss    0.30  0.24 4
    save cpg_bias
    m2_check_drc cpg_bias
}

# --- 2. cpg_buf (identical to verified M1 cp_buf!) ---
proc build_cpg_buf {} {
    cellname create cpg_buf
    load cpg_buf
    set W 69.00
    sky_draw_tap ptap 0.0 0.00 $W 0.48
    sky_rect metal1 0.0 0.04 $W 0.44
    sky_via_m1_m2 0.30 0.24; sky_via_m1_m2 34.50 0.24; sky_via_m1_m2 [expr {$W - 0.30}] 0.24
    sky_rect metal2 0.0 0.04 $W 0.44

    sky_draw_tap ntap 0.0 18.12 $W 18.60
    sky_rect metal1 0.0 18.16 $W 18.56
    sky_via_m1_m2 0.30 18.36; sky_via_m1_m2 34.50 18.36; sky_via_m1_m2 [expr {$W - 0.30}] 18.36
    sky_rect metal2 0.0 18.16 $W 18.56
    sky_rect nwell 23.20 13.15 [expr {$W + 0.25}] 18.80

    set cc [sky_place_mim_cap xcc_m  9.60 9.20 14.0 14.0]
    set rz [sky_place_xhigh_res xrz_c 20.60 9.20 2.65]
    sky_wire metal1 0.30 [list [list [dict get $rz bx] [dict get $rz by]] [list [dict get $rz bx] 0.24]]

    set m_p1   [sky_draw_fet pfet 24.00 13.40 2.00 0.50 4 bot]
    set m_p2   [sky_draw_fet pfet 29.80 13.40 2.00 0.50 4 bot]
    set m_outp [sky_draw_fet pfet 36.00 13.40 2.00 0.40 8 bot]
    set m_in1  [sky_draw_fet nfet 24.00  3.10 1.50 0.50 4 top]
    set m_in2  [sky_draw_fet nfet 29.80  3.10 1.50 0.50 4 top]
    set m_tl1  [sky_draw_fet nfet 35.60  3.10 1.50 2.00 4 top]
    set m_outn [sky_draw_fet nfet 47.40  2.85 1.75 2.00 8 top]

    foreach dev [list $m_p1 $m_p2 $m_outp] {
        sky_wire metal1 0.32 [list [list [dict get $dev sx] [dict get $dev sy]] [list [dict get $dev sx] 18.36]]
    }
    foreach dev [list $m_tl1 $m_outn] {
        sky_wire metal1 0.32 [list [list [dict get $dev sx] [dict get $dev sy]] [list [dict get $dev sx] 0.24]]
    }
    set y_nt 1.55
    foreach dev [list $m_in1 $m_in2 $m_tl1] term {s s d} {
        set px [dict get $dev ${term}x]; set py [dict get $dev ${term}y]
        sky_via_m1_m2 $px $py
        sky_wire metal2 0.28 [list [list $px $py] [list $px $y_nt]]
    }
    sky_wire metal2 0.28 [list [list [dict get $m_in1 sx] $y_nt] [list [dict get $m_tl1 dx] $y_nt]]

    set y_vbn 6.40; set y_vin 7.25; set y_na 8.10; set y_nb 8.95; set y_vout 9.80
    set gx_tl1 [dict get $m_tl1 gx]; set gy_tl1 [dict get $m_tl1 gy]
    set gx_outn [dict get $m_outn gx]; set gy_outn [dict get $m_outn gy]
    sky_wire metal2 0.28 [list [list $gx_tl1 $y_vbn] [list [expr {$W - 0.15}] $y_vbn]]
    sky_via_m1_m2 $gx_tl1 $gy_tl1; sky_wire metal2 0.26 [list [list $gx_tl1 $gy_tl1] [list $gx_tl1 $y_vbn]]
    sky_via_m1_m2 $gx_outn $gy_outn; sky_wire metal2 0.26 [list [list $gx_outn $gy_outn] [list $gx_outn $y_vbn]]

    set gx_in2 [dict get $m_in2 gx]
    sky_wire metal2 0.28 [list [list $gx_in2 $y_vin] [list [expr {$W - 0.15}] $y_vin]]
    drop_m3_to_m2 $gx_in2 [dict get $m_in2 gy] $y_vin

    set x_na_d 24.20; set gx_p1 [dict get $m_p1 gx]; set gx_p2 [dict get $m_p2 gx]; set gy_p2 [dict get $m_p2 gy]
    sky_wire metal2 0.26 [list [list $x_na_d $y_na] [list 33.10 $y_na]]
    drop_m3_to_m2 $x_na_d [dict get $m_in1 dy] $y_na
    drop_m3_to_m2 $x_na_d [dict get $m_p1  dy] $y_na
    drop_m3_to_m2 $gx_p1  [dict get $m_p1  gy] $y_na
    sky_wire metal1 0.26 [list [list $gx_p2 $gy_p2] [list 33.10 $gy_p2]]
    drop_m3_to_m2 33.10 $gy_p2 $y_na

    set rz2x [dict get $rz r2x]; set rz2y [dict get $rz r2y]
    sky_via_m1_m2 $rz2x $rz2y
    sky_wire metal2 0.26 [list [list $rz2x $rz2y] [list 22.40 $rz2y] [list 22.40 $y_nb] [list [dict get $m_outp gx] $y_nb]]
    drop_m3_to_m2 30.00 [dict get $m_in2  dy] $y_nb
    drop_m3_to_m2 30.00 [dict get $m_p2   dy] $y_nb
    drop_m3_to_m2 [dict get $m_outp gx] [dict get $m_outp gy] $y_nb

    set rz1x [dict get $rz r1x]; set rz1y [dict get $rz r1y]
    sky_wire metal4 0.40 [list [list 14.00 15.60] [list 14.00 17.10] [list $rz1x 17.10]]
    sky_via_m3_m4 $rz1x 17.10; sky_wire metal3 0.34 [list [list $rz1x 17.10] [list $rz1x $rz1y]]
    sky_via_m2_m3 $rz1x $rz1y; sky_via_m1_m2 $rz1x $rz1y

    sky_wire metal3 0.34 [list [list 17.20 $y_vout] [list 18.35 $y_vout]]
    sky_via_m2_m3 18.35 $y_vout
    sky_wire metal2 0.28 [list [list 18.35 $y_vout] [list [expr {$W - 0.15}] $y_vout]]
    set gx_in1 [dict get $m_in1 gx]; set gy_in1 [dict get $m_in1 gy]
    sky_wire metal1 0.26 [list [list $gx_in1 $gy_in1] [list 25.15 $gy_in1]]
    drop_m3_to_m2 25.15 $gy_in1 $y_vout
    drop_m3_to_m2 36.20 [dict get $m_outp dy] $y_vout
    drop_m3_to_m2 47.60 [dict get $m_outn dy] $y_vout

    sky_label metal2 vin      [expr {$W - 0.20}] $y_vin  1
    sky_label metal2 vout     [expr {$W - 0.20}] $y_vout 2
    sky_label metal2 vbn_bias [expr {$W - 0.20}] $y_vbn  3
    sky_label metal2 vdd      0.30 18.36 4
    sky_label metal2 vss      0.30  0.24 5
    save cpg_buf
    m2_check_drc cpg_buf
}

# --- 3. Top-Level cp_gear_20u_2p5u [98.0 x 71.0 um] ---
# .subckt cp_gear_20u_2p5u up upb dn dnb gear_hi gear_hib vctrl vdd vss
proc build_cp_gear {} {
    cellname create cp_gear_20u_2p5u
    load cp_gear_20u_2p5u
    set W 100.00
    set H 71.00
    set yG 52.00

    # Bottom row: Xbias [2.0..40.6] + Base/Turbo Core [43.0..95.0]
    m2_pc cpg_bias  xbias  2.00  2.00
    # Middle row: Xbuf [2.0..71.0, Y=22.0..40.6]
    m2_pc cpg_buf   xbuf   2.00 22.00
    # Top control row [Y=52.0..63.4]: 4 switch-gate cells + 2 bias TGs
    m2_pc cpg_nand2 xn_up   4.00 $yG
    m2_pc cpg_inv   xi_up  13.00 $yG
    m2_pc cpg_nand2 xn_dn  20.00 $yG
    m2_pc cpg_inv   xi_dn  29.00 $yG
    m2_pc cpg_tg    xtg_bp 38.00 $yG
    m2_pc cpg_tg    xtg_bn 47.00 $yG

    # --- Core CP Section [X = 42.6..97.0, Y = 2.0..18.8] ---
    sky_draw_tap ptap 42.60  2.00 97.00  2.48
    sky_rect metal1   42.60  2.04 97.00  2.44
    foreach xv {43.20 58.00 74.00 96.40} { sky_via_m1_m2 $xv 2.24 }
    sky_draw_tap ntap 42.60 18.32 97.00 18.80
    sky_rect metal1   42.60 18.36 97.00 18.76
    foreach xv {43.20 58.00 74.00 96.40} { sky_via_m1_m2 $xv 18.56 }
    sky_rect nwell 42.40 13.95 97.25 19.00

    # Base 2.5 uA Branch [43.4 .. 53.0]:
    set m_iup_lo   [sky_draw_fet pfet 43.40 14.20 3.00 2.00 1 bot]
    set m_sw_up_lo [sky_draw_fet pfet 47.60 14.20 1.00 0.18 1 bot]
    set m_dm_up_lo [sky_draw_fet pfet 50.40 14.20 1.00 0.18 1 bot]

    set m_idn_lo   [sky_draw_fet nfet 43.40  4.60 1.00 2.00 1 top]
    set m_sw_dn_lo [sky_draw_fet nfet 47.60  5.10 0.50 0.18 1 top]
    set m_dm_dn_lo [sky_draw_fet nfet 50.40  5.10 0.50 0.18 1 top]

    # Turbo +17.5 uA Branch [54.4 .. 80.0] + Clamps [84.4 .. 85.8]:
    set m_iup_hi   [sky_draw_fet pfet 54.40 14.20 3.00 2.00 7 bot]
    set m_sw_up_hi [sky_draw_fet pfet 74.00 14.20 1.75 0.18 2 bot]
    set m_dm_up_hi [sky_draw_fet pfet 77.60 14.20 1.75 0.18 2 bot]
    set m_pclamp   [sky_draw_fet pfet 84.40 14.20 1.20 0.15 1 bot]

    set m_idn_hi   [sky_draw_fet nfet 54.40  4.60 1.00 2.00 7 top]
    set m_sw_dn_hi [sky_draw_fet nfet 74.00  4.70 0.90 0.18 2 top]
    set m_dm_dn_hi [sky_draw_fet nfet 77.60  4.70 0.90 0.18 2 top]
    set m_nclamp   [sky_draw_fet nfet 84.40  4.60 1.00 0.15 1 top]

    foreach dev [list $m_iup_lo $m_iup_hi $m_pclamp] {
        sky_wire metal1 0.34 [list [list [dict get $dev sx] [dict get $dev sy]] [list [dict get $dev sx] 18.56]]
    }
    foreach dev [list $m_idn_lo $m_idn_hi $m_nclamp] {
        sky_wire metal1 0.34 [list [list [dict get $dev sx] [dict get $dev sy]] [list [dict get $dev sx]  2.24]]
    }

    # Internal current nodes: n_up_lo, n_dn_lo, n_up_hi, n_dn_hi on local M2 (Y=17.55 & Y=3.25)
    foreach {cur_d sw_d dm_d y_n} [list \
        $m_iup_lo $m_sw_up_lo $m_dm_up_lo 17.55 \
        $m_idn_lo $m_sw_dn_lo $m_dm_dn_lo  3.25 \
        $m_iup_hi $m_sw_up_hi $m_dm_up_hi 17.55 \
        $m_idn_hi $m_sw_dn_hi $m_dm_dn_hi  3.25] {
        set xd [dict get $cur_d dx]; set yd [dict get $cur_d dy]
        set xs1 [dict get $sw_d sx]; set ys1 [dict get $sw_d sy]
        set xs2 [dict get $dm_d sx]; set ys2 [dict get $dm_d sy]
        sky_via_m1_m2 $xd $yd; sky_wire metal2 0.26 [list [list $xd $yd] [list $xd $y_n] [list $xs2 $y_n]]
        sky_via_m1_m2 $xs1 $ys1; sky_wire metal2 0.26 [list [list $xs1 $ys1] [list $xs1 $y_n]]
        sky_via_m1_m2 $xs2 $ys2; sky_wire metal2 0.26 [list [list $xs2 $ys2] [list $xs2 $y_n]]
    }

    # --- Outer P-Tap Guard Ring (VSS) & Continuous Power Rails ---
    sky_draw_tap ptap -0.80 -0.80 [expr {$W+0.80}] -0.32
    sky_draw_tap ptap -0.80 [expr {$H+0.32}] [expr {$W+0.80}] [expr {$H+0.80}]
    sky_draw_tap ptap -0.80 -0.80 -0.32 [expr {$H+0.80}]
    sky_draw_tap ptap [expr {$W+0.32}] -0.80 [expr {$W+0.80}] [expr {$H+0.80}]
    sky_rect metal2 -0.76 -0.76 [expr {$W+0.76}] -0.36
    sky_rect metal2 -0.76 [expr {$H+0.36}] [expr {$W+0.76}] [expr {$H+0.76}]
    foreach xv {0.60 50.00 98.80} {
        sky_via_m1_m2 $xv -0.56; sky_via_m1_m2 $xv [expr {$H+0.56}]
    }

    foreach yv [list 2.24 22.24 [expr {$yG+0.24}]] {
        sky_rect metal2 0.40 [expr {$yv-0.20}] 99.20 [expr {$yv+0.20}]
        sky_via_m2_m3 0.60 $yv; sky_via_m2_m3 98.80 $yv
    }
    foreach yd [list 18.56 40.36 [expr {$yG+11.16}]] {
        sky_rect metal2 1.40 [expr {$yd-0.20}] 97.60 [expr {$yd+0.20}]
        sky_via_m2_m3 1.65 $yd; sky_via_m2_m3 97.40 $yd
    }
    sky_rect nwell 3.75 [expr {$yG+8.15}] 51.45 [expr {$yG+11.60}]
    sky_wire metal3 0.50 [list [list  0.60 -0.56] [list  0.60 [expr {$H+0.56}]]]
    sky_via_m2_m3 0.60 -0.56; sky_via_m2_m3 0.60 [expr {$H+0.56}]
    sky_wire metal3 0.50 [list [list 98.80 -0.56] [list 98.80 [expr {$H+0.56}]]]
    sky_via_m2_m3 98.80 -0.56; sky_via_m2_m3 98.80 [expr {$H+0.56}]
    sky_wire metal3 0.50 [list [list  1.65 18.56] [list  1.65 [expr {$yG+11.16}]]]
    sky_wire metal3 0.50 [list [list 97.40 18.56] [list 97.40 [expr {$yG+11.16}]]]

    # =========================================================================
    # INTER-BLOCK SIGNAL ROUTING (ALL vertical M3 links in X >= 71.8 clear of xbuf!)
    # Row 0 M2 tracks: 6.80(dn), 7.65(dnb), 8.50(vdum), 9.35(vbn_cp),
    #                  10.20(vctrl), 11.05(vbp_cp), 11.90(up), 12.75(upb)
    # =========================================================================
    # 1) vbp_cp (Y=11.05 -> col 92.40 -> M4 41.80 -> xtg_bp.a)
    sky_wire metal2 0.24 [list [list 40.40 11.00] [list 41.00 11.00] [list 41.00 11.05] [list 92.40 11.05]]
    drop_m3_to_m2 [dict get $m_iup_lo gx] [dict get $m_iup_lo gy] 11.05
    cpg_hv 92.40 11.05 92.40 41.80
    cpg_hv 38.20 [expr {$yG+4.10}] 36.20 41.80
    sky_wire metal4 0.40 [list [list 36.20 41.80] [list 92.40 41.80]]

    # 2) vbn_cp (Y=9.35 -> col 71.80 -> xbuf.vbn_bias & M4 42.95 -> xtg_bn.a)
    sky_wire metal2 0.24 [list [list 40.40 9.00] [list 41.00 9.00] [list 41.00 9.35] [list 71.80 9.35]]
    drop_m3_to_m2 [dict get $m_idn_lo gx] [dict get $m_idn_lo gy] 9.35
    sky_via_m2_m3 71.80 9.35; sky_via_m2_m3 71.80 28.40
    sky_wire metal3 0.34 [list [list 71.80 9.35] [list 71.80 42.95]]
    sky_wire metal2 0.26 [list [list 70.75 28.40] [list 71.80 28.40]]
    sky_via_m3_m4 71.80 42.95
    cpg_hv 47.20 [expr {$yG+4.10}] 45.20 42.95
    sky_wire metal4 0.40 [list [list 45.20 42.95] [list 71.80 42.95]]

    # 3) vbp_hi (M4 44.10): xtg_bp.b -> leg1 col 82.00 (via Y=20.00 M2 highway to m_iup_hi.G) & leg2 col 85.80 (m_pclamp.D)
    cpg_hv 42.00 [expr {$yG+6.65}] 43.20 44.10
    set gx_iuphi [dict get $m_iup_hi gx]
    drop_m3_to_m2 $gx_iuphi [dict get $m_iup_hi gy] 20.00
    sky_wire metal2 0.26 [list [list $gx_iuphi 20.00] [list 82.00 20.00]]
    cpg_hv 82.00 20.00 82.00 44.10
    sky_via_m1_m2 [dict get $m_pclamp dx] [dict get $m_pclamp dy]
    cpg_hv [dict get $m_pclamp dx] [dict get $m_pclamp dy] 85.80 44.10
    sky_wire metal4 0.40 [list [list 43.20 44.10] [list 85.80 44.10]]

    # 4) vbn_hi (M4 45.25): xtg_bn.b -> leg1 col 83.20 (via Y=1.10 M2 highway to m_idn_hi.G) & leg2 col 86.90 (m_nclamp.D)
    cpg_hv 51.00 [expr {$yG+6.65}] 52.40 45.25
    set gx_idnhi [dict get $m_idn_hi gx]
    drop_m3_to_m2 $gx_idnhi [dict get $m_idn_hi gy] 1.10
    sky_wire metal2 0.26 [list [list $gx_idnhi 1.10] [list 83.20 1.10]]
    cpg_hv 83.20 1.10 83.20 45.25
    sky_via_m1_m2 [dict get $m_nclamp dx] [dict get $m_nclamp dy]
    cpg_hv [dict get $m_nclamp dx] [dict get $m_nclamp dy] 86.90 45.25
    sky_wire metal4 0.40 [list [list 52.40 45.25] [list 86.90 45.25]]

    # 5) gear_hi (M4 46.40): left pin -> xn_up.b, xn_dn.b, xtg_bp.enn, xtg_bn.enn, m_pclamp.G(col 88.00)
    cpg_hv  4.20 [expr {$yG+4.95}]  3.55 46.40
    cpg_hv 20.20 [expr {$yG+4.95}] 18.60 46.40
    cpg_hv 38.20 [expr {$yG+4.95}] 35.10 46.40
    cpg_hv 47.20 [expr {$yG+4.95}] 44.20 46.40
    sky_via_m1_m2 [dict get $m_pclamp gx] [dict get $m_pclamp gy]
    cpg_hv [dict get $m_pclamp gx] [dict get $m_pclamp gy] 88.00 46.40
    sky_wire metal4 0.40 [list [list 0.60 46.40] [list 88.00 46.40]]

    # 6) gear_hib (M4 47.55): left pin -> xtg_bp.enp, xtg_bn.enp, m_nclamp.G(col 89.10)
    cpg_hv 38.20 [expr {$yG+5.80}] 34.00 47.55
    cpg_hv 47.20 [expr {$yG+5.80}] 46.20 47.55
    sky_via_m1_m2 [dict get $m_nclamp gx] [dict get $m_nclamp gy]
    cpg_hv [dict get $m_nclamp gx] [dict get $m_nclamp gy] 89.10 47.55
    sky_wire metal4 0.40 [list [list 0.60 47.55] [list 89.10 47.55]]

    # 7) up (M4 48.70): left pin -> xn_up.a(col 2.55) & m_dm_up_lo.G -> Y=11.90 -> col 93.50!
    cpg_hv 4.20 [expr {$yG+4.10}] 2.55 48.70
    drop_m3_to_m2 [dict get $m_dm_up_lo gx] [dict get $m_dm_up_lo gy] 11.90
    sky_wire metal2 0.22 [list [list [dict get $m_dm_up_lo gx] 11.90] [list 93.50 11.90]]
    cpg_hv 93.50 11.90 93.50 48.70
    sky_wire metal4 0.40 [list [list 0.60 48.70] [list 93.50 48.70]]

    # 8) upb (M4 49.85): left pin -> m_sw_up_lo.G -> Y=12.75 -> col 94.60!
    drop_m3_to_m2 [dict get $m_sw_up_lo gx] [dict get $m_sw_up_lo gy] 12.75
    sky_wire metal2 0.22 [list [list [dict get $m_sw_up_lo gx] 12.75] [list 94.60 12.75]]
    cpg_hv 94.60 12.75 94.60 49.85
    sky_wire metal4 0.40 [list [list 0.60 49.85] [list 94.60 49.85]]

    # 9) dn (M4 51.00): left pin -> xn_dn.a(col 17.40) & m_sw_dn_lo.G -> Y=6.80 -> col 90.20!
    cpg_hv 20.20 [expr {$yG+4.10}] 17.40 51.00
    sky_via_m1_m2 [dict get $m_sw_dn_lo gx] [dict get $m_sw_dn_lo gy]
    sky_wire metal2 0.22 [list [list [dict get $m_sw_dn_lo gx] [dict get $m_sw_dn_lo gy]] [list [dict get $m_sw_dn_lo gx] 6.80] [list 90.20 6.80]]
    cpg_hv 90.20 6.80 90.20 51.00
    sky_wire metal4 0.40 [list [list 0.60 51.00] [list 90.20 51.00]]

    # 10) dnb (M4 64.50): left pin -> m_dm_dn_lo.G -> Y=7.65 -> col 91.30!
    drop_m3_to_m2 [dict get $m_dm_dn_lo gx] [dict get $m_dm_dn_lo gy] 7.65
    sky_wire metal2 0.22 [list [list [dict get $m_dm_dn_lo gx] 7.65] [list 91.30 7.65]]
    cpg_hv 91.30 7.65 91.30 64.50
    sky_wire metal4 0.40 [list [list 0.60 64.50] [list 91.30 64.50]]

    # 11) Gated turbo controls (upb_hi, up_hi, dnb_hi, dn_hi) on top M4 [65.65..69.10]
    sky_wire metal2 0.22 [list [list  9.40 [expr {$yG+6.65}]] [list 10.80 [expr {$yG+6.65}]]]
    m2_tap_m2_m3 10.80 [expr {$yG+4.10}] [expr {$yG+6.65}]
    sky_wire metal2 0.22 [list [list 10.80 [expr {$yG+4.10}]] [list 13.20 [expr {$yG+4.10}]]]

    sky_wire metal2 0.22 [list [list 25.40 [expr {$yG+6.65}]] [list 26.80 [expr {$yG+6.65}]]]
    m2_tap_m2_m3 26.80 [expr {$yG+4.10}] [expr {$yG+6.65}]
    sky_wire metal2 0.22 [list [list 26.80 [expr {$yG+4.10}]] [list 29.20 [expr {$yG+4.10}]]]

    cpg_hv 10.80 [expr {$yG+6.65}] 10.80 65.65
    sky_via_m1_m2 [dict get $m_sw_up_hi gx] [dict get $m_sw_up_hi gy]
    cpg_hv [dict get $m_sw_up_hi gx] [dict get $m_sw_up_hi gy] 73.95 65.65
    sky_wire metal4 0.40 [list [list 10.80 65.65] [list 73.95 65.65]]

    cpg_hv 16.00 [expr {$yG+6.65}] 16.80 66.80
    sky_via_m1_m2 [dict get $m_dm_up_hi gx] [dict get $m_dm_up_hi gy]
    cpg_hv [dict get $m_dm_up_hi gx] [dict get $m_dm_up_hi gy] 79.80 66.80
    sky_wire metal4 0.40 [list [list 16.80 66.80] [list 79.80 66.80]]

    cpg_hv 26.80 [expr {$yG+6.65}] 26.80 67.95
    sky_via_m1_m2 [dict get $m_dm_dn_hi gx] [dict get $m_dm_dn_hi gy]
    cpg_hv [dict get $m_dm_dn_hi gx] [dict get $m_dm_dn_hi gy] 80.90 67.95
    sky_wire metal4 0.40 [list [list 26.80 67.95] [list 80.90 67.95]]

    cpg_hv 32.00 [expr {$yG+6.65}] 32.80 69.10
    sky_via_m1_m2 [dict get $m_sw_dn_hi gx] [dict get $m_sw_dn_hi gy]
    cpg_hv [dict get $m_sw_dn_hi gx] [dict get $m_sw_dn_hi gy] 76.10 69.10
    sky_wire metal4 0.40 [list [list 32.80 69.10] [list 76.10 69.10]]

    # 12) vctrl (Y=10.20): m_sw_lo.D (49.20) & m_sw_hi.D (dx) -> col 72.90 -> xbuf.vin & right pin!
    sky_wire metal2 0.28 [list [list 49.20 10.20] [list 99.40 10.20]]
    foreach dv [list $m_sw_up_lo $m_sw_dn_lo] {
        sky_wire metal1 0.24 [list [list [dict get $dv dx] [dict get $dv dy]] [list 49.20 [dict get $dv dy]]]
        drop_m3_to_m2 49.20 [dict get $dv dy] 10.20
    }
    foreach dv [list $m_sw_up_hi $m_sw_dn_hi] {
        drop_m3_to_m2 [dict get $dv dx] [dict get $dv dy] 10.20
    }
    sky_via_m2_m3 72.90 10.20; sky_via_m2_m3 72.90 29.25
    sky_wire metal3 0.34 [list [list 72.90 10.20] [list 72.90 29.25]]
    sky_wire metal2 0.28 [list [list 70.75 29.25] [list 72.90 29.25]]

    # 13) v_dum (Y=8.50): m_dm_lo.D (52.20) & m_dm_hi.D (dx) -> col 77.20 -> xbuf.vout
    sky_wire metal2 0.28 [list [list 52.20 8.50] [list 78.60 8.50]]
    foreach dv [list $m_dm_up_lo $m_dm_dn_lo] {
        sky_wire metal1 0.24 [list [list [dict get $dv dx] [dict get $dv dy]] [list 52.20 [dict get $dv dy]]]
        drop_m3_to_m2 52.20 [dict get $dv dy] 8.50
    }
    foreach dv [list $m_dm_up_hi $m_dm_dn_hi] {
        drop_m3_to_m2 [dict get $dv dx] [dict get $dv dy] 8.50
    }
    sky_via_m2_m3 77.20 8.50; sky_via_m2_m3 77.20 31.80
    sky_wire metal3 0.34 [list [list 77.20 8.50] [list 77.20 31.80]]
    sky_wire metal2 0.28 [list [list 70.75 31.80] [list 77.20 31.80]]

    # Pin Labels (.subckt cp_gear_20u_2p5u up upb dn dnb gear_hi gear_hib vctrl vdd vss)
    sky_label metal4 up       0.60 48.70  1
    sky_label metal4 upb      0.60 49.85  2
    sky_label metal4 dn       0.60 51.00  3
    sky_label metal4 dnb      0.60 64.50  4
    sky_label metal4 gear_hi  0.60 46.40  5
    sky_label metal4 gear_hib 0.60 47.55  6
    sky_label metal2 vctrl   99.20 10.20  7
    sky_label metal3 vdd      1.65 40.36  8
    sky_label metal3 vss      0.60 40.36  9

    save cp_gear_20u_2p5u
    m2_check_drc cp_gear_20u_2p5u
}

file mkdir layout/cp
cd layout/cp

build_m2_inv   cpg_inv   1.20 0.60 1 1
build_m2_nand2 cpg_nand2 1.20 1.00
build_m2_tg    cpg_tg    1.80 1.00
build_cpg_bias
build_cpg_buf
build_cp_gear

writeall force
gds write cp_gear_20u_2p5u.gds

load cp_gear_20u_2p5u
extract all
ext2spice lvs
ext2spice subcircuits top on
ext2spice -o cp_gear_20u_2p5u_lvs.spice

extract all
ext2spice lvs
ext2spice hierarchy off
ext2spice cthresh 0.01
ext2spice rthresh 100
ext2spice subcircuits top on
ext2spice -o cp_gear_20u_2p5u_pex.spice

quit -noprompt
