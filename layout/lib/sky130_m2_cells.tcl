# ============================================================================
# Shared Sky130 Milestone-2 Standard-Cell Library for Magic 8.3 (H = 11.40 um)
# Used by BOTH:
#   - mmd_8to31       (Programmable Extended-Range MMD, N = 8..31)
#   - dsm_mash111_8b  (8-Bit MASH 1-1-1 Delta-Sigma Modulator)
# Uniform single-row height H = 11.40 um; double-row macro height = 31.00 um:
#   VSS rail: Y = 0.24 (ptap + M1 + M2)
#   NMOS    : top at Y = 2.60 (y0 = 2.60 - wn), gate at Y = 3.16
#   Routing : M2 tracks at Y = 4.10, 4.95, 5.80, 6.65 (pitch 0.85 um)
#   PMOS    : bot at Y = 8.40 (y_top = 8.40 + wp <= 10.20), gate at Y = 7.84
#   VDD rail: Y = 11.16 (ntap + M1 + M2), nwell [8.15 .. 11.60]
# ============================================================================

source layout/lib/sky130_layout_lib.tcl

proc m2_drop_m3_m2 {px py y_trk} {
    sky_via_m1_m2 $px $py
    sky_via_m2_m3 $px $py
    sky_wire metal3 0.30 [list [list $px $py] [list $px $y_trk]]
    sky_via_m2_m3 $px $y_trk
}

proc m2_tap_m2_m3 {px py y_trk} {
    sky_via_m2_m3 $px $py
    sky_wire metal3 0.30 [list [list $px $py] [list $px $y_trk]]
    sky_via_m2_m3 $px $y_trk
}

