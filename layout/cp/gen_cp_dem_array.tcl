# ============================================================================
# Parametric Magic Layout Generator: 8-Slice Idle-Branch-Recycling DEM
# Analog Charge Pump Array (cp_dem_array, AVDD/AVSS inside L-DNW)
# 1-to-1 LVS with sim/cp/cp_dem_gear.spice (cp_dem_array)
#   - cpg_bias (38.6 x 16.8 um) + cpg_buf (69.0 x 18.6 um)
#   - 8x identical matched cpg_unit slices (4-col x 2-row tiled array)
#   - Continuously pre-biased idle branches via active dummy buffer (v_dum)
#   - Trimmed wp=2.76 um / wn=1.00 um, L=2.0 um (<0.5% TT UP/DN mismatch)
# ============================================================================

source layout/lib/sky130_m2_cells.tcl

proc drop_m3_to_m2 {px py y_trk} {
    sky_via_m1_m2 $px $py
    sky_via_m2_m3 $px $py
    set w3 [expr {abs($py - $y_trk) < 1.15 ? 0.56 : 0.32}]
    sky_wire metal3 $w3 [list [list $px $py] [list $px $y_trk]]
    sky_via_m2_m3 $px $y_trk
}

proc ca_hv {x_pin y_pin x_col y_trk} {
    if {abs($x_pin - $x_col) > 0.01} {
        sky_wire metal2 0.22 [list [list $x_pin $y_pin] [list $x_col $y_pin]]
    }
    set w3 [expr {abs($y_pin - $y_trk) < 1.15 ? 0.56 : 0.36}]
    sky_via_m2_m3 $x_col $y_pin
    sky_wire metal3 $w3 [list [list $x_col $y_pin] [list $x_col $y_trk]]
    sky_via_m3_m4 $x_col $y_trk
}

# --- 1. cpg_bias (identical to verified bias cell) ---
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

# --- 2. cpg_buf (identical to verified unity-gain active dummy buffer) ---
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

