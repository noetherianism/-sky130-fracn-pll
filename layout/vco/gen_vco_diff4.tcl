# ============================================================================
# Parametric Magic Layout Generator: Rev-4 Complete 4-Stage Differential Ring VCO
#   1. vco_d2s_dummy  (matched capacitive load on stages 1..3)
#   2. vco_d2s        (5T NMOS-input D2S converter + 2-stage CMOS buffer, L_tl=0.50)
#   3. vco_bias       (3-bit binary-weighted coarse bank cb0..cb2 + linearized V-to-I)
#   4. vco_diff4      (2x2 folded symmetric ring + bias + D2S + outer guard ring)
# ============================================================================

source layout/lib/sky130_layout_lib.tcl

proc drop_m3_to_m2 {px py y_trk} {
    sky_via_m1_m2 $px $py
    sky_via_m2_m3 $px $py
    sky_wire metal3 0.32 [list [list $px $py] [list $px $y_trk]]
    sky_via_m2_m3 $px $y_trk
}

proc check_cell_drc {cname} {
    drc catchup
    select top cell
    set cnt [drc list count total]
    puts "=== $cname DRC_COUNT = $cnt ==="
    if {$cnt > 0} {
        foreach item [drc listall why] { puts "  DRC($cname): $item" }
    }
    select clear
    return $cnt
}

# ----------------------------------------------------------------------------
# 1. vco_d2s_dummy (inp inn vdd vss)   [Footprint: 6.20 x 6.00 um]
# ----------------------------------------------------------------------------
proc build_vco_d2s_dummy {} {
    cellname create vco_d2s_dummy
    load vco_d2s_dummy

    set W 6.20
    sky_draw_tap ptap 0.0 0.00 $W 0.48
    sky_rect metal1 0.0 0.04 $W 0.44
    sky_via_m1_m2 0.30 0.24
    sky_via_m1_m2 [expr {$W - 0.30}] 0.24
    sky_rect metal2 0.0 0.04 $W 0.44
    sky_rect metal2 0.0 5.56 $W 5.96

    set d1 [sky_draw_fet nfet 0.60 1.40 1.00 0.18 2 top]
    set d2 [sky_draw_fet nfet 3.60 1.40 1.00 0.18 2 top]

    foreach dev [list $d1 $d2] {
        set dx [dict get $dev dx]; set dy [dict get $dev dy]
        set sx [dict get $dev sx]; set sy [dict get $dev sy]
        sky_wire metal1 0.26 [list [list $sx $sy] [list $sx 0.24]]
        sky_via_m1_m2 $dx $dy
        sky_wire metal2 0.26 [list [list $dx $dy] [list $dx 0.24]]
    }

    set y_inp 3.80
    set y_inn 4.55
    set gx1 [dict get $d1 gx]; set gy1 [dict get $d1 gy]
    set gx2 [dict get $d2 gx]; set gy2 [dict get $d2 gy]

    sky_via_m1_m2 $gx1 $gy1
    sky_wire metal2 0.26 [list [list $gx1 $gy1] [list $gx1 $y_inp] [list 0.15 $y_inp]]
    sky_via_m1_m2 $gx2 $gy2
    sky_wire metal2 0.26 [list [list $gx2 $gy2] [list $gx2 $y_inn] [list 0.15 $y_inn]]

    sky_label metal2 inp 0.20 $y_inp 1
    sky_label metal2 inn 0.20 $y_inn 2
    sky_label metal2 vdd 0.30 5.76   3
    sky_label metal2 vss 0.30 0.24   4

    save vco_d2s_dummy
    check_cell_drc vco_d2s_dummy
}