proc m2_check_drc {cname} {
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

proc m2_draw_rails {W} {
    sky_draw_tap ptap 0.0  0.00 $W  0.48
    sky_rect metal1   0.0  0.04 $W  0.44
    sky_via_m1_m2 0.30 0.24
    sky_via_m1_m2 [expr {$W - 0.30}] 0.24
    sky_rect metal2   0.0  0.04 $W  0.44

    sky_draw_tap ntap 0.0 10.92 $W 11.40
    sky_rect metal1   0.0 10.96 $W 11.36
    sky_via_m1_m2 0.30 11.16
    sky_via_m1_m2 [expr {$W - 0.30}] 11.16
    sky_rect metal2   0.0 10.96 $W 11.36

    sky_rect nwell -0.25 8.15 [expr {$W + 0.25}] 11.60
}

proc m2_pc {c inst x y} {
    sky_box $x $y $x $y
    getcell $c child 0 0
    identify $inst
}

# ----------------------------------------------------------------------------
# 1. Inverter (a y vdd vss)  [W = 3.20 um (nf=1) or 3.60 um (nf=2)]
# ----------------------------------------------------------------------------
proc build_m2_inv {cname wp wn {nfp 1} {nfn 1}} {
    cellname create $cname
    load $cname
    set W [expr {$nfp > 1 ? 3.60 : 3.20}]
    m2_draw_rails $W

    set wpf [expr {double($wp) / $nfp}]
    set wnf [expr {double($wn) / $nfn}]
    set x0p [expr {$nfp > 1 ? 0.70 : 1.00}]
    set x0n [expr {$nfn > 1 ? 0.70 : 1.00}]
    set m_p [sky_draw_fet pfet $x0p 8.40 $wpf 0.15 $nfp bot]
    set m_n [sky_draw_fet nfet $x0n [expr {2.60 - $wnf}] $wnf 0.15 $nfn top]

    sky_wire metal1 0.26 [list [list [dict get $m_p sx] [dict get $m_p sy]] [list [dict get $m_p sx] 11.16]]
    sky_wire metal1 0.26 [list [list [dict get $m_n sx] [dict get $m_n sy]] [list [dict get $m_n sx]  0.24]]

    set y_a 4.10
    set y_y 6.65

    set gx_p [dict get $m_p gx]
    set gx_n [dict get $m_n gx]
    sky_wire metal2 0.22 [list [list 0.15 $y_a] [list [expr {max($gx_p,$gx_n)}] $y_a]]
    sky_via_m1_m2 $gx_n [dict get $m_n gy]
    sky_wire metal2 0.22 [list [list $gx_n [dict get $m_n gy]] [list $gx_n $y_a]]
    m2_drop_m3_m2 $gx_p [dict get $m_p gy] $y_a

    set x_on 0.45
    set x_op [expr {$W - 0.55}]
    sky_wire metal1 0.24 [list [list [dict get $m_n dx] [dict get $m_n dy]] [list $x_on [dict get $m_n dy]]]
    sky_wire metal1 0.24 [list [list [dict get $m_p dx] [dict get $m_p dy]] [list $x_op [dict get $m_p dy]]]
    m2_drop_m3_m2 $x_on [dict get $m_n dy] $y_y
    m2_drop_m3_m2 $x_op [dict get $m_p dy] $y_y
    sky_wire metal2 0.22 [list [list $x_on $y_y] [list [expr {$W - 0.15}] $y_y]]

    sky_label metal2 a   0.20 $y_a 1
    sky_label metal2 y   [expr {$W - 0.20}] $y_y 2
    sky_label metal2 vdd 0.30 11.16 3
    sky_label metal2 vss 0.30  0.24 4
    save $cname
    m2_check_drc $cname
}

# ----------------------------------------------------------------------------
# 2. Switched Transmission Gate (a en_n en_p b vdd vss)  [W = 4.20 um]
# ----------------------------------------------------------------------------
proc build_m2_tg {cname wp wn} {
    cellname create $cname
    load $cname
    set W 4.20
    m2_draw_rails $W

    set m_n [sky_draw_fet nfet 1.00 [expr {2.60 - $wn}] $wn 0.15 1 top]
    set m_p [sky_draw_fet pfet 1.90 8.40 $wp 0.15 1 bot]

    set y_a   4.10
    set y_enn 4.95
    set y_enp 5.80
    set y_b   6.65

    set gxn [dict get $m_n gx]; set gyn [dict get $m_n gy]
    set gxp [dict get $m_p gx]; set gyp [dict get $m_p gy]
    m2_drop_m3_m2 $gxn $gyn $y_enn
    sky_wire metal2 0.22 [list [list 0.15 $y_enn] [list $gxn $y_enn]]
    m2_drop_m3_m2 $gxp $gyp $y_enp
    sky_wire metal2 0.22 [list [list 0.15 $y_enp] [list $gxp $y_enp]]

    set x_a 0.45
    sky_wire metal1 0.24 [list [list [dict get $m_n dx] [dict get $m_n dy]] [list $x_a [dict get $m_n dy]]]
    sky_wire metal1 0.24 [list [list [dict get $m_p dx] [dict get $m_p dy]] [list $x_a [dict get $m_p dy]]]
    m2_drop_m3_m2 $x_a [dict get $m_n dy] $y_a
    m2_drop_m3_m2 $x_a [dict get $m_p dy] $y_a
    sky_wire metal2 0.22 [list [list 0.15 $y_a] [list $x_a $y_a]]

    set x_b 3.55
    sky_wire metal1 0.24 [list [list [dict get $m_n sx] [dict get $m_n sy]] [list $x_b [dict get $m_n sy]]]
    sky_wire metal1 0.24 [list [list [dict get $m_p sx] [dict get $m_p sy]] [list $x_b [dict get $m_p sy]]]
    m2_drop_m3_m2 $x_b [dict get $m_n sy] $y_b
    m2_drop_m3_m2 $x_b [dict get $m_p sy] $y_b
    sky_wire metal2 0.22 [list [list $x_b $y_b] [list [expr {$W - 0.15}] $y_b]]

    sky_label metal2 a    0.20 $y_a   1
    sky_label metal2 en_n 0.20 $y_enn 2
    sky_label metal2 en_p 0.20 $y_enp 3
    sky_label metal2 b    [expr {$W - 0.20}] $y_b 4
    sky_label metal2 vdd  0.30 11.16  5
    sky_label metal2 vss  0.30  0.24  6
    save $cname
    m2_check_drc $cname
}

# ----------------------------------------------------------------------------
# 3. Static 2-Input NAND (a b y vdd vss)  [W = 5.60 um]
# ----------------------------------------------------------------------------
proc build_m2_nand2 {cname wp wn} {
    cellname create $cname
    load $cname
    set W 5.60
    m2_draw_rails $W

    set m_p1 [sky_draw_fet pfet 1.00 8.40 $wp 0.15 1 bot]
    set m_p2 [sky_draw_fet pfet 3.40 8.40 $wp 0.15 1 bot]
    set m_n1 [sky_draw_fet nfet 1.00 [expr {2.60 - $wn}] $wn 0.15 1 top]
    set m_n2 [sky_draw_fet nfet 3.40 [expr {2.60 - $wn}] $wn 0.15 1 top]

    foreach dev [list $m_p1 $m_p2] {
        sky_wire metal1 0.26 [list [list [dict get $dev sx] [dict get $dev sy]] [list [dict get $dev sx] 11.16]]
    }
    sky_wire metal1 0.26 [list [list [dict get $m_n2 sx] [dict get $m_n2 sy]] [list [dict get $m_n2 sx] 0.24]]

    set y_st 0.90
    foreach dev [list $m_n1 $m_n2] term {s d} {
        set px [dict get $dev ${term}x]; set py [dict get $dev ${term}y]
        sky_via_m1_m2 $px $py
        sky_wire metal2 0.22 [list [list $px $py] [list $px $y_st]]
    }
    sky_wire metal2 0.22 [list [list [dict get $m_n1 sx] $y_st] [list [dict get $m_n2 dx] $y_st]]

    set y_a 4.10
    set y_b 4.95
    set y_y 6.65

    set gx1 [dict get $m_p1 gx]
    sky_wire metal2 0.22 [list [list 0.15 $y_a] [list $gx1 $y_a]]
    sky_via_m1_m2 $gx1 [dict get $m_n1 gy]
    sky_wire metal2 0.22 [list [list $gx1 [dict get $m_n1 gy]] [list $gx1 $y_a]]
    m2_drop_m3_m2 $gx1 [dict get $m_p1 gy] $y_a

    set gx2 [dict get $m_p2 gx]
    sky_wire metal2 0.22 [list [list 0.15 $y_b] [list $gx2 $y_b]]
    m2_drop_m3_m2 $gx2 [dict get $m_n2 gy] $y_b
    m2_drop_m3_m2 $gx2 [dict get $m_p2 gy] $y_b

    set x_yl 0.45
    set x_yr 5.05
    sky_wire metal1 0.24 [list [list [dict get $m_p1 dx] [dict get $m_p1 dy]] [list $x_yl [dict get $m_p1 dy]]]
    sky_wire metal1 0.24 [list [list [dict get $m_n1 dx] [dict get $m_n1 dy]] [list $x_yl [dict get $m_n1 dy]]]
    sky_wire metal1 0.24 [list [list [dict get $m_p2 dx] [dict get $m_p2 dy]] [list $x_yr [dict get $m_p2 dy]]]
    m2_drop_m3_m2 $x_yl [dict get $m_p1 dy] $y_y
    m2_drop_m3_m2 $x_yl [dict get $m_n1 dy] $y_y
    m2_drop_m3_m2 $x_yr [dict get $m_p2 dy] $y_y
    sky_wire metal2 0.22 [list [list $x_yl $y_y] [list [expr {$W - 0.15}] $y_y]]

    sky_label metal2 a   0.20 $y_a 1
    sky_label metal2 b   0.20 $y_b 2
    sky_label metal2 y   [expr {$W - 0.20}] $y_y 3
    sky_label metal2 vdd 0.30 11.16 4
    sky_label metal2 vss 0.30  0.24 5
    save $cname
    m2_check_drc $cname
}

# ----------------------------------------------------------------------------
# 4. Static 2-Input NOR (a b y vdd vss)  [W = 5.60 um]
# ----------------------------------------------------------------------------
proc build_m2_nor2 {cname wp wn} {
    cellname create $cname
    load $cname
    set W 5.60
    m2_draw_rails $W

    set m_p1 [sky_draw_fet pfet 1.00 8.40 $wp 0.15 1 bot]
    set m_p2 [sky_draw_fet pfet 3.40 8.40 $wp 0.15 1 bot]
    set m_n1 [sky_draw_fet nfet 1.00 [expr {2.60 - $wn}] $wn 0.15 1 top]
    set m_n2 [sky_draw_fet nfet 3.40 [expr {2.60 - $wn}] $wn 0.15 1 top]

    sky_wire metal1 0.26 [list [list [dict get $m_p1 sx] [dict get $m_p1 sy]] [list [dict get $m_p1 sx] 11.16]]
    foreach dev [list $m_n1 $m_n2] {
        sky_wire metal1 0.26 [list [list [dict get $dev sx] [dict get $dev sy]] [list [dict get $dev sx] 0.24]]
    }

    set y_st 10.65
    foreach dev [list $m_p1 $m_p2] term {d s} {
        set px [dict get $dev ${term}x]; set py [dict get $dev ${term}y]
        sky_via_m1_m2 $px $py
        sky_wire metal2 0.22 [list [list $px $py] [list $px $y_st]]
    }
    sky_wire metal2 0.22 [list [list [dict get $m_p1 dx] $y_st] [list [dict get $m_p2 sx] $y_st]]

    set y_a 4.10
    set y_b 4.95
    set y_y 6.65

    set gx1 [dict get $m_p1 gx]
    sky_wire metal2 0.22 [list [list 0.15 $y_a] [list $gx1 $y_a]]
    sky_via_m1_m2 $gx1 [dict get $m_n1 gy]
    sky_wire metal2 0.22 [list [list $gx1 [dict get $m_n1 gy]] [list $gx1 $y_a]]
    m2_drop_m3_m2 $gx1 [dict get $m_p1 gy] $y_a

    set gx2 [dict get $m_p2 gx]
    sky_wire metal2 0.22 [list [list 0.15 $y_b] [list $gx2 $y_b]]
    m2_drop_m3_m2 $gx2 [dict get $m_n2 gy] $y_b
    m2_drop_m3_m2 $gx2 [dict get $m_p2 gy] $y_b

    set x_yl 0.45
    set x_yr 5.05
    sky_wire metal1 0.24 [list [list [dict get $m_n1 dx] [dict get $m_n1 dy]] [list $x_yl [dict get $m_n1 dy]]]
    sky_wire metal1 0.24 [list [list [dict get $m_n2 dx] [dict get $m_n2 dy]] [list $x_yr [dict get $m_n2 dy]]]
    sky_wire metal1 0.24 [list [list [dict get $m_p2 dx] [dict get $m_p2 dy]] [list $x_yr [dict get $m_p2 dy]]]
    m2_drop_m3_m2 $x_yl [dict get $m_n1 dy] $y_y
    m2_drop_m3_m2 $x_yr [dict get $m_n2 dy] $y_y
    m2_drop_m3_m2 $x_yr [dict get $m_p2 dy] $y_y
    sky_wire metal2 0.22 [list [list $x_yl $y_y] [list [expr {$W - 0.15}] $y_y]]

    sky_label metal2 a   0.20 $y_a 1
    sky_label metal2 b   0.20 $y_b 2
    sky_label metal2 y   [expr {$W - 0.20}] $y_y 3
    sky_label metal2 vdd 0.30 11.16 4
    sky_label metal2 vss 0.30  0.24 5
    save $cname
    m2_check_drc $cname
}

# ----------------------------------------------------------------------------
# 5. Static 3-Input NAND (a b c y vdd vss)  [W = 8.00 um]
# ----------------------------------------------------------------------------
proc build_m2_nand3 {cname wp wn} {
    cellname create $cname
    load $cname
    set W 8.00
    m2_draw_rails $W

    set m_p1 [sky_draw_fet pfet 1.00 8.40 $wp 0.15 1 bot]
    set m_p2 [sky_draw_fet pfet 3.40 8.40 $wp 0.15 1 bot]
    set m_p3 [sky_draw_fet pfet 5.80 8.40 $wp 0.15 1 bot]
    set m_n1 [sky_draw_fet nfet 1.00 [expr {2.60 - $wn}] $wn 0.15 1 top]
    set m_n2 [sky_draw_fet nfet 3.40 [expr {2.60 - $wn}] $wn 0.15 1 top]
    set m_n3 [sky_draw_fet nfet 5.80 [expr {2.60 - $wn}] $wn 0.15 1 top]

    foreach dev [list $m_p1 $m_p2 $m_p3] {
        sky_wire metal1 0.26 [list [list [dict get $dev sx] [dict get $dev sy]] [list [dict get $dev sx] 11.16]]
    }
    sky_wire metal1 0.26 [list [list [dict get $m_n3 sx] [dict get $m_n3 sy]] [list [dict get $m_n3 sx] 0.24]]

    set y_st 0.85
    foreach pair [list [list $m_n1 $m_n2] [list $m_n2 $m_n3]] {
        lassign $pair da db
        set xa [dict get $da sx]; set ya [dict get $da sy]
        set xb [dict get $db dx]; set yb [dict get $db dy]
        sky_via_m1_m2 $xa $ya
        sky_via_m1_m2 $xb $yb
        sky_wire metal2 0.22 [list [list $xa $ya] [list $xa $y_st] [list $xb $y_st] [list $xb $yb]]
    }

    set y_a 4.10
    set y_b 4.95
    set y_c 5.80
    set y_y 6.65

    set gx1 [dict get $m_p1 gx]
    sky_wire metal2 0.22 [list [list 0.15 $y_a] [list $gx1 $y_a]]
    sky_via_m1_m2 $gx1 [dict get $m_n1 gy]
    sky_wire metal2 0.22 [list [list $gx1 [dict get $m_n1 gy]] [list $gx1 $y_a]]
    m2_drop_m3_m2 $gx1 [dict get $m_p1 gy] $y_a

    set gx2 [dict get $m_p2 gx]
    sky_wire metal2 0.22 [list [list 0.15 $y_b] [list $gx2 $y_b]]
    m2_drop_m3_m2 $gx2 [dict get $m_n2 gy] $y_b
    m2_drop_m3_m2 $gx2 [dict get $m_p2 gy] $y_b

    set gx3 [dict get $m_p3 gx]
    sky_wire metal2 0.22 [list [list 0.15 $y_c] [list $gx3 $y_c]]
    m2_drop_m3_m2 $gx3 [dict get $m_n3 gy] $y_c
    m2_drop_m3_m2 $gx3 [dict get $m_p3 gy] $y_c

    set x_y1 0.45
    set x_y2 2.85
    set x_y3 7.45
    sky_wire metal1 0.24 [list [list [dict get $m_p1 dx] [dict get $m_p1 dy]] [list $x_y1 [dict get $m_p1 dy]]]
    sky_wire metal1 0.24 [list [list [dict get $m_n1 dx] [dict get $m_n1 dy]] [list $x_y1 [dict get $m_n1 dy]]]
    sky_wire metal1 0.24 [list [list [dict get $m_p2 dx] [dict get $m_p2 dy]] [list $x_y2 [dict get $m_p2 dy]]]
    sky_wire metal1 0.24 [list [list [dict get $m_p3 dx] [dict get $m_p3 dy]] [list $x_y3 [dict get $m_p3 dy]]]
    m2_drop_m3_m2 $x_y1 [dict get $m_p1 dy] $y_y
    m2_drop_m3_m2 $x_y1 [dict get $m_n1 dy] $y_y
    m2_drop_m3_m2 $x_y2 [dict get $m_p2 dy] $y_y
    m2_drop_m3_m2 $x_y3 [dict get $m_p3 dy] $y_y
    sky_wire metal2 0.22 [list [list $x_y1 $y_y] [list [expr {$W - 0.15}] $y_y]]

    sky_label metal2 a   0.20 $y_a 1
    sky_label metal2 b   0.20 $y_b 2
    sky_label metal2 c   0.20 $y_c 3
    sky_label metal2 y   [expr {$W - 0.20}] $y_y 4
    sky_label metal2 vdd 0.30 11.16 5
    sky_label metal2 vss 0.30  0.24 6
    save $cname
    m2_check_drc $cname
}

# ----------------------------------------------------------------------------
# 6. 2:1 Static TG MUX (a b sel y vdd vss)  [W = 20.40 x H = 11.40 um]
#    Clean dedicated M3 drop columns for a (X=7.45) and b (X=15.20), clear of sel/selb!
# ----------------------------------------------------------------------------
proc build_m2_mux2 {cname inv_c tg_c} {
    cellname create $cname
    load $cname
    set W 20.40

    # xis [0.80..4.00], gap [4.00..8.20], xta [8.20..12.40], gap [12.40..16.00], xtb [16.00..20.20]
    m2_pc $inv_c xis  0.80 0.00
    m2_pc $tg_c  xta  8.20 0.00
    m2_pc $tg_c  xtb 16.00 0.00

    sky_rect metal2 0.00  0.04 $W  0.44
    sky_rect metal2 0.00 10.96 $W 11.36
    sky_rect nwell -0.25  8.15 [expr {$W + 0.25}] 11.60

    # sel (Y = 7.30): xis.a(1.00->0.25) -> 5.65(xta.enp) & 13.40(xtb.enn)
    sky_wire metal2 0.22 [list [list 0.25 4.10] [list 1.00 4.10]]
    m2_tap_m2_m3 0.25 4.10 7.30
    sky_wire metal2 0.22 [list [list 0.15 7.30] [list 13.40 7.30]]
    m2_tap_m2_m3 5.65 5.80 7.30
    sky_wire metal2 0.22 [list [list 5.65 5.80] [list 8.40 5.80]]
    m2_tap_m2_m3 13.40 4.95 7.30
    sky_wire metal2 0.22 [list [list 13.40 4.95] [list 16.20 4.95]]

    # selb (Y = 3.25): xis.y(3.80->4.55) -> 6.55(xta.enn) & 14.30(xtb.enp)
    sky_wire metal2 0.22 [list [list 3.80 6.65] [list 4.55 6.65]]
    m2_tap_m2_m3 4.55 6.65 3.25
    sky_wire metal2 0.22 [list [list 4.55 3.25] [list 14.30 3.25]]
    m2_tap_m2_m3 6.55 4.95 3.25
    sky_wire metal2 0.22 [list [list 6.55 4.95] [list 8.40 4.95]]
    m2_tap_m2_m3 14.30 5.80 3.25
    sky_wire metal2 0.22 [list [list 14.30 5.80] [list 16.20 5.80]]

    # y (Y = 6.65): xta.b(12.20) -> xtb.b(20.00) -> 20.30 (100% clear across xtb!)
    sky_wire metal2 0.22 [list [list 12.20 6.65] [list 20.30 6.65]]

    # Clean a & b pins brought down on dedicated M3 cols (7.45 & 15.20, 0.90 um clear of 6.55/14.30!) to Y=1.50 M2!
    sky_wire metal2 0.22 [list [list  7.45 4.10] [list  8.40 4.10]]
    m2_tap_m2_m3 7.45 1.50 4.10
    sky_wire metal2 0.22 [list [list 15.20 4.10] [list 16.20 4.10]]
    m2_tap_m2_m3 15.20 1.50 4.10
    sky_label metal2 a    7.45 1.50 1
    sky_label metal2 b   15.20 1.50 2
    sky_label metal2 sel  0.25 7.30 3
    sky_label metal2 y   20.20 6.65 4
    sky_label metal2 vdd  1.00 11.16 5
    sky_label metal2 vss  1.00  0.24 6
    save $cname
    m2_check_drc $cname
}

# ----------------------------------------------------------------------------
# 7. Static TG Rising-Edge DFF with Active-Low Async Clear (d clk clr_b q qb vdd vss)
#    2-row compact block [W = 40.20 x H = 31.60 um] (y1 = 20.20, 9 tracks pitch 0.85 um!)
#    VSS vertical M3 strap at X = 0.25; VDD vertical M3 strap at X = 39.95 (100% isolated!)
# ----------------------------------------------------------------------------
proc build_m2_dff_clr {cname inv_c nand2_c tg_c} {
    cellname create $cname
    load $cname
    set W 40.20
    set y1 20.20

    m2_pc $inv_c   xic1    0.60  0.00
    m2_pc $inv_c   xic2    5.80  0.00
    m2_pc $tg_c    xtg_m1 12.80  0.00
    m2_pc $nand2_c xmn_m1 19.80  0.00
    m2_pc $inv_c   xim_fb 27.40  0.00
    m2_pc $tg_c    xtg_m2 34.40  0.00

    m2_pc $tg_c    xtg_s1 12.80 $y1
    m2_pc $inv_c   xis_q  19.00 $y1
    m2_pc $nand2_c xns_qb 25.00 $y1
    m2_pc $tg_c    xtg_s2 34.40 $y1

    foreach ry [list 0.00 $y1] {
        sky_rect metal2 0.00 [expr {$ry +  0.04}] $W [expr {$ry +  0.44}]
        sky_rect metal2 0.00 [expr {$ry + 10.96}] $W [expr {$ry + 11.36}]
        sky_rect nwell -0.25 [expr {$ry +  8.15}] [expr {$W + 0.25}] [expr {$ry + 11.60}]
        sky_via_m2_m3 0.25 [expr {$ry +  0.24}]
        sky_via_m2_m3 [expr {$W - 0.25}] [expr {$ry + 11.16}]
    }
    sky_wire metal3 0.36 [list [list 0.25 0.24] [list 0.25 [expr {$y1 + 0.24}]]]
    sky_wire metal3 0.36 [list [list [expr {$W - 0.25}] 11.16] [list [expr {$W - 0.25}] [expr {$y1 + 11.16}]]]

    proc _rt {x_pin y_pin x_col y_trk} {
        if {abs($x_pin - $x_col) > 0.01} {
            sky_wire metal2 0.22 [list [list $x_pin $y_pin] [list $x_col $y_pin]]
        }
        m2_tap_m2_m3 $x_col $y_pin $y_trk
    }

    # 9 Clean Channel M2 Tracks (Y = 12.10 .. 18.90, pitch 0.85 um -> 0.33 um M3 via gap >= 0.30!)
    set yt_clkb 12.10
    set yt_clki 12.95
    set yt_min  13.80
    set yt_mb   14.65
    set yt_mfb  15.50
    set yt_sin  16.35
    set yt_q    17.20
    set yt_qb   18.05
    set yt_clrb 18.90

    # 1) clkb (12.10): col 12.20 (xtg_m1.enn & xtg_s1.enp), col 33.85 (xtg_m2.enp & xtg_s2.enn)
    _rt  3.60  6.65  4.30 $yt_clkb
    _rt  6.00  4.10  5.25 $yt_clkb
    _rt 13.00  4.95 12.20 $yt_clkb
    _rt 34.60  5.80 33.85 $yt_clkb
    _rt 13.00 [expr {$y1+5.80}] 12.20 $yt_clkb
    _rt 34.60 [expr {$y1+4.95}] 33.85 $yt_clkb
    sky_wire metal2 0.22 [list [list 4.30 $yt_clkb] [list 33.85 $yt_clkb]]

    # 2) clki (12.95): col 11.30 (xtg_m1.enp & xtg_s1.enn), col 32.95 (xtg_m2.enn & xtg_s2.enp)
    _rt  8.80  6.65  9.50 $yt_clki
    _rt 13.00  5.80 11.30 $yt_clki
    _rt 34.60  4.95 32.95 $yt_clki
    _rt 13.00 [expr {$y1+4.95}] 11.30 $yt_clki
    _rt 34.60 [expr {$y1+5.80}] 32.95 $yt_clki
    sky_wire metal2 0.22 [list [list 9.50 $yt_clki] [list 32.95 $yt_clki]]

    # 3) m_in (13.80)
    _rt 16.80  6.65 17.50 $yt_min
    _rt 20.00  4.10 18.40 $yt_min
    _rt 38.40  6.65 38.90 $yt_min
    sky_wire metal2 0.22 [list [list 17.50 $yt_min] [list 38.90 $yt_min]]

    # 4) mb (14.65)
    _rt 25.20  6.65 25.95 $yt_mb
    _rt 27.60  4.10 26.85 $yt_mb
    _rt 13.00 [expr {$y1+4.10}] 10.40 $yt_mb
    sky_wire metal2 0.22 [list [list 10.40 $yt_mb] [list 26.85 $yt_mb]]

    # 5) m_fb (15.50)
    _rt 30.40  6.65 31.15 $yt_mfb
    _rt 34.60  4.10 32.05 $yt_mfb
    sky_wire metal2 0.22 [list [list 31.15 $yt_mfb] [list 32.05 $yt_mfb]]

    # 6) s_in (16.35)
    _rt 16.80 [expr {$y1+6.65}] 17.50 $yt_sin
    _rt 19.20 [expr {$y1+4.10}] 18.40 $yt_sin
    _rt 38.40 [expr {$y1+6.65}] 38.90 $yt_sin
    sky_wire metal2 0.22 [list [list 17.50 $yt_sin] [list 38.90 $yt_sin]]

    # 7) q (17.20)
    _rt 22.00 [expr {$y1+6.65}] 22.75 $yt_q
    _rt 25.20 [expr {$y1+4.10}] 23.65 $yt_q
    sky_wire metal2 0.22 [list [list 22.75 $yt_q] [list 40.05 $yt_q]]

    # 8) qb (18.05)
    _rt 30.40 [expr {$y1+6.65}] 31.15 $yt_qb
    _rt 34.60 [expr {$y1+4.10}] 32.05 $yt_qb
    sky_wire metal2 0.22 [list [list 31.15 $yt_qb] [list 40.05 $yt_qb]]

    # 9) clr_b (18.90)
    _rt 20.00  4.95 19.30 $yt_clrb
    _rt 25.20 [expr {$y1+4.95}] 24.55 $yt_clrb
    sky_wire metal2 0.22 [list [list 0.15 $yt_clrb] [list 24.55 $yt_clrb]]

    # External d input on Y=13.80 (yt_min left of 10.40 -> 0.85 um gap below mb@14.65!)
    _rt 13.00  4.10 10.40 $yt_min
    sky_wire metal2 0.22 [list [list 0.15 $yt_min] [list 10.40 $yt_min]]

    # External clk input
    sky_wire metal2 0.22 [list [list 0.15 4.10] [list 0.80 4.10]]

    sky_label metal2 d      0.20 $yt_min  1
    sky_label metal2 clk    0.20  4.10    2
    sky_label metal2 clr_b  0.20 $yt_clrb 3
    sky_label metal2 q     40.00 $yt_q    4
    sky_label metal2 qb    40.00 $yt_qb   5
    sky_label metal2 vdd    1.20 [expr {$y1+11.16}] 6
    sky_label metal2 vss    1.20  0.24    7
    save $cname
    m2_check_drc $cname
}

# ----------------------------------------------------------------------------
# 8. 28T Static CMOS Mirror Full Adder (a b cin sum cout vdd vss)
#    2-row compact block [W = 25.00 x H = 31.60 um] (exact same height as DFF!)
#    VSS vertical M3 strap at X = 0.25; VDD vertical M3 strap at X = 24.75 (100% isolated!)
# ----------------------------------------------------------------------------
proc build_m2_fa {cname inv_c} {
    cellname create $cname
    load $cname
    set W 25.00
    set y1 20.20

    # Draw taps strictly for X = [0 .. 19.60] so they don't overlap xi_co/xi_su at X = 20.40!
    foreach ry [list 0.00 $y1] {
        sky_draw_tap ptap 0.0  [expr {$ry +  0.00}] 19.60 [expr {$ry +  0.48}]
        sky_rect metal1   0.0  [expr {$ry +  0.04}] 19.60 [expr {$ry +  0.44}]
        sky_rect metal2   0.0  [expr {$ry +  0.04}] $W    [expr {$ry +  0.44}]
        sky_via_m1_m2 0.30 [expr {$ry + 0.24}]
        sky_via_m1_m2 19.20 [expr {$ry + 0.24}]

        sky_draw_tap ntap 0.0  [expr {$ry + 10.92}] 19.60 [expr {$ry + 11.40}]
        sky_rect metal1   0.0  [expr {$ry + 10.96}] 19.60 [expr {$ry + 11.36}]
        sky_rect metal2   0.0  [expr {$ry + 10.96}] $W    [expr {$ry + 11.36}]
        sky_via_m1_m2 0.30 [expr {$ry + 11.16}]
        sky_via_m1_m2 19.20 [expr {$ry + 11.16}]

        sky_rect nwell -0.25 [expr {$ry + 8.15}] [expr {$W + 0.25}] [expr {$ry + 11.60}]
        sky_via_m2_m3 0.25 [expr {$ry +  0.24}]
        sky_via_m2_m3 [expr {$W - 0.25}] [expr {$ry + 11.16}]
    }
    sky_wire metal3 0.36 [list [list 0.25 0.24] [list 0.25 [expr {$y1 + 0.24}]]]
    sky_wire metal3 0.36 [list [list [expr {$W - 0.25}] 11.16] [list [expr {$W - 0.25}] [expr {$y1 + 11.16}]]]

    # --- ROW 0: Carry-bar network + Xi_co @ 20.40 ---
    set pc1 [sky_draw_fet pfet  1.00 8.40 1.00 0.15 1 bot]
    set pc2 [sky_draw_fet pfet  3.60 8.40 1.00 0.15 1 bot]
    set pc3 [sky_draw_fet pfet  6.20 8.40 1.00 0.15 1 bot]
    set pc4 [sky_draw_fet pfet  8.80 8.40 1.00 0.15 1 bot]
    set pc5 [sky_draw_fet pfet 11.40 8.40 1.00 0.15 1 bot]

    # Align NMOS columns 1-to-1 with PMOS gates (a, b, a, b, cin -> ZERO gate M3 crossings!)
    set nc1 [sky_draw_fet nfet  1.00 2.00 0.60 0.15 1 top]
    set nc2 [sky_draw_fet nfet  3.60 2.00 0.60 0.15 1 top]
    set nc4 [sky_draw_fet nfet  6.20 2.00 0.60 0.15 1 top]
    set nc5 [sky_draw_fet nfet  8.80 2.00 0.60 0.15 1 top]
    set nc3 [sky_draw_fet nfet 11.40 2.00 0.60 0.15 1 top]
    m2_pc $inv_c xi_co 20.40 0.00

    foreach d [list $pc1 $pc3 $pc4] {
        sky_wire metal1 0.24 [list [list [dict get $d sx] [dict get $d sy]] [list [dict get $d sx] 11.16]]
    }
    foreach d [list $nc2 $nc4 $nc5] {
        sky_wire metal1 0.24 [list [list [dict get $d sx] [dict get $d sy]] [list [dict get $d sx] 0.24]]
    }
    foreach grp [list [list [list $pc1 d] [list $pc2 s]] [list [list $pc3 d] [list $pc4 d] [list $pc5 s]]] {
        set xs {}
        foreach item $grp {
            lassign $item dv tm
            set px [dict get $dv ${tm}x]; set py [dict get $dv ${tm}y]
            sky_via_m1_m2 $px $py
            sky_wire metal2 0.22 [list [list $px $py] [list $px 10.50]]
            lappend xs $px
        }
        sky_wire metal2 0.22 [list [list [lindex $xs 0] 10.50] [list [lindex $xs end] 10.50]]
    }
    foreach grp [list [list [list $nc1 s] [list $nc2 d]] [list [list $nc4 d] [list $nc5 d] [list $nc3 s]]] {
        set xs {}
        foreach item $grp {
            lassign $item dv tm
            set px [dict get $dv ${tm}x]; set py [dict get $dv ${tm}y]
            sky_via_m1_m2 $px $py
            sky_wire metal2 0.22 [list [list $px $py] [list $px 0.90]]
            lappend xs $px
        }
        sky_wire metal2 0.22 [list [list [lindex $xs 0] 0.90] [list [lindex $xs end] 0.90]]
    }

    foreach {dv yt} [list $pc1 4.10 $nc1 4.10 $pc2 4.95 $nc2 4.95 $pc3 4.10 $nc4 4.10 $pc4 4.95 $nc5 4.95 $pc5 5.80 $nc3 5.80] {
        m2_drop_m3_m2 [dict get $dv gx] [dict get $dv gy] $yt
    }
    sky_wire metal2 0.22 [list [list 0.15 4.10] [list 6.80 4.10]]
    sky_wire metal2 0.22 [list [list 0.15 4.95] [list 9.40 4.95]]
    sky_wire metal2 0.22 [list [list 0.15 5.80] [list 12.00 5.80]]

    # nc1 drain to cob on Metal1 (X=0.55 has ZERO M1 conflict, 100% isolated from VSS M3 strap at X=0.25!)
    sky_wire metal1 0.22 [list [list [dict get $nc1 dx] [dict get $nc1 dy]] [list 0.55 [dict get $nc1 dy]] [list 0.55 6.65]]
    sky_via_m1_m2 0.55 6.65
    foreach {dv xst} [list $pc2 3.15 $pc5 10.95 $nc3 10.95] {
        sky_wire metal1 0.22 [list [list [dict get $dv dx] [dict get $dv dy]] [list $xst [dict get $dv dy]]]
        m2_drop_m3_m2 $xst [dict get $dv dy] 6.65
    }
    sky_wire metal2 0.22 [list [list 0.55 6.65] [list 19.75 6.65]]
    m2_tap_m2_m3 19.75 4.10 6.65
    sky_wire metal2 0.22 [list [list 19.75 4.10] [list 20.60 4.10]]

    # --- ROW 1 (Y = 20.20): Sum-bar network + Xi_su @ 20.40 ---
    set ps1 [sky_draw_fet pfet  1.00 [expr {$y1+8.40}] 1.00 0.15 1 bot]
    set ps2 [sky_draw_fet pfet  3.60 [expr {$y1+8.40}] 1.00 0.15 1 bot]
    set ps3 [sky_draw_fet pfet  6.20 [expr {$y1+8.40}] 1.00 0.15 1 bot]
    set ps4 [sky_draw_fet pfet  8.80 [expr {$y1+8.40}] 1.00 0.15 1 bot]
    set ps5 [sky_draw_fet pfet 11.40 [expr {$y1+8.40}] 1.20 0.15 1 bot]
    set ps6 [sky_draw_fet pfet 14.00 [expr {$y1+8.40}] 1.20 0.15 1 bot]
    set ps7 [sky_draw_fet pfet 16.60 [expr {$y1+8.40}] 1.20 0.15 1 bot]

    # Align Row 1 NMOS 1-to-1 with PMOS gates (a, b, cin, cob, a, b, cin -> ZERO gate crossings!)
    set ns2 [sky_draw_fet nfet  1.00 [expr {$y1+2.00}] 0.60 0.15 1 top]
    set ns3 [sky_draw_fet nfet  3.60 [expr {$y1+2.00}] 0.60 0.15 1 top]
    set ns4 [sky_draw_fet nfet  6.20 [expr {$y1+2.00}] 0.60 0.15 1 top]
    set ns1 [sky_draw_fet nfet  8.80 [expr {$y1+2.00}] 0.60 0.15 1 top]
    set ns5 [sky_draw_fet nfet 11.40 [expr {$y1+1.80}] 0.80 0.15 1 top]
    set ns6 [sky_draw_fet nfet 14.00 [expr {$y1+1.80}] 0.80 0.15 1 top]
    set ns7 [sky_draw_fet nfet 16.60 [expr {$y1+1.80}] 0.80 0.15 1 top]
    m2_pc $inv_c xi_su 20.40 $y1

    foreach d [list $ps1 $ps2 $ps3 $ps5] {
        sky_wire metal1 0.24 [list [list [dict get $d sx] [dict get $d sy]] [list [dict get $d sx] [expr {$y1+11.16}]]]
    }
    foreach d [list $ns2 $ns3 $ns4 $ns7] {
        sky_wire metal1 0.24 [list [list [dict get $d sx] [dict get $d sy]] [list [dict get $d sx] [expr {$y1+0.24}]]]
    }
    set yp_st [expr {$y1 + 10.55}]
    foreach grp [list \
        [list [list $ps1 d] [list $ps2 d] [list $ps3 d] [list $ps4 s]] \
        [list [list $ps5 d] [list $ps6 d]] \
        [list [list $ps6 s] [list $ps7 s]]] {
        set xs {}
        foreach item $grp {
            lassign $item dv tm
            set px [dict get $dv ${tm}x]; set py [dict get $dv ${tm}y]
            sky_via_m1_m2 $px $py
            sky_wire metal2 0.22 [list [list $px $py] [list $px $yp_st]]
            lappend xs $px
        }
        sky_wire metal2 0.22 [list [list [lindex $xs 0] $yp_st] [list [lindex $xs end] $yp_st]]
    }
    set yn_st [expr {$y1 + 0.90}]
    foreach grp [list [list [list $ns2 d] [list $ns3 d] [list $ns4 d] [list $ns1 s]] [list [list $ns5 s] [list $ns6 d]] [list [list $ns6 s] [list $ns7 d]]] {
        set xs {}
        foreach item $grp {
            lassign $item dv tm
            set px [dict get $dv ${tm}x]; set py [dict get $dv ${tm}y]
            sky_via_m1_m2 $px $py
            sky_wire metal2 0.22 [list [list $px $py] [list $px $yn_st]]
            lappend xs $px
        }
        sky_wire metal2 0.22 [list [list [lindex $xs 0] $yn_st] [list [lindex $xs end] $yn_st]]
    }

    set ya1 [expr {$y1 + 4.10}]; set yb1 [expr {$y1 + 4.95}]; set yc1 [expr {$y1 + 5.80}]; set yco1 [expr {$y1 + 6.65}]
    foreach {dv yt} [list $ps1 $ya1 $ps2 $yb1 $ps3 $yc1 $ps4 $yco1 $ps5 $ya1 $ps6 $yb1 $ps7 $yc1 \
                          $ns2 $ya1 $ns3 $yb1 $ns4 $yc1 $ns1 $yco1 $ns5 $ya1 $ns6 $yb1 $ns7 $yc1] {
        m2_drop_m3_m2 [dict get $dv gx] [dict get $dv gy] $yt
    }
    sky_wire metal2 0.22 [list [list 0.50 $ya1]  [list 12.85 $ya1]]
    sky_wire metal2 0.22 [list [list 0.50 $yb1]  [list 14.60 $yb1]]
    sky_wire metal2 0.22 [list [list 0.50 $yc1]  [list 18.05 $yc1]]
    sky_wire metal2 0.22 [list [list 8.80 $yco1] [list 18.90 $yco1]]

    # sb -> channel Y = 17.60 -> xi_su.a (20.60, y1+4.10) via col 19.75
    set yt_sb 17.60
    foreach {dv xst} [list $ns1 8.35 $ps4 8.35 $ns5 10.95 $ps7 16.25] {
        sky_wire metal1 0.22 [list [list [dict get $dv dx] [dict get $dv dy]] [list $xst [dict get $dv dy]]]
        m2_drop_m3_m2 $xst [dict get $dv dy] $yt_sb
    }
    sky_wire metal2 0.22 [list [list 8.35 $yt_sb] [list 19.75 $yt_sb]]
    m2_tap_m2_m3 19.75 $yt_sb $ya1
    sky_wire metal2 0.22 [list [list 19.75 $ya1] [list 20.60 $ya1]]

    # Row 0 <-> Row 1 jumpers (X = 12.85, 14.60 [=ps6/ns6 gate col!], 18.05, 18.90 -> 0 notch, 0 DRC!)
    sky_wire metal2 0.22 [list [list  6.80 4.10] [list 12.85 4.10]]
    m2_tap_m2_m3 12.85 4.10 $ya1
    sky_wire metal2 0.22 [list [list  9.40 4.95] [list 14.60 4.95]]
    m2_tap_m2_m3 14.60 4.95 $yb1
    sky_wire metal2 0.22 [list [list 12.00 5.80] [list 18.05 5.80]]
    m2_tap_m2_m3 18.05 5.80 $yc1
    m2_tap_m2_m3 18.90 6.65 $yco1

    # Output pin stubs on parent M2
    sky_wire metal2 0.22 [list [list 23.40  6.65] [list 24.85  6.65]]
    sky_wire metal2 0.22 [list [list 23.40 [expr {$y1+6.65}]] [list 24.85 [expr {$y1+6.65}]]]

    sky_label metal2 a     0.20  4.10 1
    sky_label metal2 b     0.20  4.95 2
    sky_label metal2 cin   0.20  5.80 3
    sky_label metal2 sum  24.75 [expr {$y1 + 6.65}] 4
    sky_label metal2 cout 24.75  6.65 5
    sky_label metal2 vdd   1.20 [expr {$y1 + 11.16}] 6
    sky_label metal2 vss   1.20  0.24 7
    save $cname
    m2_check_drc $cname
}
