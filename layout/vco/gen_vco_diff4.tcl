# ============================================================================
# Parametric Magic Layout Generator: Complete 4-Stage Differential Ring VCO
#   1. vco_d2s_dummy  (matched capacitive load on stages 1..3)
#   2. vco_d2s        (5T NMOS-input D2S converter + 2-stage CMOS buffer)
#   3. vco_bias       (linearized V-to-I + real res_xhigh_po_1p41 + 2:1 mirror)
#   4. vco_diff4      (2x2 folded symmetric ring + bias + D2S + outer guard ring)
#
# Runs from workspace root; saves all .mag, LVS & PEX .spice inside layout/vco/
# ============================================================================

source layout/lib/sky130_layout_lib.tcl

# Shared vertical jumper helper: met1 -> met2 -> met3 (vertical) -> met2 track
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

    # Pass-through VDD rail at top (matches schematic port list)
    sky_rect metal2 0.0 5.56 $W 5.96

    # Two identical NMOS dummy caps (W_tot=2.0, L=0.18, nf=2 -> wf=1.0)
    set d1 [sky_draw_fet nfet 0.60 1.40 1.00 0.18 2 top]
    set d2 [sky_draw_fet nfet 3.60 1.40 1.00 0.18 2 top]

    # Tie both D and S of both dummies to VSS rail (0.24)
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
# 2. vco_d2s (inp inn out vbn vdd vss)   [Footprint: 16.50 x 13.60 um]
# ----------------------------------------------------------------------------
proc build_vco_d2s {} {
    cellname create vco_d2s
    load vco_d2s

    set W 16.50
    sky_draw_tap ptap 0.0 0.00 $W 0.48
    sky_rect metal1 0.0 0.04 $W 0.44
    sky_via_m1_m2 0.30 0.24
    sky_via_m1_m2 8.25 0.24
    sky_via_m1_m2 [expr {$W - 0.30}] 0.24
    sky_rect metal2 0.0 0.04 $W 0.44

    sky_draw_tap ntap 0.0 13.12 $W 13.60
    sky_rect metal1 0.0 13.16 $W 13.56
    sky_via_m1_m2 0.30 13.36
    sky_via_m1_m2 8.25 13.36
    sky_via_m1_m2 [expr {$W - 0.30}] 13.36
    sky_rect metal2 0.0 13.16 $W 13.56

    sky_rect nwell -0.25 9.75 [expr {$W + 0.25}] 13.80

    # PMOS Row (Y_bot = 10.00 -> gy = 9.44)
    set m_p1    [sky_draw_fet pfet  3.40 10.00 1.50 0.18 2 bot]
    set m_p2    [sky_draw_fet pfet  6.60 10.00 1.50 0.18 2 bot]
    set m_inv1p [sky_draw_fet pfet  9.80 10.00 1.00 0.15 2 bot]
    set m_inv2p [sky_draw_fet pfet 12.60 10.00 1.00 0.15 4 bot]

    # NMOS Row (Y_top = 3.60 -> gy = 4.16)
    set m_tl    [sky_draw_fet nfet  0.50 2.35 1.25 0.25 2 top]
    set m_d1    [sky_draw_fet nfet  3.40 2.60 1.00 0.18 2 top]
    set m_d2    [sky_draw_fet nfet  6.60 2.60 1.00 0.18 2 top]
    set m_inv1n [sky_draw_fet nfet 10.10 2.60 1.00 0.15 1 top]
    set m_inv2n [sky_draw_fet nfet 13.10 2.60 1.00 0.15 2 top]

    # Power connections
    foreach dev [list $m_p1 $m_p2 $m_inv1p $m_inv2p] {
        set sx [dict get $dev sx]; set sy [dict get $dev sy]
        sky_wire metal1 0.28 [list [list $sx $sy] [list $sx 13.36]]
    }
    foreach dev [list $m_tl $m_inv1n $m_inv2n] {
        set sx [dict get $dev sx]; set sy [dict get $dev sy]
        sky_wire metal1 0.28 [list [list $sx $sy] [list $sx 0.24]]
    }

    # Internal tail node n_t: m_tl.D -> m_d1.S -> m_d2.S on met2 at y = 1.15
    set y_nt 1.15
    foreach dev [list $m_tl $m_d1 $m_d2] term {d s s} {
        set px [dict get $dev ${term}x]; set py [dict get $dev ${term}y]
        sky_via_m1_m2 $px $py
        sky_wire metal2 0.26 [list [list $px $py] [list $px $y_nt]]
    }
    sky_wire metal2 0.28 [list [list [dict get $m_tl dx] $y_nt] [list [dict get $m_d2 sx] $y_nt]]

    # Channel tracks on met2 (0.72 um pitch)
    set y_vbn 4.95
    set y_inp 5.67
    set y_nm  6.39
    set y_no1 7.11
    set y_inn 7.83
    set y_no2 8.55

    # vbn -> m_tl.G
    set gx_tl [dict get $m_tl gx]
    sky_via_m1_m2 $gx_tl [dict get $m_tl gy]
    sky_wire metal2 0.26 [list [list 0.15 $y_vbn] [list $gx_tl $y_vbn] [list $gx_tl [dict get $m_tl gy]]]

    # inp -> m_d1.G (x = 4.26): direct met2 drop (no met2 tracks below y_inp at x=4.26!)
    set x_d1g [dict get $m_d1 gx]
    set y_d1g [dict get $m_d1 gy]
    sky_via_m1_m2 $x_d1g $y_d1g
    sky_wire metal2 0.26 [list [list 0.15 $y_inp] [list $x_d1g $y_inp] [list $x_d1g $y_d1g]]

    # inn -> m_d2.G (jog left on met1 to x=6.30 so vertical met3 doesn't collide with m_p2.G at x=7.46!)
    set x_d2g [dict get $m_d2 gx]
    set y_d2g [dict get $m_d2 gy]
    set x_d2g_m3 6.30
    sky_wire metal1 0.26 [list [list $x_d2g $y_d2g] [list $x_d2g_m3 $y_d2g]]
    sky_wire metal2 0.26 [list [list 0.15 $y_inn] [list $x_d2g_m3 $y_inn]]
    drop_m3_to_m2 $x_d2g_m3 $y_d2g $y_inn

    # n_m: m_d1.D & m_p1.D (stub left to x=2.95 for clean met1.2 spacing), m_p1.G (4.26), m_p2.G (7.46)
    set x_nm_d 2.95
    sky_wire metal1 0.26 [list [list [dict get $m_d1 dx] [dict get $m_d1 dy]] [list $x_nm_d [dict get $m_d1 dy]]]
    sky_wire metal1 0.26 [list [list [dict get $m_p1 dx] [dict get $m_p1 dy]] [list $x_nm_d [dict get $m_p1 dy]]]
    sky_wire metal2 0.26 [list [list $x_nm_d $y_nm] [list [dict get $m_p2 gx] $y_nm]]
    drop_m3_to_m2 $x_nm_d [dict get $m_d1 dy] $y_nm
    drop_m3_to_m2 $x_nm_d [dict get $m_p1 dy] $y_nm
    drop_m3_to_m2 [dict get $m_p1 gx] [dict get $m_p1 gy] $y_nm
    drop_m3_to_m2 [dict get $m_p2 gx] [dict get $m_p2 gy] $y_nm

    # n_o1: m_d2.D & m_p2.D (stub right to x=8.65), m_inv1p.G & m_inv1n.G (10.63)
    set x_no1_d 8.65
    set x_i1gp  [dict get $m_inv1p gx]
    set x_i1gn  [dict get $m_inv1n gx]
    sky_wire metal1 0.26 [list [list [dict get $m_d2 dx] [dict get $m_d2 dy]] [list $x_no1_d [dict get $m_d2 dy]]]
    sky_wire metal1 0.26 [list [list [dict get $m_p2 dx] [dict get $m_p2 dy]] [list $x_no1_d [dict get $m_p2 dy]]]
    sky_wire metal2 0.26 [list [list $x_no1_d $y_no1] [list [expr {max($x_i1gp,$x_i1gn)}] $y_no1]]
    drop_m3_to_m2 $x_no1_d [dict get $m_d2 dy] $y_no1
    drop_m3_to_m2 $x_no1_d [dict get $m_p2 dy] $y_no1
    drop_m3_to_m2 $x_i1gp [dict get $m_inv1p gy] $y_no1
    drop_m3_to_m2 $x_i1gn [dict get $m_inv1n gy] $y_no1

    # n_o2: m_inv1p.D & m_inv1n.D (stub right to x=11.90), m_inv2p.G & m_inv2n.G
    set x_no2_d 11.90
    set x_i2gp  [dict get $m_inv2p gx]
    set x_i2gn  [dict get $m_inv2n gx]
    sky_wire metal1 0.26 [list [list [dict get $m_inv1p dx] [dict get $m_inv1p dy]] [list $x_no2_d [dict get $m_inv1p dy]]]
    sky_wire metal1 0.26 [list [list [dict get $m_inv1n dx] [dict get $m_inv1n dy]] [list $x_no2_d [dict get $m_inv1n dy]]]
    sky_wire metal2 0.26 [list [list $x_no2_d $y_no2] [list [expr {max($x_i2gp,$x_i2gn)}] $y_no2]]
    drop_m3_to_m2 $x_no2_d [dict get $m_inv1p dy] $y_no2
    drop_m3_to_m2 $x_no2_d [dict get $m_inv1n dy] $y_no2
    drop_m3_to_m2 $x_i2gp [dict get $m_inv2p gy] $y_no2
    drop_m3_to_m2 $x_i2gn [dict get $m_inv2n gy] $y_no2

    # out: m_inv2p.D & m_inv2n.D (stub right to x=16.05 -> right pin)
    set x_out 16.05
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
# 3. vco_bias (vctrl vbp vbn vdd vss)   [Footprint: 32.40 x 14.80 um]
# ----------------------------------------------------------------------------
proc build_vco_bias {} {
    cellname create vco_bias
    load vco_bias

    set W 32.40
    # Power rails & well taps
    sky_draw_tap ptap 0.0 0.00 $W 0.48
    sky_rect metal1 0.0 0.04 $W 0.44
    sky_via_m1_m2 0.30 0.24
    sky_via_m1_m2 16.00 0.24
    sky_via_m1_m2 [expr {$W - 0.30}] 0.24
    sky_rect metal2 0.0 0.04 $W 0.44

    sky_draw_tap ntap 0.0 14.32 $W 14.80
    sky_rect metal1 0.0 14.36 $W 14.76
    sky_via_m1_m2 0.30 14.56
    sky_via_m1_m2 16.00 14.56
    sky_via_m1_m2 [expr {$W - 0.30}] 14.56
    sky_rect metal2 0.0 14.36 $W 14.76

    # Shared NWELL for PMOS section (X >= 9.40) + top ntap
    sky_rect nwell 9.40 10.95 [expr {$W + 0.25}] 15.00

    # --- Left Section: Two real Sky130 sky130_fd_pr__res_xhigh_po_1p41 ---
    set r_min [sky_place_xhigh_res xr_min 2.10 7.40 4.80]
    set r_v2i [sky_place_xhigh_res xr_v2i 5.90 7.40 1.20]

    foreach r [list $r_min $r_v2i] {
        set bx [dict get $r bx]; set by [dict get $r by]
        sky_wire metal1 0.30 [list [list $bx $by] [list $bx 0.24]]
    }

    # --- Right Section: 6 Matched MOSFETs ---
    # PMOS Row (Y_bot = 11.20 -> gy = 10.64) — wide w=16.0 (nf=8) for high Vbp headroom in 1.62V SS!
    set m_pref [sky_draw_fet pfet 10.00 11.20 2.00 0.25 8 bot]
    set m_pmir [sky_draw_fet pfet 20.60 11.20 2.00 0.25 4 bot]

    # NMOS Row (Y_top = 4.60 -> gy = 5.16)
    set m_nmref [sky_draw_fet nfet  9.20 2.60 2.00 0.80 4 top]
    set m_nmmir [sky_draw_fet nfet 15.40 2.60 2.00 0.80 4 top]
    set m_v2i   [sky_draw_fet nfet 21.60 1.60 3.00 0.30 8 top]
    set m_nref  [sky_draw_fet nfet 29.00 2.60 2.00 0.25 2 top]

    # Power connections
    foreach dev [list $m_pref $m_pmir] {
        set sx [dict get $dev sx]; set sy [dict get $dev sy]
        sky_wire metal1 0.32 [list [list $sx $sy] [list $sx 14.56]]
    }
    foreach dev [list $m_nmref $m_nmmir $m_nref] {
        set sx [dict get $dev sx]; set sy [dict get $dev sy]
        sky_wire metal1 0.32 [list [list $sx $sy] [list $sx 0.24]]
    }

    # Xr_min.R1 -> VDD (14.56) on met2
    set rm1x [dict get $r_min r1x]; set rm1y [dict get $r_min r1y]
    sky_via_m1_m2 $rm1x $rm1y
    sky_wire metal2 0.30 [list [list $rm1x $rm1y] [list $rm1x 14.56]]

    # Xr_v2i.R2 -> VSS (0.24) on met2
    set rv2x [dict get $r_v2i r2x]; set rv2y [dict get $r_v2i r2y]
    sky_via_m1_m2 $rv2x $rv2y
    sky_wire metal2 0.30 [list [list $rv2x $rv2y] [list $rv2x 0.24]]

    # Channel tracks on met2 (y = 6.00 .. 9.40, pitch = 0.85 um)
    # Put y_vctrl (8.55) ABOVE y_nmin (7.70) so vctrl horizontal met3 never crosses n_nmin vertical met3!
    set y_vbn   6.00
    set y_v2is  6.85
    set y_nmin  7.70
    set y_vctrl 8.55
    set y_vbp   9.40

    # 1) n_v2i_s: Xr_v2i.R1 -> met2 down at x=8.20 -> y=1.18 -> m_v2i.S
    set rv1x [dict get $r_v2i r1x]; set rv1y [dict get $r_v2i r1y]
    sky_via_m1_m2 $rv1x $rv1y
    set x_v2is [dict get $m_v2i sx]; set y_v2is_s [dict get $m_v2i sy]
    sky_via_m1_m2 $x_v2is $y_v2is_s
    sky_wire metal2 0.28 [list [list $rv1x $rv1y] [list $rv1x $y_v2is] [list 8.20 $y_v2is] [list 8.20 $y_v2is_s] [list $x_v2is $y_v2is_s]]

    # 2) n_nmin: Xr_min.R2 -> met3 down to y=2.70 (clean >1.1 um from both R2 & dy=3.60!) -> x=9.40 -> y_nmin
    set rm2x [dict get $r_min r2x]; set rm2y [dict get $r_min r2y]
    set y_nmref_d [dict get $m_nmref dy]
    sky_via_m1_m2 $rm2x $rm2y
    sky_via_m2_m3 $rm2x $rm2y
    sky_wire metal3 0.32 [list [list $rm2x $rm2y] [list $rm2x 2.70] [list 9.40 2.70] [list 9.40 $y_nmin]]
    sky_via_m2_m3 9.40 $y_nmin
    set x_nmref_g [dict get $m_nmref gx]
    set x_nmmir_g [dict get $m_nmmir gx]
    sky_wire metal2 0.26 [list [list 9.40 $y_nmin] [list $x_nmmir_g $y_nmin]]
    drop_m3_to_m2 9.40 $y_nmref_d $y_nmin
    drop_m3_to_m2 $x_nmref_g [dict get $m_nmref gy] $y_nmin
    drop_m3_to_m2 $x_nmmir_g [dict get $m_nmmir gy] $y_nmin

    # 3) vctrl: left pin (0.20, 8.55) on met3 (above n_nmin!) -> drop to met2 at x=11.40 -> m_v2i.G
    set x_v2i_g [dict get $m_v2i gx]
    sky_wire metal3 0.32 [list [list 0.15 $y_vctrl] [list 11.40 $y_vctrl]]
    sky_via_m2_m3 11.40 $y_vctrl
    sky_wire metal2 0.28 [list [list 11.40 $y_vctrl] [list $x_v2i_g $y_vctrl]]
    drop_m3_to_m2 $x_v2i_g [dict get $m_v2i gy] $y_vctrl

    # 4) vbp: m_pref.D (10.20), m_pref.G (13.09), m_nmmir.D (15.60), m_pmir.G (22.17), m_v2i.D (28.04) -> right pin
    set x_pref_d  10.20
    set x_pref_g  [dict get $m_pref gx]
    set x_nmmir_d 15.60
    set x_pmir_g  [dict get $m_pmir gx]
    set x_v2i_d   28.04
    sky_wire metal2 0.28 [list [list $x_pref_d $y_vbp] [list [expr {$W - 0.15}] $y_vbp]]
    drop_m3_to_m2 $x_pref_d  [dict get $m_pref dy]  $y_vbp
    drop_m3_to_m2 $x_pref_g  [dict get $m_pref gy]  $y_vbp
    drop_m3_to_m2 $x_nmmir_d [dict get $m_nmmir dy] $y_vbp
    drop_m3_to_m2 $x_pmir_g  [dict get $m_pmir gy]  $y_vbp
    drop_m3_to_m2 $x_v2i_d   [dict get $m_v2i dy]   $y_vbp

    # 5) vbn: m_pmir.D (23.54), m_nref.D (29.20), m_nref.G (30.17) -> right pin
    #    m_nref.G connects directly on met2 up to y_vbn (lowest track, avoids met3.2 with m_nref.D!)
    set x_pmir_d 23.54
    set x_nref_d 29.20
    set x_nref_g [dict get $m_nref gx]
    set y_nref_g [dict get $m_nref gy]
    sky_wire metal2 0.28 [list [list $x_pmir_d $y_vbn] [list [expr {$W - 0.15}] $y_vbn]]
    drop_m3_to_m2 $x_pmir_d [dict get $m_pmir dy] $y_vbn
    drop_m3_to_m2 $x_nref_d [dict get $m_nref dy] $y_vbn
    sky_via_m1_m2 $x_nref_g $y_nref_g
    sky_wire metal2 0.26 [list [list $x_nref_g $y_nref_g] [list $x_nref_g $y_vbn]]

    # .subckt vco_bias vctrl vbp vbn vdd vss
    sky_label metal3 vctrl 0.25 $y_vctrl 1
    sky_label metal2 vbp   [expr {$W - 0.20}] $y_vbp 2
    sky_label metal2 vbn   [expr {$W - 0.20}] $y_vbn 3
    sky_label metal2 vdd   0.30 14.56 4
    sky_label metal2 vss   0.30 0.24  5

    save vco_bias
    check_cell_drc vco_bias
}

# ----------------------------------------------------------------------------
# 4. vco_diff4 Top-Level (vctrl clk_out i_p i_n q_p q_n vdd vss)
#    True Compact 2x2 Mirrored Symmetric Ring (Top Row Flipped R->L!)
#    - Ultra-short 3..16 um inter-stage routing & 180 deg I/Q symmetry
#    - Outer P-Tap Guard Ring
# ----------------------------------------------------------------------------
proc build_vco_diff4 {} {
    cellname create vco_diff4
    load vco_diff4

    proc place_cell {cname inst x y {flip 0}} {
        sky_box $x $y $x $y
        getcell $cname child 0 0
        identify $inst
        if {$flip} {
            sideways
        }
    }

    # --- Floorplan Coordinates (Matched I/Q Wire Lengths + High-Drive 16.6 um Delay Cells) ---
    # Xbias  : ( 2.0, 19.0)  size 32.4 x 14.8  -> [ 2.0..34.4, 19.0..33.8]
    # Xdum2  : (28.0, 10.5)  size  6.2 x  6.0  -> [28.0..34.2, 10.5..16.5] (FLIPPED R->L -> pins at X=34.0!)
    # Xdum3  : (58.4,  1.4)  size  6.2 x  6.0  -> [58.4..64.6,  1.4.. 7.4]
    # Xstg3  : (40.0,  9.0)  size 20.0 x 16.6  -> [40.0..60.0,  9.0..25.6] (NORMAL L->R)
    # Xstg4  : (63.0,  9.0)  size 20.0 x 16.6  -> [63.0..83.0,  9.0..25.6] (NORMAL L->R)
    # Xd2s   : (87.0, 10.5)  size 16.5 x 13.6  -> [87.0..103.5,10.5..24.1] (NORMAL L->R, inp/inn aligned w/ Xstg4!)
    # Xstg2  : (40.0, 29.0)  size 20.0 x 16.6  -> [40.0..60.0, 29.0..45.6] (FLIPPED R->L!)
    # Xstg1  : (63.0, 29.0)  size 20.0 x 16.6  -> [63.0..83.0, 29.0..45.6] (FLIPPED R->L!)
    # Xdum1  : (58.4, 47.2)  size  6.2 x  6.0  -> [58.4..64.6, 47.2..53.2]

    place_cell vco_bias       xbias  2.0 21.4 0
    place_cell vco_d2s_dummy  xdum2 28.0  9.0 1
    place_cell vco_d2s_dummy  xdum3 58.4  1.4 0
    place_cell vco_delay_cell xstg3 40.0  9.0 0
    place_cell vco_delay_cell xstg4 63.0  9.0 0
    place_cell vco_d2s        xd2s  87.0 11.0 0
    place_cell vco_delay_cell xstg2 40.0 30.0 1
    place_cell vco_delay_cell xstg1 63.0 30.0 1
    place_cell vco_d2s_dummy  xdum1 58.4 49.2 0

    proc m2_to_m3 {x y} { sky_via_m2_m3 $x $y }

    # --- 1. Outer P-Tap Substrate Guard Ring (VSS) around entire VCO macro ---
    # Outer box: [-0.8 .. 105.4, -0.8 .. 57.0]
    sky_draw_tap ptap -0.80 -0.80 105.40 -0.32
    sky_draw_tap ptap -0.80 56.52 105.40 57.00
    sky_draw_tap ptap -0.80 -0.80  -0.32 57.00
    sky_draw_tap ptap 104.92 -0.80 105.40 57.00
    sky_via_m1_m2 0.20 -0.56; sky_via_m1_m2 50.0 -0.56; sky_via_m1_m2 104.0 -0.56
    sky_via_m1_m2 0.20 56.76; sky_via_m1_m2 50.0 56.76; sky_via_m1_m2 104.0 56.76
    sky_rect metal2 -0.76 -0.76 105.36 -0.36
    sky_rect metal2 -0.76 56.56 105.36 56.96

    # --- 2. Power Distribution (VDD & VSS) ---
    # VSS: Xdum3=1.64, RowBot/Xdum2=9.24, Xd2s=11.24, Xbias=21.64, RowTop=30.24, Xdum1=49.44
    sky_rect metal2  0.40  1.44  64.80  1.84
    sky_rect metal2  0.40  9.04 104.60  9.44
    sky_rect metal2 103.20 11.04 104.60 11.44
    sky_rect metal2  0.40 21.44   2.30 21.84
    sky_rect metal2 39.80 30.04 104.60 30.44
    sky_rect metal2  0.40 49.24  64.80 49.64

    # Left vertical VSS trunk (X = 0.60, met3)
    sky_wire metal3 0.50 [list [list 0.60 -0.56] [list 0.60 56.76]]
    foreach yv {-0.56 1.64 9.24 21.64 49.44 56.76} { m2_to_m3 0.60 $yv }

    # Right vertical VSS trunk (X = 104.20, met3)
    sky_wire metal3 0.50 [list [list 104.20 -0.56] [list 104.20 56.76]]
    foreach yv {-0.56 9.24 11.24 30.24 56.76} { m2_to_m3 104.20 $yv }

    # VDD: Xdum3=7.16, Xdum2=14.76, Xd2s=24.36, RowBot=26.36, Xbias=35.96, RowTop=47.36, Xdum1=54.96
    sky_rect metal2 35.00  6.96  64.80  7.36
    sky_rect metal2 33.90 14.56  35.45 14.96
    sky_rect metal2 35.00 26.16  87.80 26.56
    sky_rect metal2 34.10 35.76  35.45 36.16
    sky_rect metal2 35.00 47.16  83.30 47.56
    sky_rect metal2 35.00 54.76  64.80 55.16
    # Tie Xd2s VDD (24.36) up to RowBot VDD (26.36) at X = 87.40 on met3
    sky_wire metal3 0.50 [list [list 87.40 24.36] [list 87.40 26.36]]
    m2_to_m3 87.40 24.36; m2_to_m3 87.40 26.36

    # Central vertical VDD trunk (X = 35.20, met3)
    sky_wire metal3 0.50 [list [list 35.20 7.16] [list 35.20 54.96]]
    foreach yv {7.16 14.76 26.36 35.96 47.36 54.96} { m2_to_m3 35.20 $yv }

    # --- 3. Bias Routing: vbp & vbn ---
    # Xbias pins : vbp @ (34.20, 30.80), vbn @ (34.20, 27.40)
    # RowBot pins: vbp @ y = 18.11, vbn @ y = 17.39 (Xstg3, Xstg4)
    # RowTop pins: vbp @ y = 39.11, vbn @ y = 38.39 (Xstg2, Xstg1)
    # Xd2s pin   : vbn @ (87.20, 15.95)
    sky_wire metal2 0.26 [list [list 59.80 18.11] [list 63.20 18.11]]
    sky_wire metal2 0.26 [list [list 59.80 17.39] [list 63.20 17.39]]
    sky_wire metal2 0.26 [list [list 59.80 39.11] [list 63.20 39.11]]
    sky_wire metal2 0.26 [list [list 59.80 38.39] [list 63.20 38.39]]

    # Vertical met3 bias feeders in left gap [34.4..40.0]:
    sky_wire metal2 0.26 [list [list 34.20 30.80] [list 36.20 30.80]]
    sky_wire metal2 0.26 [list [list 36.20 18.11] [list 40.20 18.11]]
    sky_wire metal2 0.26 [list [list 36.20 39.11] [list 40.20 39.11]]
    sky_wire metal3 0.30 [list [list 36.20 18.11] [list 36.20 39.11]]
    foreach yv {18.11 30.80 39.11} { m2_to_m3 36.20 $yv }

    sky_wire metal2 0.26 [list [list 34.20 27.40] [list 37.10 27.40]]
    sky_wire metal2 0.26 [list [list 37.10 17.39] [list 40.20 17.39]]
    sky_wire metal2 0.26 [list [list 37.10 38.39] [list 40.20 38.39]]
    sky_wire metal3 0.30 [list [list 37.10 17.39] [list 37.10 38.39]]
    foreach yv {17.39 27.40 38.39} { m2_to_m3 37.10 $yv }

    # Xstg4.vbn (82.80, 17.39) -> Xd2s.vbn (87.20, 15.95) via met3 jog at X = 86.30
    sky_wire metal2 0.26 [list [list 82.80 17.39] [list 86.30 17.39]]
    sky_wire metal3 0.30 [list [list 86.30 15.95] [list 86.30 17.39]]
    m2_to_m3 86.30 17.39; m2_to_m3 86.30 15.95
    sky_wire metal2 0.26 [list [list 86.30 15.95] [list 87.20 15.95]]

    # --- 4. Ultra-Short Matched Differential Ring Routing (0.18 um met2, 0.30 um met3) ---
    # Delay cell (H=17.6) local pin offsets:
    #   inp=6.95, outp=7.67, vbn=8.39, vbp=9.11, outn=9.83, inn=10.55
    #   RowBot (y0= 9.0, Normal ): inp=15.95, outp=16.67, outn=18.83, inn=19.55
    #   RowTop (y0=30.0, Flipped): inp=36.95, outp=37.67, outn=39.83, inn=40.55

    # (A) n1p & n1n: Xstg1.out (63.2, 37.67/39.83) -> Xstg2.in (59.8, 36.95/40.55) + Xdum1 (58.6, 53.00/53.75)
    sky_wire metal2 0.18 [list [list 63.20 37.67] [list 60.90 37.67] [list 60.90 36.95] [list 59.80 36.95]]
    sky_wire metal2 0.18 [list [list 58.60 53.00] [list 60.90 53.00]]
    sky_wire metal3 0.30 [list [list 60.90 37.67] [list 60.90 53.00]]
    foreach yv {37.67 53.00} { m2_to_m3 60.90 $yv }

    sky_wire metal2 0.18 [list [list 63.20 39.83] [list 62.00 39.83] [list 62.00 40.55] [list 59.80 40.55]]
    sky_wire metal2 0.18 [list [list 58.60 53.75] [list 62.00 53.75]]
    sky_wire metal3 0.30 [list [list 62.00 40.55] [list 62.00 53.75]]
    foreach yv {40.55 53.75} { m2_to_m3 62.00 $yv }

    # (B) q_p & q_n: Xstg2.out (40.2, 37.67/39.83) -> Xstg3.in (40.2, 15.95/19.55) + Xdum2 (34.0, 12.80/13.55)
    sky_wire metal2 0.18 [list [list 34.00 12.80] [list 38.05 12.80]]
    sky_wire metal2 0.18 [list [list 38.05 15.95] [list 40.20 15.95]]
    sky_wire metal2 0.18 [list [list 38.05 37.67] [list 40.20 37.67]]
    sky_wire metal3 0.30 [list [list 38.05 12.80] [list 38.05 37.67]]
    foreach yv {12.80 15.95 37.67} { m2_to_m3 38.05 $yv }

    sky_wire metal2 0.18 [list [list 34.00 13.55] [list 39.05 13.55]]
    sky_wire metal2 0.18 [list [list 39.05 19.55] [list 40.20 19.55]]
    sky_wire metal2 0.18 [list [list 39.05 39.83] [list 40.20 39.83]]
    sky_wire metal3 0.30 [list [list 39.05 13.55] [list 39.05 39.83]]
    foreach yv {13.55 19.55 39.83} { m2_to_m3 39.05 $yv }

    # (C) n3p & n3n: Xstg3.out (59.8, 16.67/18.83) -> Xstg4.in (63.2, 15.95/19.55) + Xdum3 (58.6, 5.20/5.95)
    sky_wire metal2 0.18 [list [list 59.80 16.67] [list 60.90 16.67] [list 60.90 15.95] [list 63.20 15.95]]
    sky_wire metal2 0.18 [list [list 58.60  5.20] [list 60.90  5.20]]
    sky_wire metal3 0.30 [list [list 60.90  5.20] [list 60.90 15.95]]
    foreach yv {5.20 15.95} { m2_to_m3 60.90 $yv }

    sky_wire metal2 0.18 [list [list 59.80 18.83] [list 62.00 18.83] [list 62.00 19.55] [list 63.20 19.55]]
    sky_wire metal2 0.18 [list [list 58.60  5.95] [list 62.00  5.95]]
    sky_wire metal3 0.30 [list [list 62.00  5.95] [list 62.00 18.83]]
    foreach yv {5.95 18.83} { m2_to_m3 62.00 $yv }

    # (D) i_p & i_n (CROSSED!):
    #     i_p: Xstg4.outp (82.8, 16.67) -> Xd2s.inp (87.2, 16.67) & Xstg1.inn (82.8, 40.55)
    #     i_n: Xstg4.outn (82.8, 18.83) -> Xd2s.inn (87.2, 18.83) & Xstg1.inp (82.8, 36.95)
    sky_wire metal2 0.18 [list [list 82.80 16.67] [list 87.20 16.67]]
    sky_wire metal2 0.18 [list [list 82.80 40.55] [list 84.10 40.55]]
    sky_wire metal3 0.30 [list [list 84.10 16.67] [list 84.10 40.55]]
    foreach yv {16.67 40.55} { m2_to_m3 84.10 $yv }

    sky_wire metal2 0.18 [list [list 82.80 18.83] [list 87.20 18.83]]
    sky_wire metal2 0.18 [list [list 82.80 36.95] [list 85.20 36.95]]
    sky_wire metal3 0.30 [list [list 85.20 18.83] [list 85.20 36.95]]
    foreach yv {18.83 36.95} { m2_to_m3 85.20 $yv }

    # --- 5. Top-Level Pin Labels (.subckt vco_diff4 vctrl clk_out i_p i_n q_p q_n vdd vss) ---
    sky_wire metal3 0.32 [list [list 1.50 29.95] [list 2.40 29.95]]
    sky_wire metal2 0.28 [list [list 103.05 18.11] [list 103.65 18.11]]
    sky_label metal3 vctrl    1.60 29.95 1
    sky_label metal2 clk_out 103.45 18.11 2
    sky_label metal3 i_p     84.10 28.00 3
    sky_label metal3 i_n     85.20 28.00 4
    sky_label metal3 q_p     38.05 28.00 5
    sky_label metal3 q_n     39.05 28.00 6
    sky_label metal3 vdd     35.20 54.96 7
    sky_label metal3 vss      0.60 56.76 8

    save vco_diff4
    check_cell_drc vco_diff4
}

cd layout/vco
build_vco_d2s_dummy
build_vco_d2s
build_vco_bias
build_vco_diff4

# Save all cells & export GDSII
writeall force
gds write vco_diff4.gds

# 1. Extract LVS netlist (no parasitics)
load vco_diff4
extract all
ext2spice lvs
ext2spice subcircuits top on
ext2spice -o vco_diff4_lvs.spice

# 2. Extract Post-Layout PEX netlist (full C + coupling caps Cthresh=0.01 fF!)
extract all
ext2spice lvs
ext2spice cthresh 0.01
ext2spice rthresh 100
ext2spice subcircuits top on
ext2spice -o vco_diff4_pex.spice

quit -noprompt