# ----------------------------------------------------------------------------
# 2. vco_d2s (inp inn out vbn vdd vss)   [Footprint: 17.50 x 13.60 um]
#    Rev-4: m_tl updated to l=0.50 (matches vco_bias len_cur=0.50)
# ----------------------------------------------------------------------------
proc build_vco_d2s {} {
    cellname create vco_d2s
    load vco_d2s

    set W 17.50
    sky_draw_tap ptap 0.0 0.00 $W 0.48
    sky_rect metal1 0.0 0.04 $W 0.44
    sky_via_m1_m2 0.30 0.24
    sky_via_m1_m2 8.75 0.24
    sky_via_m1_m2 [expr {$W - 0.30}] 0.24
    sky_rect metal2 0.0 0.04 $W 0.44

    sky_draw_tap ntap 0.0 13.12 $W 13.60
    sky_rect metal1 0.0 13.16 $W 13.56
    sky_via_m1_m2 0.30 13.36
    sky_via_m1_m2 8.75 13.36
    sky_via_m1_m2 [expr {$W - 0.30}] 13.36
    sky_rect metal2 0.0 13.16 $W 13.56

    sky_rect nwell -0.25 9.75 [expr {$W + 0.25}] 13.80

    # PMOS Row (Y_bot = 10.00 -> gy = 9.44)
    set m_p1    [sky_draw_fet pfet  4.40 10.00 1.50 0.18 2 bot]
    set m_p2    [sky_draw_fet pfet  7.60 10.00 1.50 0.18 2 bot]
    set m_inv1p [sky_draw_fet pfet 10.80 10.00 1.00 0.15 2 bot]
    set m_inv2p [sky_draw_fet pfet 13.60 10.00 1.00 0.15 4 bot]

    # NMOS Row (Y_top = 3.60 -> gy = 4.16)
    set m_tl    [sky_draw_fet nfet  0.50 2.35 1.25 0.50 2 top]
    set m_d1    [sky_draw_fet nfet  4.40 2.60 1.00 0.18 2 top]
    set m_d2    [sky_draw_fet nfet  7.60 2.60 1.00 0.18 2 top]
    set m_inv1n [sky_draw_fet nfet 11.10 2.60 1.00 0.15 1 top]
    set m_inv2n [sky_draw_fet nfet 14.10 2.60 1.00 0.15 2 top]

    foreach dev [list $m_p1 $m_p2 $m_inv1p $m_inv2p] {
        set sx [dict get $dev sx]; set sy [dict get $dev sy]
        sky_wire metal1 0.28 [list [list $sx $sy] [list $sx 13.36]]
    }
    foreach dev [list $m_tl $m_inv1n $m_inv2n] {
        set sx [dict get $dev sx]; set sy [dict get $dev sy]
        sky_wire metal1 0.28 [list [list $sx $sy] [list $sx 0.24]]
    }

    set y_nt 1.15
    foreach dev [list $m_tl $m_d1 $m_d2] term {d s s} {
        set px [dict get $dev ${term}x]; set py [dict get $dev ${term}y]
        sky_via_m1_m2 $px $py
        sky_wire metal2 0.26 [list [list $px $py] [list $px $y_nt]]
    }
    sky_wire metal2 0.28 [list [list [dict get $m_tl dx] $y_nt] [list [dict get $m_d2 sx] $y_nt]]

    set y_vbn 4.95
    set y_inp 5.67
    set y_nm  6.39
    set y_no1 7.11
    set y_inn 7.83
    set y_no2 8.55

    set gx_tl [dict get $m_tl gx]
    sky_via_m1_m2 $gx_tl [dict get $m_tl gy]
    sky_wire metal2 0.26 [list [list 0.15 $y_vbn] [list $gx_tl $y_vbn] [list $gx_tl [dict get $m_tl gy]]]

    set x_d1g [dict get $m_d1 gx]; set y_d1g [dict get $m_d1 gy]
    sky_via_m1_m2 $x_d1g $y_d1g
    sky_wire metal2 0.26 [list [list 0.15 $y_inp] [list $x_d1g $y_inp] [list $x_d1g $y_d1g]]

    set x_d2g [dict get $m_d2 gx]; set y_d2g [dict get $m_d2 gy]
    set x_d2g_m3 7.30
    sky_wire metal1 0.26 [list [list $x_d2g $y_d2g] [list $x_d2g_m3 $y_d2g]]
    sky_wire metal2 0.26 [list [list 0.15 $y_inn] [list $x_d2g_m3 $y_inn]]
    drop_m3_to_m2 $x_d2g_m3 $y_d2g $y_inn

    set x_nm_d 3.95
    sky_wire metal1 0.26 [list [list [dict get $m_d1 dx] [dict get $m_d1 dy]] [list $x_nm_d [dict get $m_d1 dy]]]
    sky_wire metal1 0.26 [list [list [dict get $m_p1 dx] [dict get $m_p1 dy]] [list $x_nm_d [dict get $m_p1 dy]]]
    sky_wire metal2 0.26 [list [list $x_nm_d $y_nm] [list [dict get $m_p2 gx] $y_nm]]
    drop_m3_to_m2 $x_nm_d [dict get $m_d1 dy] $y_nm
    drop_m3_to_m2 $x_nm_d [dict get $m_p1 dy] $y_nm
    drop_m3_to_m2 [dict get $m_p1 gx] [dict get $m_p1 gy] $y_nm
    drop_m3_to_m2 [dict get $m_p2 gx] [dict get $m_p2 gy] $y_nm

    set x_no1_d 9.65
    set x_i1gp [dict get $m_inv1p gx]; set x_i1gn [dict get $m_inv1n gx]
    sky_wire metal1 0.26 [list [list [dict get $m_d2 dx] [dict get $m_d2 dy]] [list $x_no1_d [dict get $m_d2 dy]]]
    sky_wire metal1 0.26 [list [list [dict get $m_p2 dx] [dict get $m_p2 dy]] [list $x_no1_d [dict get $m_p2 dy]]]
    sky_wire metal2 0.26 [list [list $x_no1_d $y_no1] [list [expr {max($x_i1gp,$x_i1gn)}] $y_no1]]
    drop_m3_to_m2 $x_no1_d [dict get $m_d2 dy] $y_no1
    drop_m3_to_m2 $x_no1_d [dict get $m_p2 dy] $y_no1
    drop_m3_to_m2 $x_i1gp [dict get $m_inv1p gy] $y_no1
    drop_m3_to_m2 $x_i1gn [dict get $m_inv1n gy] $y_no1

    set x_no2_d 12.90
    set x_i2gp [dict get $m_inv2p gx]; set x_i2gn [dict get $m_inv2n gx]
    sky_wire metal1 0.26 [list [list [dict get $m_inv1p dx] [dict get $m_inv1p dy]] [list $x_no2_d [dict get $m_inv1p dy]]]
    sky_wire metal1 0.26 [list [list [dict get $m_inv1n dx] [dict get $m_inv1n dy]] [list $x_no2_d [dict get $m_inv1n dy]]]
    sky_wire metal2 0.26 [list [list $x_no2_d $y_no2] [list [expr {max($x_i2gp,$x_i2gn)}] $y_no2]]
    drop_m3_to_m2 $x_no2_d [dict get $m_inv1p dy] $y_no2
    drop_m3_to_m2 $x_no2_d [dict get $m_inv1n dy] $y_no2
    drop_m3_to_m2 $x_i2gp [dict get $m_inv2p gy] $y_no2
    drop_m3_to_m2 $x_i2gn [dict get $m_inv2n gy] $y_no2

    set x_out 17.05
    sky_wire metal1 0.28 [list [list [dict get $m_inv2p dx] [dict get $m_inv2p dy]] [list $x_out [dict get $m_inv2p dy]]]
    sky_wire metal1 0.28 [list [list [dict get $m_inv2n dx] [dict get $m_inv2n dy]] [list $x_out [dict get $m_inv2n dy]]]
    drop_m3_to_m2 $x_out [dict get $m_inv2p dy] $y_no1
    drop_m3_to_m2 $x_out [dict get $m_inv2n dy] $y_no1
    sky_wire metal2 0.28 [list [list $x_out $y_no1] [list [expr {$W - 0.15}] $y_no1]]

    sky_label metal2 inp 0.20 $y_inp 1
    sky_label metal2 inn 0.20 $y_inn 2
    sky_label metal2 out [expr {$W - 0.20}] $y_no1 3
    sky_label metal2 vbn 0.20 $y_vbn 4
    sky_label metal2 vdd 0.30 13.36  5
    sky_label metal2 vss 0.30 0.24   6

    save vco_d2s
    check_cell_drc vco_d2s
}