# --- 3. cpg_unit: Identical 2.5 uA Pre-Biased Slice [W = 58.00 x H = 40.00 um] ---
# .subckt cpg_unit up dn en vbp_cp vbn_cp vctrl v_dum vdd vss
proc build_cpg_unit {} {
    cellname create cpg_unit
    load cpg_unit
    set W  58.00
    set yG 22.00

    # --- Row A (Y = 0.00..16.80): Analog current sources, steering switches & clamps ---
    # Inset ptap/ntap by 0.20 um from left/right edges so tiled abutting slices have >= 0.40 um diff/li clearance!
    sky_draw_tap ptap 0.20  0.00 [expr {$W-0.20}]  0.48
    sky_rect metal1   0.20  0.04 [expr {$W-0.20}]  0.44
    sky_rect metal2   0.00  0.04 $W  0.44
    foreach xv {0.50 19.00 38.00 57.50} { sky_via_m1_m2 $xv 0.24 }

    sky_draw_tap ntap 0.20 16.32 [expr {$W-0.20}] 16.80
    sky_rect metal1   0.20 16.36 [expr {$W-0.20}] 16.76
    sky_rect metal2   0.00 16.36 $W 16.76
    foreach xv {0.50 19.00 38.00 57.50} { sky_via_m1_m2 $xv 16.56 }
    sky_rect nwell -0.25 11.95 [expr {$W+0.25}] 17.00

    # PMOS (Y=12.20, gate bot): wp=2.76/l=2.0, sw/dm=2.0/0.18, pclamp=1.2/0.15
    set m_iup   [sky_draw_fet pfet  3.60 12.20 2.76 2.00 1 bot]
    set m_sw_up [sky_draw_fet pfet 12.00 12.20 2.00 0.18 1 bot]
    set m_dm_up [sky_draw_fet pfet 18.60 12.20 2.00 0.18 1 bot]
    set m_pc    [sky_draw_fet pfet 42.60 12.20 1.20 0.15 1 bot]

    # NMOS (Y=2.60, gate top): wn=1.00/l=2.0, sw/dm=1.0/0.18, nclamp=1.0/0.15
    set m_idn   [sky_draw_fet nfet  3.60  2.60 1.00 2.00 1 top]
    set m_sw_dn [sky_draw_fet nfet 12.00  2.60 1.00 0.18 1 top]
    set m_dm_dn [sky_draw_fet nfet 18.60  2.60 1.00 0.18 1 top]
    set m_nc    [sky_draw_fet nfet 50.60  2.60 1.00 0.15 1 top]

    foreach dev [list $m_iup $m_pc] {
        sky_wire metal1 0.34 [list [list [dict get $dev sx] [dict get $dev sy]] [list [dict get $dev sx] 16.56]]
    }
    foreach dev [list $m_idn $m_nc] {
        sky_wire metal1 0.34 [list [list [dict get $dev sx] [dict get $dev sy]] [list [dict get $dev sx]  0.24]]
    }

    # Internal current nodes n_up (M2 Y=15.55) & n_dn (M2 Y=1.25)
    foreach {cur_d sw_d dm_d yn} [list $m_iup $m_sw_up $m_dm_up 15.55  $m_idn $m_sw_dn $m_dm_dn 1.25] {
        set xd  [dict get $cur_d dx]; set yd  [dict get $cur_d dy]
        set xs1 [dict get $sw_d  sx]; set ys1 [dict get $sw_d  sy]
        set xs2 [dict get $dm_d  sx]; set ys2 [dict get $dm_d  sy]
        sky_via_m1_m2 $xd  $yd;  sky_wire metal2 0.26 [list [list $xd  $yd]  [list $xd  $yn] [list $xs2 $yn]]
        sky_via_m1_m2 $xs1 $ys1; sky_wire metal2 0.26 [list [list $xs1 $ys1] [list $xs1 $yn]]
        sky_via_m1_m2 $xs2 $ys2; sky_wire metal2 0.26 [list [list $xs2 $ys2] [list $xs2 $yn]]
    }

    # --- Row B (Y = 22.00..33.40): Per-slice digital switch-gating & bias TGs ---
    # Every inter-cell gap >= 3.6 um so all external M3 drops stay >= 0.8 um outside child cells & >= 1.2 um apart!
    m2_pc cpg_inv   xien    2.00 $yG  ;#  2.0.. 5.2
    m2_pc cpg_nand2 xn_up   9.60 $yG  ;#  9.6..15.2
    m2_pc cpg_inv   xi_up  17.80 $yG  ;# 17.8..21.0
    m2_pc cpg_nand2 xn_dn  25.20 $yG  ;# 25.2..30.8
    m2_pc cpg_inv   xi_dn  33.40 $yG  ;# 33.4..36.6
    m2_pc cpg_tg    xtg_bp 41.60 $yG  ;# 41.6..45.8
    m2_pc cpg_tg    xtg_bn 50.60 $yG  ;# 50.6..54.8

    sky_rect metal2 0.00 [expr {$yG+ 0.04}] $W [expr {$yG+ 0.44}]
    sky_rect metal2 0.00 [expr {$yG+10.96}] $W [expr {$yG+11.36}]
    sky_rect nwell -0.25 [expr {$yG+ 8.15}] [expr {$W+0.25}] [expr {$yG+11.60}]

    # Tie Row A & Row B power rails via vertical M3 straps at X=0.45 (VSS) & X=57.55 (VDD)
    sky_via_m2_m3 0.45 0.24; sky_via_m2_m3 0.45 [expr {$yG+0.24}]
    sky_wire metal3 0.44 [list [list 0.45 0.24] [list 0.45 [expr {$yG+0.24}]]]
    sky_via_m2_m3 57.55 16.56; sky_via_m2_m3 57.55 [expr {$yG+11.16}]
    sky_wire metal3 0.44 [list [list 57.55 16.56] [list 57.55 [expr {$yG+11.16}]]]

    # --- Shared Horizontal Abutment Buses (0.00..W so adjacent tiled slices auto-connect!) ---
    # 1) vctrl (M2 Y=7.05) & v_dum (M2 Y=6.05)
    sky_wire metal2 0.28 [list [list 0.00 7.05] [list $W 7.05]]
    sky_wire metal2 0.28 [list [list 0.00 6.05] [list $W 6.05]]
    foreach dv [list $m_sw_up $m_sw_dn] {
        drop_m3_to_m2 [dict get $dv dx] [dict get $dv dy] 7.05
    }
    foreach dv [list $m_dm_up $m_dm_dn] {
        drop_m3_to_m2 [dict get $dv dx] [dict get $dv dy] 6.05
    }

    # 2) Top M4 shared abutment buses: up(35.0), dn(36.2), vbp_cp(37.4), vbn_cp(38.6)
    set t_up   35.00
    set t_dn   36.20
    set t_vbp  37.40
    set t_vbn  38.60
    foreach trk [list $t_up $t_dn $t_vbp $t_vbn] {
        sky_wire metal4 0.40 [list [list 0.00 $trk] [list $W $trk]]
    }
    ca_hv  9.80 [expr {$yG+4.10}]  8.60 $t_up
    ca_hv 25.40 [expr {$yG+4.10}] 24.20 $t_dn
    ca_hv 41.80 [expr {$yG+4.10}] 40.60 $t_vbp
    ca_hv 50.80 [expr {$yG+4.10}] 49.60 $t_vbn

    # --- Inter-Row Local Control Buses (M4 between Row A and Row B: Y=18.20..20.60) ---
    set t_enb 19.20
    set t_en  20.60

    ca_hv  2.20 [expr {$yG+4.10}]  1.40 $t_en   ;# xien.a
    ca_hv  9.80 [expr {$yG+4.95}]  7.20 $t_en   ;# xn_up.b
    ca_hv 25.40 [expr {$yG+4.95}] 23.00 $t_en   ;# xn_dn.b
    ca_hv 41.80 [expr {$yG+4.95}] 39.20 $t_en   ;# xtg_bp.enn
    ca_hv 50.80 [expr {$yG+4.95}] 48.40 $t_en   ;# xtg_bn.enn
    sky_via_m1_m2 [dict get $m_pc gx] [dict get $m_pc gy]
    ca_hv [dict get $m_pc gx] [dict get $m_pc gy] 42.00 $t_en  ;# m_pc.G (42.00 vs 46.60 vbp_k = 4.6 um!)
    sky_wire metal4 0.40 [list [list 1.40 $t_en] [list 48.40 $t_en]]

    # enb: xien.y(5.00) -> step OUTSIDE xien to col 5.80 (1.40 um clear of 7.20!)
    ca_hv  5.00 [expr {$yG+6.65}]  5.80 $t_enb  ;# xien.y
    ca_hv 41.80 [expr {$yG+5.80}] 38.00 $t_enb  ;# xtg_bp.enp (38.0 vs 39.2 = 1.20 um)
    ca_hv 50.80 [expr {$yG+5.80}] 47.20 $t_enb  ;# xtg_bn.enp (47.2 vs 48.4 = 1.20 um)
    # m_nc.G: jog M1 west to 49.40 (1.9 um clear of m_nc.dx at 51.3!) then up M3 to t_enb!
    sky_wire metal1 0.24 [list [list [dict get $m_nc gx] [dict get $m_nc gy]] [list 49.40 [dict get $m_nc gy]]]
    sky_via_m1_m2 49.40 [dict get $m_nc gy]
    ca_hv 49.40 [dict get $m_nc gy] 49.40 $t_enb
    sky_wire metal4 0.40 [list [list 5.80 $t_enb] [list 49.40 $t_enb]]

    # --- Local Gate-to-Switch Connections (ZERO M3 overlap with NMOS drains!) ---
    # 1) upb_k: xn_up.y(15.00) -> col 16.40 -> xi_up.a(18.00) & down M3 to M2 Y=10.60 -> m_sw_up.G
    sky_wire metal2 0.22 [list [list 15.00 [expr {$yG+6.65}]] [list 16.40 [expr {$yG+6.65}]]]
    m2_tap_m2_m3 16.40 [expr {$yG+4.10}] [expr {$yG+6.65}]
    sky_wire metal2 0.22 [list [list 16.40 [expr {$yG+4.10}]] [list 18.00 [expr {$yG+4.10}]]]
    sky_via_m2_m3 16.40 10.60
    sky_wire metal3 0.36 [list [list 16.40 10.60] [list 16.40 [expr {$yG+4.10}]]]
    sky_via_m1_m2 [dict get $m_sw_up gx] [dict get $m_sw_up gy]
    sky_wire metal2 0.22 [list [list [dict get $m_sw_up gx] [dict get $m_sw_up gy]] [list [dict get $m_sw_up gx] 10.60] [list 16.40 10.60]]

    # 2) up_k: xi_up.y(20.80) -> step OUTSIDE xi_up to col 21.60 -> down M3 to M2 Y=9.75 -> m_dm_up.G!
    sky_wire metal2 0.22 [list [list 20.80 [expr {$yG+6.65}]] [list 21.60 [expr {$yG+6.65}]]]
    sky_via_m2_m3 21.60 [expr {$yG+6.65}]; sky_via_m2_m3 21.60 9.75
    sky_wire metal3 0.36 [list [list 21.60 9.75] [list 21.60 [expr {$yG+6.65}]]]
    sky_via_m1_m2 [dict get $m_dm_up gx] [dict get $m_dm_up gy]
    sky_wire metal2 0.22 [list [list [dict get $m_dm_up gx] [dict get $m_dm_up gy]] [list [dict get $m_dm_up gx] 9.75] [list 21.60 9.75]]

    # 3) dnb_k: xn_dn.y(30.60) -> col 32.00 -> xi_dn.a(33.60) & down M3 to M2 Y=8.90 -> m_dm_dn.G (jog M1 west to 17.40, 1.9 um clear of m_dm_dn.dx!)
    sky_wire metal2 0.22 [list [list 30.60 [expr {$yG+6.65}]] [list 32.00 [expr {$yG+6.65}]]]
    m2_tap_m2_m3 32.00 [expr {$yG+4.10}] [expr {$yG+6.65}]
    sky_wire metal2 0.22 [list [list 32.00 [expr {$yG+4.10}]] [list 33.60 [expr {$yG+4.10}]]]
    sky_via_m2_m3 32.00 8.90
    sky_wire metal3 0.36 [list [list 32.00 8.90] [list 32.00 [expr {$yG+4.10}]]]
    sky_wire metal1 0.24 [list [list [dict get $m_dm_dn gx] [dict get $m_dm_dn gy]] [list 17.40 [dict get $m_dm_dn gy]]]
    drop_m3_to_m2 17.40 [dict get $m_dm_dn gy] 8.90
    sky_wire metal2 0.22 [list [list 17.40 8.90] [list 32.00 8.90]]

    # 4) dn_k: xi_dn.y(36.40) -> step OUTSIDE xi_dn to col 37.00 (1.00 um clear of enb 38.00!)
    sky_wire metal2 0.22 [list [list 36.40 [expr {$yG+6.65}]] [list 37.00 [expr {$yG+6.65}]]]
    sky_via_m2_m3 37.00 [expr {$yG+6.65}]; sky_via_m2_m3 37.00 8.05
    sky_wire metal3 0.36 [list [list 37.00 8.05] [list 37.00 [expr {$yG+6.65}]]]
    sky_wire metal1 0.24 [list [list [dict get $m_sw_dn gx] [dict get $m_sw_dn gy]] [list 10.80 [dict get $m_sw_dn gy]]]
    drop_m3_to_m2 10.80 [dict get $m_sw_dn gy] 8.05
    sky_wire metal2 0.22 [list [list 10.80 8.05] [list 37.00 8.05]]

    # 5) vbp_k: xtg_bp.b(45.60) -> step OUTSIDE xtg_bp to col 46.20 -> M4 Y=17.80 -> col 3.80 (m_iup.G) & col 46.20 (m_pc.D)!
    set t_vbpk 17.80
    ca_hv 45.60 [expr {$yG+6.65}] 46.20 $t_vbpk
    sky_via_m1_m2 [dict get $m_pc dx] [dict get $m_pc dy]
    ca_hv [dict get $m_pc dx] [dict get $m_pc dy] 46.20 $t_vbpk
    sky_via_m1_m2 [dict get $m_iup gx] [dict get $m_iup gy]
    ca_hv [dict get $m_iup gx] [dict get $m_iup gy] 3.80 $t_vbpk
    sky_wire metal4 0.36 [list [list 3.80 $t_vbpk] [list 46.20 $t_vbpk]]

    # 6) vbn_k: xtg_bn.b(54.60) -> step OUTSIDE xtg_bn to col 55.60 -> M2 Y=5.00 -> m_idn.G & m_nc.D!
    sky_wire metal2 0.22 [list [list 54.60 [expr {$yG+6.65}]] [list 55.60 [expr {$yG+6.65}]]]
    sky_via_m2_m3 55.60 [expr {$yG+6.65}]; sky_via_m2_m3 55.60 5.00
    sky_wire metal3 0.36 [list [list 55.60 5.00] [list 55.60 [expr {$yG+6.65}]]]
    sky_via_m1_m2 [dict get $m_nc dx] [dict get $m_nc dy]
    sky_wire metal2 0.22 [list [list [dict get $m_nc dx] [dict get $m_nc dy]] [list [dict get $m_nc dx] 5.00]]
    sky_via_m1_m2 [dict get $m_idn gx] [dict get $m_idn gy]
    sky_wire metal2 0.22 [list [list [dict get $m_idn gx] [dict get $m_idn gy]] [list [dict get $m_idn gx] 5.00] [list 55.60 5.00]]

    # Pin Labels (.subckt cpg_unit up dn en vbp_cp vbn_cp vctrl v_dum vdd vss)
    sky_label metal4 up      0.40 $t_up  1
    sky_label metal4 dn      0.40 $t_dn  2
    sky_label metal4 en      1.40 $t_en  3
    sky_label metal4 vbp_cp  0.40 $t_vbp 4
    sky_label metal4 vbn_cp  0.40 $t_vbn 5
    sky_label metal2 vctrl   0.40  7.05  6
    sky_label metal2 v_dum   0.40  6.05  7
    sky_label metal2 vdd    57.55 16.56  8
    sky_label metal2 vss     0.45  0.24  9
    save cpg_unit
    m2_check_drc cpg_unit
}

# --- 4. Top-Level Analog Array: cp_dem_array [W = 244.0 x H = 118.0 um] ---
# .subckt cp_dem_array up dn en0 en1 en2 en3 en4 en5 en6 en7 vctrl vdd vss
proc build_cp_dem_array {} {
    cellname create cp_dem_array
    load cp_dem_array
    set W   244.00
    set H   118.00
    set xA    6.00
    set yB    2.00
    set yR0  26.00
    set yR1  72.00

    # Bottom Row (Y=2..20.6): cpg_bias + cpg_buf
    m2_pc cpg_bias xbias  10.00 $yB  ;# X = 10.0..48.6
    m2_pc cpg_buf  xbuf   60.00 $yB  ;# X = 60.0..129.0

    # 4-col x 2-row tiled identical cpg_unit slices (pitch 58.00 -> X = 6.0..238.0!)
    for {set c 0} {$c < 4} {incr c} {
        set xc [expr {$xA + $c * 58.00}]
        m2_pc cpg_unit xbr$c              $xc $yR0
        m2_pc cpg_unit xbr[expr {$c + 4}] $xc $yR1
    }

    # --- Outer P-Tap Guard Ring (AVSS) ---
    sky_draw_tap ptap -0.80 -0.80 [expr {$W+0.80}] -0.32
    sky_draw_tap ptap -0.80 [expr {$H+0.32}] [expr {$W+0.80}] [expr {$H+0.80}]
    sky_draw_tap ptap -0.80 -0.80 -0.32 [expr {$H+0.80}]
    sky_draw_tap ptap [expr {$W+0.32}] -0.80 [expr {$W+0.80}] [expr {$H+0.80}]
    sky_rect metal2 -0.76 -0.76 [expr {$W+0.76}] -0.36
    sky_rect metal2 -0.76 [expr {$H+0.36}] [expr {$W+0.76}] [expr {$H+0.76}]
    foreach xv {1.40 122.00 242.40} {
        sky_via_m1_m2 $xv -0.56; sky_via_m1_m2 $xv [expr {$H+0.56}]
    }

    # --- Continuous Power Rails (AVSS trunk X=1.40, AVDD trunk X=242.40) ---
    sky_rect metal2 1.10 2.04 242.80 2.44
    sky_via_m2_m3 1.40 2.24; sky_via_m2_m3 1.40 -0.56; sky_via_m2_m3 1.40 [expr {$H+0.56}]
    foreach yv [list [expr {$yR0+0.24}] [expr {$yR0+22.24}] [expr {$yR1+0.24}] [expr {$yR1+22.24}]] {
        sky_rect metal2 1.10 [expr {$yv-0.20}] 6.60 [expr {$yv+0.20}]
        sky_via_m2_m3 1.40 $yv
    }
    sky_wire metal3 0.60 [list [list 1.40 -0.56] [list 1.40 [expr {$H+0.56}]]]

    # AVDD right trunk at X=242.40
    sky_wire metal2 0.40 [list [list 48.00 18.56] [list 54.00 18.56] [list 54.00 20.36] [list 242.70 20.36]]
    sky_via_m2_m3 242.40 20.36
    foreach yd [list [expr {$yR0+16.56}] [expr {$yR0+33.16}] [expr {$yR1+16.56}] [expr {$yR1+33.16}]] {
        sky_rect metal2 237.40 [expr {$yd-0.20}] 242.70 [expr {$yd+0.20}]
        sky_via_m2_m3 242.40 $yd
    }
    sky_wire metal3 0.60 [list [list 242.40 20.36] [list 242.40 [expr {$yR1+33.16}]]]

    # --- Inter-Row Shared Signal Trunks (West X=2.8,4.2,5.4; East X=238.8,240.0,241.2) ---
    # 1) up
    sky_via_m3_m4 2.80 [expr {$yR0+35.00}]; sky_via_m3_m4 2.80 [expr {$yR1+35.00}]
    sky_wire metal4 0.40 [list [list 0.60 [expr {$yR0+35.00}]] [list 6.40 [expr {$yR0+35.00}]]]
    sky_wire metal4 0.40 [list [list 2.80 [expr {$yR1+35.00}]] [list 6.40 [expr {$yR1+35.00}]]]
    sky_wire metal3 0.36 [list [list 2.80 [expr {$yR0+35.00}]] [list 2.80 [expr {$yR1+35.00}]]]

    # 2) dn
    sky_via_m3_m4 4.20 [expr {$yR0+36.20}]; sky_via_m3_m4 4.20 [expr {$yR1+36.20}]
    sky_wire metal4 0.40 [list [list 0.60 [expr {$yR0+36.20}]] [list 6.40 [expr {$yR0+36.20}]]]
    sky_wire metal4 0.40 [list [list 4.20 [expr {$yR1+36.20}]] [list 6.40 [expr {$yR1+36.20}]]]
    sky_wire metal3 0.36 [list [list 4.20 [expr {$yR0+36.20}]] [list 4.20 [expr {$yR1+36.20}]]]

    # 3) vbp_cp (east col 238.80)
    ca_hv 48.40 11.00 51.00 22.40
    sky_wire metal4 0.40 [list [list 51.00 22.40] [list 238.80 22.40]]
    sky_via_m3_m4 238.80 22.40
    sky_via_m3_m4 238.80 [expr {$yR0+37.40}]
    sky_via_m3_m4 238.80 [expr {$yR1+37.40}]
    sky_wire metal3 0.36 [list [list 238.80 22.40] [list 238.80 [expr {$yR1+37.40}]]]
    sky_wire metal4 0.40 [list [list 237.60 [expr {$yR0+37.40}]] [list 238.80 [expr {$yR0+37.40}]]]
    sky_wire metal4 0.40 [list [list 237.60 [expr {$yR1+37.40}]] [list 238.80 [expr {$yR1+37.40}]]]

    # 4) vbn_cp (east col 240.00)
    ca_hv 48.40  9.00 52.40 23.60
    ca_hv 128.80 8.40 130.50 23.60
    sky_wire metal4 0.40 [list [list 52.40 23.60] [list 240.00 23.60]]
    sky_via_m3_m4 240.00 23.60
    sky_via_m3_m4 240.00 [expr {$yR0+38.60}]
    sky_via_m3_m4 240.00 [expr {$yR1+38.60}]
    sky_wire metal3 0.36 [list [list 240.00 23.60] [list 240.00 [expr {$yR1+38.60}]]]
    sky_wire metal4 0.40 [list [list 237.60 [expr {$yR0+38.60}]] [list 240.00 [expr {$yR0+38.60}]]]
    sky_wire metal4 0.40 [list [list 237.60 [expr {$yR1+38.60}]] [list 240.00 [expr {$yR1+38.60}]]]

    # 5) vctrl (east col 241.20 -> right pin 243.40 & xbuf.vin)
    sky_via_m2_m3 241.20 [expr {$yR0+7.05}]; sky_via_m2_m3 241.20 [expr {$yR1+7.05}]
    sky_wire metal2 0.28 [list [list 237.60 [expr {$yR0+7.05}]] [list 243.60 [expr {$yR0+7.05}]]]
    sky_wire metal2 0.28 [list [list 237.60 [expr {$yR1+7.05}]] [list 241.20 [expr {$yR1+7.05}]]]
    sky_wire metal3 0.36 [list [list 241.20 [expr {$yR0+7.05}]] [list 241.20 [expr {$yR1+7.05}]]]
    ca_hv 128.80 9.25 132.00 24.80
    sky_wire metal4 0.40 [list [list 132.00 24.80] [list 241.20 24.80]]
    sky_via_m3_m4 241.20 24.80
    sky_wire metal3 0.36 [list [list 241.20 24.80] [list 241.20 [expr {$yR0+7.05}]]]

    # 6) v_dum (west col 5.40 -> xbuf.vout)
    ca_hv 128.80 11.80 134.00 21.20
    sky_wire metal4 0.40 [list [list 5.40 21.20] [list 134.00 21.20]]
    sky_via_m3_m4 5.40 21.20
    sky_via_m2_m3 5.40 [expr {$yR0+6.05}]; sky_via_m2_m3 5.40 [expr {$yR1+6.05}]
    sky_wire metal3 0.36 [list [list 5.40 21.20] [list 5.40 [expr {$yR1+6.05}]]]
    sky_wire metal2 0.28 [list [list 5.40 [expr {$yR0+6.05}]] [list 6.40 [expr {$yR0+6.05}]]]
    sky_wire metal2 0.28 [list [list 5.40 [expr {$yR1+6.05}]] [list 6.40 [expr {$yR1+6.05}]]]

    # --- Per-Slice Enable Pins (en0..en7) routed cleanly to LEFT EDGE (X = 0.60) on M4 ---
    # Tap at X = xc + 3.20 (1.80 um clear of xien.a [1.40] and 2.60 um clear of xien.y [5.80]!)
    for {set c 0} {$c < 4} {incr c} {
        set xc  [expr {$xA + $c * 58.00}]
        set xtp [expr {$xc + 3.20}]

        set y0  [expr {$yR0 + 20.60}]
        set t0  [expr {66.20 + $c * 1.20}]
        sky_via_m3_m4 $xtp $y0
        sky_wire metal3 0.36 [list [list $xtp $y0] [list $xtp $t0]]
        sky_via_m3_m4 $xtp $t0
        sky_wire metal4 0.40 [list [list 0.60 $t0] [list $xtp $t0]]
        sky_label metal4 en$c 0.60 $t0 [expr {3 + $c}]

        set y1  [expr {$yR1 + 20.60}]
        set t1  [expr {112.20 + $c * 1.20}]
        sky_via_m3_m4 $xtp $y1
        sky_wire metal3 0.36 [list [list $xtp $y1] [list $xtp $t1]]
        sky_via_m3_m4 $xtp $t1
        sky_wire metal4 0.40 [list [list 0.60 $t1] [list $xtp $t1]]
        sky_label metal4 en[expr {$c + 4}] 0.60 $t1 [expr {7 + $c}]
    }

    # Remaining Pin Labels (.subckt cp_dem_array up dn en0..en7 vctrl vdd vss)
    sky_label metal4 up      0.60 [expr {$yR0+35.00}]  1
    sky_label metal4 dn      0.60 [expr {$yR0+36.20}]  2
    sky_label metal2 vctrl 243.40 [expr {$yR0+ 7.05}] 11
    sky_label metal3 vdd   242.40 60.00 12
    sky_label metal3 vss     1.40 60.00 13

    save cp_dem_array
    m2_check_drc cp_dem_array
}

file mkdir layout/cp
cd layout/cp

build_m2_inv   cpg_inv   1.20 0.60 1 1
build_m2_nand2 cpg_nand2 1.20 1.00
build_m2_tg    cpg_tg    1.80 1.00
build_cpg_bias
build_cpg_buf
build_cpg_unit
build_cp_dem_array

writeall force
gds write cp_dem_array.gds

load cp_dem_array
extract all
ext2spice lvs
ext2spice subcircuits top on
ext2spice -o cp_dem_array_lvs.spice

extract all
ext2spice lvs
ext2spice hierarchy off
ext2spice cthresh 0.01
ext2spice rthresh 100
ext2spice subcircuits top on
ext2spice -o cp_dem_array_pex.spice

quit -noprompt