# ----------------------------------------------------------------------------
# 3. Rev-4 vco_bias (vctrl cb0 cb1 cb2 vbp vbn vdd vss)  [74.00 x 22.00 um]
# ----------------------------------------------------------------------------
proc build_vco_bias {} {
    cellname create vco_bias
    load vco_bias

    set W 74.00
    set H 22.00
    sky_draw_tap ptap 0.0 0.00 $W 0.48
    sky_rect metal1 0.0 0.04 $W 0.44
    foreach xv {0.30 18.00 37.00 56.00 73.70} { sky_via_m1_m2 $xv 0.24 }
    sky_rect metal2 0.0 0.04 $W 0.44

    sky_draw_tap ntap 0.0 21.52 $W 22.00
    sky_rect metal1 0.0 21.56 $W 21.96
    foreach xv {0.30 18.00 37.00 56.00 73.70} { sky_via_m1_m2 $xv 21.76 }
    sky_rect metal2 0.0 21.56 $W 21.96

    # Shared NWELL for PMOS section (X >= 9.40) + top ntap
    sky_rect nwell 9.40 16.15 [expr {$W + 0.25}] 22.20

    # --- Left Section: Two real Sky130 sky130_fd_pr__res_xhigh_po_1p41 ---
    set r_min [sky_place_xhigh_res xr_min 2.10 11.00 3.20]
    set r_v2i [sky_place_xhigh_res xr_v2i 5.90 11.00 2.20]
    foreach r [list $r_min $r_v2i] {
        set bx [dict get $r bx]; set by [dict get $r by]
        sky_wire metal1 0.30 [list [list $bx $by] [list $bx 0.24]]
    }

    # --- PMOS Row (Y_bot = 16.40, wf=4.00 -> 16.40..20.40, gy = 15.84) ---
    set m_pref [sky_draw_fet pfet 10.00 16.40 4.00 0.50 8 bot]
    set m_pmir [sky_draw_fet pfet 66.80 16.40 4.00 0.50 4 bot]

    # --- NMOS Row (Y_top = 5.60 -> gy = 6.16) ---
    set m_nmref  [sky_draw_fet nfet  9.20 2.60 3.00 0.80 4 top]
    set m_nmmir  [sky_draw_fet nfet 16.00 2.60 3.00 0.80 2 top]
    set m_cb0_cs [sky_draw_fet nfet 20.20 4.10 1.50 0.80 2 top]
    set m_cb0_sw [sky_draw_fet nfet 24.40 1.60 4.00 0.18 2 top]
    set m_cb1_cs [sky_draw_fet nfet 27.60 4.10 1.50 0.80 4 top]
    set m_cb1_sw [sky_draw_fet nfet 34.40 1.60 4.00 0.18 4 top]
    set m_cb2_cs [sky_draw_fet nfet 38.80 4.10 1.50 0.80 8 top]
    set m_cb2_sw [sky_draw_fet nfet 50.80 1.60 4.00 0.18 8 top]
    set m_v2i    [sky_draw_fet nfet 57.80 2.60 3.00 0.50 8 top]
    set m_nref   [sky_draw_fet nfet 67.80 3.60 2.00 0.50 4 top]

    # Power connections
    foreach dev [list $m_pref $m_pmir] {
        set sx [dict get $dev sx]; set sy [dict get $dev sy]
        sky_wire metal1 0.34 [list [list $sx $sy] [list $sx 21.76]]
    }
    foreach dev [list $m_nmref $m_nmmir $m_cb0_cs $m_cb1_cs $m_cb2_cs $m_nref] {
        set sx [dict get $dev sx]; set sy [dict get $dev sy]
        sky_wire metal1 0.32 [list [list $sx $sy] [list $sx 0.24]]
    }

    # Internal cascode links n_cb0, n_cb1, n_cb2: cbk_cs.D -> cbk_sw.S at Y = 1.15 on met2
    foreach {cs sw} [list $m_cb0_cs $m_cb0_sw  $m_cb1_cs $m_cb1_sw  $m_cb2_cs $m_cb2_sw] {
        set x1 [dict get $cs dx]; set y1 [dict get $cs dy]
        set x2 [dict get $sw sx]; set y2 [dict get $sw sy]
        sky_via_m1_m2 $x1 $y1
        sky_via_m1_m2 $x2 $y2
        sky_wire metal2 0.28 [list [list $x1 $y1] [list $x1 1.15] [list $x2 1.15] [list $x2 $y2]]
    }

    # Xr_min.R1 -> VDD (21.76) on met2; Xr_v2i.R2 -> VSS (0.24) on met2
    set rm1x [dict get $r_min r1x]; set rm1y [dict get $r_min r1y]
    sky_via_m1_m2 $rm1x $rm1y
    sky_wire metal2 0.30 [list [list $rm1x $rm1y] [list $rm1x 21.76]]
    set rv2x [dict get $r_v2i r2x]; set rv2y [dict get $r_v2i r2y]
    sky_via_m1_m2 $rv2x $rv2y
    sky_wire metal2 0.30 [list [list $rv2x $rv2y] [list $rv2x 0.24]]

    # 8 Horizontal Channel Tracks on met2 (Y = 7.20 .. 14.20, generous 1.00 um pitch!)
    set y_vbn    7.20
    set y_v2is   8.20
    set y_nmin   9.20
    set y_cb0   10.20
    set y_cb1   11.20
    set y_cb2   12.20
    set y_vctrl 13.20
    set y_vbp   14.20

    # 1) n_v2i_s: Xr_v2i.R1 -> east to X=7.80 (clear of Xr_v2i.R2!) -> down to y_v2is -> X=57.10 -> m_v2i.S
    set rv1x [dict get $r_v2i r1x]; set rv1y [dict get $r_v2i r1y]
    sky_via_m1_m2 $rv1x $rv1y
    set x_v2is [dict get $m_v2i sx]; set y_v2is_s [dict get $m_v2i sy]
    sky_wire metal2 0.28 [list [list $rv1x $rv1y] [list 7.80 $rv1y] [list 7.80 $y_v2is] [list 57.10 $y_v2is]]
    sky_via_m2_m3 57.10 $y_v2is
    sky_wire metal3 0.32 [list [list 57.10 $y_v2is] [list 57.10 $y_v2is_s]]
    sky_via_m2_m3 57.10 $y_v2is_s
    sky_via_m1_m2 57.10 $y_v2is_s
    sky_wire metal1 0.28 [list [list 57.10 $y_v2is_s] [list $x_v2is $y_v2is_s]]

    # 2) n_nmin: Xr_min.R2 -> met3 down to y=2.10 -> x=9.40 -> y_nmin -> gates of nmref, nmmir, cb0..2_cs
    set rm2x [dict get $r_min r2x]; set rm2y [dict get $r_min r2y]
    sky_via_m1_m2 $rm2x $rm2y
    sky_via_m2_m3 $rm2x $rm2y
    sky_wire metal3 0.32 [list [list $rm2x $rm2y] [list $rm2x 2.10] [list 9.40 2.10] [list 9.40 $y_nmin]]
    sky_via_m2_m3 9.40 $y_nmin
    set x_cb2g [dict get $m_cb2_cs gx]
    sky_wire metal2 0.26 [list [list 9.40 $y_nmin] [list $x_cb2g $y_nmin]]
    drop_m3_to_m2 9.40 [dict get $m_nmref dy] $y_nmin
    foreach dev [list $m_nmref $m_nmmir $m_cb0_cs $m_cb1_cs $m_cb2_cs] {
        drop_m3_to_m2 [dict get $dev gx] [dict get $dev gy] $y_nmin
    }

    # 3) Control inputs (cb0, cb1, cb2, vctrl): left pins on met3 -> drop to met2 at X = 11.40 -> gates!
    foreach {ytrk dev} [list $y_cb0 $m_cb0_sw  $y_cb1 $m_cb1_sw  $y_cb2 $m_cb2_sw  $y_vctrl $m_v2i] {
        set xg [dict get $dev gx]; set yg [dict get $dev gy]
        sky_wire metal3 0.32 [list [list 0.15 $ytrk] [list 11.40 $ytrk]]
        sky_via_m2_m3 11.40 $ytrk
        sky_wire metal2 0.28 [list [list 11.40 $ytrk] [list $xg $ytrk]]
        drop_m3_to_m2 $xg $yg $ytrk
    }

    # 4) vbp: m_pref.D (10.20 direct!), m_pref.G, m_pmir.G,
    #         plus jogged NMOS drains (jog left on met1 -> >1.0 um clear of their own gates!)
    set x_pref_d [dict get $m_pref dx]
    drop_m3_to_m2 $x_pref_d [dict get $m_pref dy] $y_vbp
    drop_m3_to_m2 [dict get $m_pref gx] [dict get $m_pref gy] $y_vbp
    drop_m3_to_m2 [dict get $m_pmir gx] [dict get $m_pmir gy] $y_vbp
    foreach {dev xj} [list $m_nmmir 15.60  $m_cb0_sw 23.80  $m_cb1_sw 33.80  $m_cb2_sw 50.00  $m_v2i 58.60] {
        set dx [dict get $dev dx]; set dy [dict get $dev dy]
        sky_wire metal1 0.28 [list [list $dx $dy] [list $xj $dy]]
        drop_m3_to_m2 $xj $dy $y_vbp
    }
    sky_wire metal2 0.30 [list [list $x_pref_d $y_vbp] [list [expr {$W - 0.15}] $y_vbp]]

    # 5) vbn: m_pmir.D (jog left to 66.20), m_nref.D (direct at 68.00!), m_nref.G (met2 only!) -> right pin!
    set x_pmir_d 66.20
    sky_wire metal1 0.28 [list [list [dict get $m_pmir dx] [dict get $m_pmir dy]] [list $x_pmir_d [dict get $m_pmir dy]]]
    drop_m3_to_m2 $x_pmir_d [dict get $m_pmir dy] $y_vbn
    drop_m3_to_m2 [dict get $m_nref dx] [dict get $m_nref dy] $y_vbn
    set x_nref_g [dict get $m_nref gx]; set y_nref_g [dict get $m_nref gy]
    sky_via_m1_m2 $x_nref_g $y_nref_g
    sky_wire metal2 0.26 [list [list $x_nref_g $y_nref_g] [list $x_nref_g $y_vbn]]
    sky_wire metal2 0.28 [list [list $x_pmir_d $y_vbn] [list [expr {$W - 0.15}] $y_vbn]]

    # .subckt vco_bias vctrl cb0 cb1 cb2 vbp vbn vdd vss
    sky_label metal3 vctrl 0.25 $y_vctrl 1
    sky_label metal3 cb0   0.25 $y_cb0   2
    sky_label metal3 cb1   0.25 $y_cb1   3
    sky_label metal3 cb2   0.25 $y_cb2   4
    sky_label metal2 vbp   [expr {$W - 0.20}] $y_vbp 5
    sky_label metal2 vbn   [expr {$W - 0.20}] $y_vbn 6
    sky_label metal2 vdd   0.30 21.76 7
    sky_label metal2 vss   0.30  0.24 8

    save vco_bias
    check_cell_drc vco_bias
}

# ----------------------------------------------------------------------------
# 4. Rev-4 vco_diff4 Top-Level (vctrl cb0 cb1 cb2 clk_out i_p i_n q_p q_n vdd vss)
#    Footprint: [-0.8 .. 193.0, -0.8 .. 57.0] -> 193.8 x 57.8 um (fits right above CP!)
# ----------------------------------------------------------------------------
proc build_vco_diff4 {} {
    cellname create vco_diff4
    load vco_diff4

    proc place_cell {cname inst x y {flip 0}} {
        sky_box $x $y $x $y
        getcell $cname child 0 0
        identify $inst
        if {$flip} { sideways }
    }

    # Shift everything right of Xbias by DX = +42.0 um (Xbias=74.0 vs 32.4), and stages are 42.0 wide!
    # Xbias : (  2.0, 19.0) [  2.0 ..  76.0, 19.0 .. 39.8]
    # Xdum2 : ( 70.0,  9.0) [ 70.0 ..  76.2,  9.0 .. 15.0] (flipped R->L -> pins at X=76.0!)
    # Xstg3 : ( 82.0,  9.0) [ 82.0 .. 124.0,  9.0 .. 26.6] (normal L->R)
    # Xstg4 : (127.0,  9.0) [127.0 .. 169.0,  9.0 .. 26.6] (normal L->R)
    # Xdum3 : (122.4,  1.4) [122.4 .. 128.6,  1.4 ..  7.4]
    # Xd2s  : (173.0, 11.0) [173.0 .. 190.5, 11.0 .. 24.6]
    # Xstg2 : ( 82.0, 30.0) [ 82.0 .. 124.0, 30.0 .. 47.6] (flipped R->L)
    # Xstg1 : (127.0, 30.0) [127.0 .. 169.0, 30.0 .. 47.6] (flipped R->L)
    # Xdum1 : (122.4, 49.2) [122.4 .. 128.6, 49.2 .. 55.2]
    place_cell vco_bias       xbias   2.0 19.0 0
    place_cell vco_d2s_dummy  xdum2  70.0  9.0 1
    place_cell vco_d2s_dummy  xdum3 122.4  1.4 0
    place_cell vco_delay_cell xstg3  82.0  9.0 0
    place_cell vco_delay_cell xstg4 127.0  9.0 0
    place_cell vco_d2s        xd2s  173.0 11.0 0
    place_cell vco_delay_cell xstg2  82.0 30.0 1
    place_cell vco_delay_cell xstg1 127.0 30.0 1
    place_cell vco_d2s_dummy  xdum1 122.4 49.2 0

    proc m2_to_m3 {x y} { sky_via_m2_m3 $x $y }

    # --- 1. Outer P-Tap Substrate Guard Ring (VSS): [-0.8 .. 192.4, -0.8 .. 57.0] ---
    set XR 192.40
    sky_draw_tap ptap -0.80 -0.80 $XR -0.32
    sky_draw_tap ptap -0.80 56.52 $XR 57.00
    sky_draw_tap ptap -0.80 -0.80 -0.32 57.00
    sky_draw_tap ptap [expr {$XR - 0.48}] -0.80 $XR 57.00
    foreach xv {0.20 65.0 130.0 191.0} {
        sky_via_m1_m2 $xv -0.56
        sky_via_m1_m2 $xv 56.76
    }
    sky_rect metal2 -0.76 -0.76 [expr {$XR - 0.04}] -0.36
    sky_rect metal2 -0.76 56.56 [expr {$XR - 0.04}] 56.96

    # --- 2. Power Distribution (VDD & VSS) ---
    # VSS horizontal rails: Xdum3=1.64, RowBot/Xdum2=9.24, Xd2s=11.24, Xbias=19.24, RowTop=30.24, Xdum1=49.44
    sky_rect metal2   0.40  1.44 128.80  1.84
    sky_rect metal2   0.40  9.04 191.60  9.44
    sky_rect metal2 190.20 11.04 191.60 11.44
    sky_rect metal2   0.40 19.04   2.30 19.44
    sky_rect metal2  81.80 30.04 191.60 30.44
    sky_rect metal2   0.40 49.24 128.80 49.64

    sky_wire metal3 0.50 [list [list 0.60 -0.56] [list 0.60 56.76]]
    foreach yv {-0.56 1.64 9.24 19.24 49.44 56.76} { m2_to_m3 0.60 $yv }

    sky_wire metal3 0.50 [list [list 191.20 -0.56] [list 191.20 56.76]]
    foreach yv {-0.56 9.24 11.24 30.24 56.76} { m2_to_m3 191.20 $yv }

    # VDD horizontal rails: Xdum3=7.16, Xdum2=14.76, Xd2s=24.36, RowBot=26.36, Xbias=40.76, RowTop=47.36, Xdum1=54.96
    sky_rect metal2  77.00  6.96 128.80  7.36
    sky_rect metal2  75.90 14.56  77.45 14.96
    sky_rect metal2  77.00 26.16 173.80 26.56
    sky_rect metal2  75.90 40.56  77.45 40.96
    sky_rect metal2  77.00 47.16 169.30 47.56
    sky_rect metal2  77.00 54.76 128.80 55.16
    sky_wire metal3 0.50 [list [list 173.40 24.36] [list 173.40 26.36]]
    m2_to_m3 173.40 24.36; m2_to_m3 173.40 26.36

    # Central vertical VDD trunk (X = 77.20, met3)
    sky_wire metal3 0.50 [list [list 77.20 7.16] [list 77.20 54.96]]
    foreach yv {7.16 14.76 26.36 40.76 47.36 54.96} { m2_to_m3 77.20 $yv }

    # --- 3. Bias Routing: vbp & vbn ---
    # Xbias pins (Y0=19.0): vbp @ (75.80, 33.20), vbn @ (75.80, 26.20)
    sky_wire metal2 0.26 [list [list 123.80 18.11] [list 127.20 18.11]]
    sky_wire metal2 0.26 [list [list 123.80 17.39] [list 127.20 17.39]]
    sky_wire metal2 0.26 [list [list 123.80 39.11] [list 127.20 39.11]]
    sky_wire metal2 0.26 [list [list 123.80 38.39] [list 127.20 38.39]]

    # Vertical met3 bias feeders in gap [76.2..82.0]: vbp @ X=78.20, vbn @ X=79.10
    sky_wire metal2 0.26 [list [list 75.80 33.20] [list 78.20 33.20]]
    sky_wire metal2 0.26 [list [list 78.20 18.11] [list 82.20 18.11]]
    sky_wire metal2 0.26 [list [list 78.20 39.11] [list 82.20 39.11]]
    sky_wire metal3 0.30 [list [list 78.20 18.11] [list 78.20 39.11]]
    foreach yv {18.11 33.20 39.11} { m2_to_m3 78.20 $yv }

    sky_wire metal2 0.26 [list [list 75.80 26.20] [list 76.40 26.20] [list 76.40 24.80] [list 79.10 24.80]]
    sky_wire metal2 0.26 [list [list 79.10 17.39] [list 82.20 17.39]]
    sky_wire metal2 0.26 [list [list 79.10 38.39] [list 82.20 38.39]]
    sky_wire metal3 0.30 [list [list 79.10 17.39] [list 79.10 38.39]]
    foreach yv {17.39 24.80 38.39} { m2_to_m3 79.10 $yv }

    # Xstg4.vbn (168.80, 17.39) -> Xd2s.vbn (173.20, 15.95) via met3 jog at X = 172.30
    sky_wire metal2 0.26 [list [list 168.80 17.39] [list 172.30 17.39]]
    sky_wire metal3 0.30 [list [list 172.30 15.95] [list 172.30 17.39]]
    m2_to_m3 172.30 17.39; m2_to_m3 172.30 15.95
    sky_wire metal2 0.26 [list [list 172.30 15.95] [list 173.20 15.95]]

    # --- 4. Ultra-Short Matched Differential Ring Routing ---
    # (A) n1p & n1n: Xstg1.out (127.2, 37.67/39.83) -> Xstg2.in (123.8, 36.95/40.55) + Xdum1 (122.6, 53.00/53.75)
    sky_wire metal2 0.22 [list [list 127.20 37.67] [list 124.90 37.67] [list 124.90 36.95] [list 123.80 36.95]]
    sky_wire metal2 0.22 [list [list 122.60 53.00] [list 124.90 53.00]]
    sky_wire metal3 0.30 [list [list 124.90 37.67] [list 124.90 53.00]]
    foreach yv {37.67 53.00} { m2_to_m3 124.90 $yv }

    sky_wire metal2 0.22 [list [list 127.20 39.83] [list 126.00 39.83] [list 126.00 40.55] [list 123.80 40.55]]
    sky_wire metal2 0.22 [list [list 122.60 53.75] [list 126.00 53.75]]
    sky_wire metal3 0.30 [list [list 126.00 40.55] [list 126.00 53.75]]
    foreach yv {40.55 53.75} { m2_to_m3 126.00 $yv }

    # (B) q_p & q_n: Xstg2.out (82.2, 37.67/39.83) -> Xstg3.in (82.2, 15.95/19.55) + Xdum2 (76.0, 12.80/13.55)
    sky_wire metal2 0.22 [list [list 76.00 12.80] [list 80.05 12.80]]
    sky_wire metal2 0.22 [list [list 80.05 15.95] [list 82.20 15.95]]
    sky_wire metal2 0.22 [list [list 80.05 37.67] [list 82.20 37.67]]
    sky_wire metal3 0.30 [list [list 80.05 12.80] [list 80.05 37.67]]
    foreach yv {12.80 15.95 37.67} { m2_to_m3 80.05 $yv }

    sky_wire metal2 0.22 [list [list 76.00 13.55] [list 81.05 13.55]]
    sky_wire metal2 0.22 [list [list 81.05 19.55] [list 82.20 19.55]]
    sky_wire metal2 0.22 [list [list 81.05 39.83] [list 82.20 39.83]]
    sky_wire metal3 0.30 [list [list 81.05 13.55] [list 81.05 39.83]]
    foreach yv {13.55 19.55 39.83} { m2_to_m3 81.05 $yv }

    # (C) n3p & n3n: Xstg3.out (123.8, 16.67/18.83) -> Xstg4.in (127.2, 15.95/19.55) + Xdum3 (122.6, 5.20/5.95)
    sky_wire metal2 0.22 [list [list 123.80 16.67] [list 124.90 16.67] [list 124.90 15.95] [list 127.20 15.95]]
    sky_wire metal2 0.22 [list [list 122.60  5.20] [list 124.90  5.20]]
    sky_wire metal3 0.30 [list [list 124.90  5.20] [list 124.90 15.95]]
    foreach yv {5.20 15.95} { m2_to_m3 124.90 $yv }

    sky_wire metal2 0.22 [list [list 123.80 18.83] [list 126.00 18.83] [list 126.00 19.55] [list 127.20 19.55]]
    sky_wire metal2 0.22 [list [list 122.60  5.95] [list 126.00  5.95]]
    sky_wire metal3 0.30 [list [list 126.00  5.95] [list 126.00 18.83]]
    foreach yv {5.95 18.83} { m2_to_m3 126.00 $yv }

    # (D) i_p & i_n (CROSSED!):
    sky_wire metal2 0.22 [list [list 168.80 16.67] [list 173.20 16.67]]
    sky_wire metal2 0.22 [list [list 168.80 40.55] [list 170.10 40.55]]
    sky_wire metal3 0.30 [list [list 170.10 16.67] [list 170.10 40.55]]
    foreach yv {16.67 40.55} { m2_to_m3 170.10 $yv }

    sky_wire metal2 0.22 [list [list 168.80 18.83] [list 173.20 18.83]]
    sky_wire metal2 0.22 [list [list 168.80 36.95] [list 171.20 36.95]]
    sky_wire metal3 0.30 [list [list 171.20 18.83] [list 171.20 36.95]]
    foreach yv {18.83 36.95} { m2_to_m3 171.20 $yv }

    # --- 5. Top-Level Pin Labels (.subckt vco_diff4 vctrl cb0 cb1 cb2 clk_out i_p i_n q_p q_n vdd vss) ---
    # Xbias left pins at (2.25, 19.0 + y): vctrl=32.20, cb2=31.20, cb1=30.20, cb0=29.20 (all M3!)
    foreach {nm ypin idx} {vctrl 32.20 1  cb0 29.20 2  cb1 30.20 3  cb2 31.20 4} {
        sky_wire metal3 0.32 [list [list 1.50 $ypin] [list 2.40 $ypin]]
        sky_label metal3 $nm 1.60 $ypin $idx
    }
    sky_wire metal2 0.28 [list [list 190.05 18.11] [list 190.65 18.11]]
    sky_label metal2 clk_out 190.45 18.11 5
    sky_label metal3 i_p     170.10 28.00 6
    sky_label metal3 i_n     171.20 28.00 7
    sky_label metal3 q_p      80.05 28.00 8
    sky_label metal3 q_n      81.05 28.00 9
    sky_label metal3 vdd      77.20 54.96 10
    sky_label metal3 vss       0.60 56.76 11

    save vco_diff4
    check_cell_drc vco_diff4
}

cd layout/vco
build_vco_d2s_dummy
build_vco_d2s
build_vco_bias
build_vco_diff4

writeall force
gds write vco_diff4.gds

load vco_diff4
extract all
ext2spice lvs
ext2spice subcircuits top on
ext2spice -o vco_diff4_lvs.spice

extract all
ext2spice lvs
ext2spice cthresh 0.01
ext2spice rthresh 100
ext2spice subcircuits top on
ext2spice -o vco_diff4_pex.spice

quit -noprompt
