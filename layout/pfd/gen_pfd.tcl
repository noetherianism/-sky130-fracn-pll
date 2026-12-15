# ============================================================================
# Parametric Magic Layout Generator: Dead-Zone-Free Tri-State PFD (pfd_tristate)
#   Leaf Cells (all H = 11.40 um standard-cell pitch):
#     - pfd_inv_16_08, pfd_inv_24_12, pfd_inv_16_08_18, pfd_inv_24_12_18
#     - pfd_tg_12_06
#     - pfd_nand2, pfd_nand3
#   Macro Hierarchy (1-to-1 LVS with sim/pfd/pfd_tristate.spice):
#     - pfd_dff_d1   (6-NAND static rising-edge resettable DFF with D=VDD)
#     - pfd_comp_drv (skew-matched TG + INV complementary output driver)
#     - pfd_tristate (symmetric 2-row UP/DN layout + reset delay + guard ring)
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

proc draw_std_rails {W} {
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

# ----------------------------------------------------------------------------
# 1. Parametric CMOS Inverter (in out vdd vss)   [3.60 x 11.40 um]
# ----------------------------------------------------------------------------
proc build_pfd_inv {cname wp wn len} {
    cellname create $cname
    load $cname
    set W 3.60
    draw_std_rails $W

    set wpf [expr {$wp / 2.0}]
    set m_p [sky_draw_fet pfet 0.70 8.40 $wpf $len 2 bot]
    set m_n [sky_draw_fet nfet 1.00 [expr {2.60 - $wn}] $wn $len 1 top]

    sky_wire metal1 0.26 [list [list [dict get $m_p sx] [dict get $m_p sy]] [list [dict get $m_p sx] 11.16]]
    sky_wire metal1 0.26 [list [list [dict get $m_n sx] [dict get $m_n sy]] [list [dict get $m_n sx]  0.24]]

    set y_in  4.10
    set y_out 6.65

    # in: m_p.G (1.53) via met3 down to y_in; m_n.G (1.515) direct met2 up to y_in
    set gx_p [dict get $m_p gx]
    set gx_n [dict get $m_n gx]; set gy_n [dict get $m_n gy]
    sky_wire metal2 0.22 [list [list 0.15 $y_in] [list $gx_p $y_in]]
    sky_via_m1_m2 $gx_n $gy_n
    sky_wire metal2 0.22 [list [list $gx_n $gy_n] [list $gx_n $y_in]]
    drop_m3_to_m2 $gx_p [dict get $m_p gy] $y_in

    # out: m_n.D stub left to 0.45, m_p.D stub right to 2.95 -> y_out -> right pin
    set x_on 0.45
    set x_op 2.95
    sky_wire metal1 0.24 [list [list [dict get $m_n dx] [dict get $m_n dy]] [list $x_on [dict get $m_n dy]]]
    sky_wire metal1 0.24 [list [list [dict get $m_p dx] [dict get $m_p dy]] [list $x_op [dict get $m_p dy]]]
    drop_m3_to_m2 $x_on [dict get $m_n dy] $y_out
    drop_m3_to_m2 $x_op [dict get $m_p dy] $y_out
    sky_wire metal2 0.22 [list [list $x_on $y_out] [list [expr {$W - 0.15}] $y_out]]

    sky_label metal2 in  0.20 $y_in  1
    sky_label metal2 out [expr {$W - 0.20}] $y_out 2
    sky_label metal2 vdd 0.30 11.16  3
    sky_label metal2 vss 0.30  0.24  4
    save $cname
    check_cell_drc $cname
}

# ----------------------------------------------------------------------------
# 2. Always-ON Transmission Gate (in out vdd vss)   [4.80 x 11.40 um]
# ----------------------------------------------------------------------------
proc build_pfd_tg {cname wp wn len} {
    cellname create $cname
    load $cname
    set W 4.80
    draw_std_rails $W

    set wpf [expr {$wp / 2.0}]
    set m_n [sky_draw_fet nfet 0.70 [expr {2.60 - $wn}] $wn $len 1 top]
    set m_p [sky_draw_fet pfet 2.20 8.40 $wpf $len 2 bot]

    set y_in  4.10
    set y_out 6.65

    # Always-ON gates: m_n.G (1.215) -> VDD (11.16) on met3; m_p.G (3.03) -> VSS (0.24) on met3
    drop_m3_to_m2 [dict get $m_n gx] [dict get $m_n gy] 11.16
    drop_m3_to_m2 [dict get $m_p gx] [dict get $m_p gy]  0.24

    # in: m_n.D (stub left to 0.30) & m_p.D (stub right to 4.25) -> y_in=4.10
    set x_in_n 0.30
    set x_in_p 4.25
    sky_wire metal1 0.24 [list [list [dict get $m_n dx] [dict get $m_n dy]] [list $x_in_n [dict get $m_n dy]]]
    sky_wire metal1 0.24 [list [list [dict get $m_p dx] [dict get $m_p dy]] [list $x_in_p [dict get $m_p dy]]]
    drop_m3_to_m2 $x_in_n [dict get $m_n dy] $y_in
    drop_m3_to_m2 $x_in_p [dict get $m_p dy] $y_in
    sky_wire metal2 0.22 [list [list 0.15 $y_in] [list $x_in_p $y_in]]

    # out: m_n.S (1.53, sy=1.58 -> stub right to 2.12) & m_p.S (3.03, sy=9.42 -> stub left to 2.12) -> shared col 2.12 -> y_out
    set x_out 2.12
    sky_wire metal1 0.24 [list [list [dict get $m_n sx] [dict get $m_n sy]] [list $x_out [dict get $m_n sy]]]
    sky_wire metal1 0.24 [list [list [dict get $m_p sx] [dict get $m_p sy]] [list $x_out [dict get $m_p sy]]]
    drop_m3_to_m2 $x_out [dict get $m_n sy] $y_out
    drop_m3_to_m2 $x_out [dict get $m_p sy] $y_out
    sky_wire metal2 0.22 [list [list $x_out $y_out] [list [expr {$W - 0.15}] $y_out]]

    sky_label metal2 in  0.20 $y_in  1
    sky_label metal2 out [expr {$W - 0.20}] $y_out 2
    sky_label metal2 vdd 0.30 11.16  3
    sky_label metal2 vss 0.30  0.24  4
    save $cname
    check_cell_drc $cname
}

# ----------------------------------------------------------------------------
# 3. Static 2-Input NAND (a b y vdd vss)   [6.80 x 11.40 um]
# ----------------------------------------------------------------------------
proc build_pfd_nand2 {} {
    cellname create pfd_nand2
    load pfd_nand2
    set W 6.80
    draw_std_rails $W

    set m_p1 [sky_draw_fet pfet 0.90 8.40 0.80 0.15 2 bot]
    set m_p2 [sky_draw_fet pfet 3.90 8.40 0.80 0.15 2 bot]
    set m_n1 [sky_draw_fet nfet 0.90 2.00 0.60 0.15 2 top]
    set m_n2 [sky_draw_fet nfet 3.90 2.00 0.60 0.15 2 top]

    # Power
    foreach dev [list $m_p1 $m_p2] {
        sky_wire metal1 0.26 [list [list [dict get $dev sx] [dict get $dev sy]] [list [dict get $dev sx] 11.16]]
    }
    sky_wire metal1 0.26 [list [list [dict get $m_n2 sx] [dict get $m_n2 sy]] [list [dict get $m_n2 sx] 0.24]]

    # Internal stacked node n1: m_n1.S -> m_n2.D on met2 at y = 1.00 (clean >=0.28 um notch from sy=1.58!)
    set y_st 1.00
    foreach dev [list $m_n1 $m_n2] term {s d} {
        set px [dict get $dev ${term}x]; set py [dict get $dev ${term}y]
        sky_via_m1_m2 $px $py
        sky_wire metal2 0.24 [list [list $px $py] [list $px $y_st]]
    }
    sky_wire metal2 0.24 [list [list [dict get $m_n1 sx] $y_st] [list [dict get $m_n2 dx] $y_st]]

    set y_a 4.10
    set y_b 4.95
    set y_y 6.65

    # a: m_p1.G & m_n1.G (1.73)
    set gx1 [dict get $m_p1 gx]
    sky_wire metal2 0.22 [list [list 0.15 $y_a] [list $gx1 $y_a]]
    sky_via_m1_m2 $gx1 [dict get $m_n1 gy]
    sky_wire metal2 0.22 [list [list $gx1 [dict get $m_n1 gy]] [list $gx1 $y_a]]
    drop_m3_to_m2 $gx1 [dict get $m_p1 gy] $y_a

    # b: m_p2.G & m_n2.G (4.73)
    set gx2 [dict get $m_p2 gx]
    sky_wire metal2 0.22 [list [list 0.15 $y_b] [list $gx2 $y_b]]
    drop_m3_to_m2 $gx2 [dict get $m_n2 gy] $y_b
    drop_m3_to_m2 $gx2 [dict get $m_p2 gy] $y_b

    # y: m_p1.D & m_n1.D (stub left to 0.45), m_p2.D (stub right to 6.05) -> y_y
    set x_yl 0.45
    set x_yr 6.05
    sky_wire metal1 0.24 [list [list [dict get $m_p1 dx] [dict get $m_p1 dy]] [list $x_yl [dict get $m_p1 dy]]]
    sky_wire metal1 0.24 [list [list [dict get $m_n1 dx] [dict get $m_n1 dy]] [list $x_yl [dict get $m_n1 dy]]]
    sky_wire metal1 0.24 [list [list [dict get $m_p2 dx] [dict get $m_p2 dy]] [list $x_yr [dict get $m_p2 dy]]]
    drop_m3_to_m2 $x_yl [dict get $m_p1 dy] $y_y
    drop_m3_to_m2 $x_yl [dict get $m_n1 dy] $y_y
    drop_m3_to_m2 $x_yr [dict get $m_p2 dy] $y_y
    sky_wire metal2 0.22 [list [list $x_yl $y_y] [list [expr {$W - 0.15}] $y_y]]

    sky_label metal2 a   0.20 $y_a 1
    sky_label metal2 b   0.20 $y_b 2
    sky_label metal2 y   [expr {$W - 0.20}] $y_y 3
    sky_label metal2 vdd 0.30 11.16 4
    sky_label metal2 vss 0.30  0.24 5
    save pfd_nand2
    check_cell_drc pfd_nand2
}

# ----------------------------------------------------------------------------
# 4. Static 3-Input NAND (a b c y vdd vss)   [9.80 x 11.40 um]
# ----------------------------------------------------------------------------
proc build_pfd_nand3 {} {
    cellname create pfd_nand3
    load pfd_nand3
    set W 9.80
    draw_std_rails $W

    set m_p1 [sky_draw_fet pfet 0.90 8.40 0.80 0.15 2 bot]
    set m_p2 [sky_draw_fet pfet 3.90 8.40 0.80 0.15 2 bot]
    set m_p3 [sky_draw_fet pfet 6.90 8.40 0.80 0.15 2 bot]
    set m_n1 [sky_draw_fet nfet 0.90 1.80 0.80 0.15 2 top]
    set m_n2 [sky_draw_fet nfet 3.90 1.80 0.80 0.15 2 top]
    set m_n3 [sky_draw_fet nfet 6.90 1.80 0.80 0.15 2 top]

    # Power
    foreach dev [list $m_p1 $m_p2 $m_p3] {
        sky_wire metal1 0.26 [list [list [dict get $dev sx] [dict get $dev sy]] [list [dict get $dev sx] 11.16]]
    }
    sky_wire metal1 0.26 [list [list [dict get $m_n3 sx] [dict get $m_n3 sy]] [list [dict get $m_n3 sx] 0.24]]

    # Internal stacked nodes n1 & n2 on met2 at y = 0.85 (clean >=0.23 um notch from sy=1.38!)
    set y_st 0.85
    foreach pair [list [list $m_n1 $m_n2] [list $m_n2 $m_n3]] {
        lassign $pair da db
        set xa [dict get $da sx]; set ya [dict get $da sy]
        set xb [dict get $db dx]; set yb [dict get $db dy]
        # Tap leftmost drain of db (xb_l = x0 + 0.20) so n1 & n2 don't overlap!
        set xb_l [expr {[dict get $db x1] + 0.20}]
        sky_via_m1_m2 $xa $ya
        sky_via_m1_m2 $xb_l $yb
        sky_wire metal2 0.24 [list [list $xa $ya] [list $xa $y_st] [list $xb_l $y_st] [list $xb_l $yb]]
    }

    set y_a 4.10
    set y_b 4.95
    set y_c 5.80
    set y_y 6.65

    # a: m_p1.G & m_n1.G (1.73)
    set gx1 [dict get $m_p1 gx]
    sky_wire metal2 0.22 [list [list 0.15 $y_a] [list $gx1 $y_a]]
    sky_via_m1_m2 $gx1 [dict get $m_n1 gy]
    sky_wire metal2 0.22 [list [list $gx1 [dict get $m_n1 gy]] [list $gx1 $y_a]]
    drop_m3_to_m2 $gx1 [dict get $m_p1 gy] $y_a

    # b: m_p2.G & m_n2.G (4.73)
    set gx2 [dict get $m_p2 gx]
    sky_wire metal2 0.22 [list [list 0.15 $y_b] [list $gx2 $y_b]]
    drop_m3_to_m2 $gx2 [dict get $m_n2 gy] $y_b
    drop_m3_to_m2 $gx2 [dict get $m_p2 gy] $y_b

    # c: m_p3.G & m_n3.G (7.73)
    set gx3 [dict get $m_p3 gx]
    sky_wire metal2 0.22 [list [list 0.15 $y_c] [list $gx3 $y_c]]
    drop_m3_to_m2 $gx3 [dict get $m_n3 gy] $y_c
    drop_m3_to_m2 $gx3 [dict get $m_p3 gy] $y_c

    # y: m_p1.D & m_n1.D (stub left to 0.45), m_p2.D (stub left to 3.45), m_p3.D (stub right to 9.05) -> y_y
    set x_y1 0.45
    set x_y2 3.45
    set x_y3 9.05
    sky_wire metal1 0.24 [list [list [dict get $m_p1 dx] [dict get $m_p1 dy]] [list $x_y1 [dict get $m_p1 dy]]]
    sky_wire metal1 0.24 [list [list [dict get $m_n1 dx] [dict get $m_n1 dy]] [list $x_y1 [dict get $m_n1 dy]]]
    sky_wire metal1 0.24 [list [list [dict get $m_p2 dx] [dict get $m_p2 dy]] [list $x_y2 [dict get $m_p2 dy]]]
    sky_wire metal1 0.24 [list [list [dict get $m_p3 dx] [dict get $m_p3 dy]] [list $x_y3 [dict get $m_p3 dy]]]
    drop_m3_to_m2 $x_y1 [dict get $m_p1 dy] $y_y
    drop_m3_to_m2 $x_y1 [dict get $m_n1 dy] $y_y
    drop_m3_to_m2 $x_y2 [dict get $m_p2 dy] $y_y
    drop_m3_to_m2 $x_y3 [dict get $m_p3 dy] $y_y
    sky_wire metal2 0.22 [list [list $x_y1 $y_y] [list [expr {$W - 0.15}] $y_y]]

    sky_label metal2 a   0.20 $y_a 1
    sky_label metal2 b   0.20 $y_b 2
    sky_label metal2 c   0.20 $y_c 3
    sky_label metal2 y   [expr {$W - 0.20}] $y_y 4
    sky_label metal2 vdd 0.30 11.16 5
    sky_label metal2 vss 0.30  0.24 6
    save pfd_nand3
    check_cell_drc pfd_nand3
}

# ----------------------------------------------------------------------------
# 5. Static Resettable DFF with D=VDD (clk rst_b q qb vdd vss)
#    6 gates in 1 row [X = 0..56.0, Y = 0..11.4] + 8-track bus above [Y = 12.2..18.6]
# ----------------------------------------------------------------------------
proc build_pfd_dff_d1 {} {
    cellname create pfd_dff_d1
    load pfd_dff_d1

    proc pc {cname inst x y} {
        sky_box $x $y $x $y
        getcell $cname child 0 0
        identify $inst
    }

    set x1  2.40  ;# xg1 [ 2.40 ..  9.20]
    set x2 12.60  ;# xg2 [12.60 .. 22.40]
    set x3 25.80  ;# xg3 [25.80 .. 35.60]
    set x4 39.00  ;# xg4 [39.00 .. 45.80]
    set x5 49.20  ;# xq  [49.20 .. 56.00]
    set x6 59.40  ;# xqb [59.40 .. 69.20]
    set W  71.20

    pc pfd_nand2 xg1 $x1 0.0
    pc pfd_nand3 xg2 $x2 0.0
    pc pfd_nand3 xg3 $x3 0.0
    pc pfd_nand2 xg4 $x4 0.0
    pc pfd_nand2 xq  $x5 0.0
    pc pfd_nand3 xqb $x6 0.0

    # Bridge VDD (y=11.16) & VSS (y=0.24) continuously across all 6 gates on met2
    sky_rect metal2 0.0  0.04 $W  0.44
    sky_rect metal2 0.0 10.96 $W 11.36

    # Top horizontal bus above gates (8 tracks on met2, pitch = 0.85 um, Y = 12.20 .. 18.15):
    set y_clk  12.20
    set y_rst  13.05
    set y_g1   13.90
    set y_g2   14.75
    set y_g3   15.60
    set y_g4   16.45
    set y_q    17.30
    set y_qb   18.15

    proc tap_bus {x_pin y_pin x_col y_bus} {
        sky_wire metal2 0.22 [list [list $x_pin $y_pin] [list $x_col $y_pin]]
        sky_via_m2_m3 $x_col $y_pin
        sky_wire metal3 0.30 [list [list $x_col $y_pin] [list $x_col $y_bus]]
        sky_via_m2_m3 $x_col $y_bus
    }

    # Draw horizontal metal2 bus tracks (g1 connects locally at X=9.90, no top bus needed!)
    sky_wire metal2 0.22 [list [list 0.15 $y_clk] [list 27.50 $y_clk]]
    sky_wire metal2 0.22 [list [list 0.15 $y_rst] [list 58.70 $y_rst]]
    sky_wire metal2 0.22 [list [list 1.60 $y_g2]  [list 50.00 $y_g2]]
    sky_wire metal2 0.22 [list [list 36.30 $y_g3] [list 56.70 $y_g3]]
    sky_wire metal2 0.22 [list [list 0.60 $y_g4]  [list 46.50 $y_g4]]
    sky_wire metal2 0.22 [list [list 57.70 $y_q]  [list [expr {$W - 0.15}] $y_q]]
    sky_wire metal2 0.22 [list [list 48.50 $y_qb] [list [expr {$W - 0.15}] $y_qb]]

    # Corridor 0 [0.0..2.4]: xg1.a=g4 (X=0.60), xg1.b=g2 (X=1.60)
    tap_bus [expr {$x1+0.20}] 4.10  0.60 $y_g4
    tap_bus [expr {$x1+0.20}] 4.95  1.60 $y_g2

    # Corridor 1 [9.2..12.6]: g1 (xg1.y=6.65 -> xg2.a=4.10 direct on X=9.90!), clk (xg2.b @ 10.90), rst_b (xg2.c @ 11.90)
    sky_wire metal2 0.22 [list [list [expr {$x1+6.60}] 6.65] [list 9.90 6.65]]
    sky_wire metal2 0.22 [list [list 9.90 4.10] [list [expr {$x2+0.20}] 4.10]]
    sky_wire metal3 0.30 [list [list 9.90 4.10] [list 9.90 6.65]]
    sky_via_m2_m3 9.90 4.10; sky_via_m2_m3 9.90 6.65
    tap_bus [expr {$x2+0.20}] 4.95 10.90 $y_clk
    tap_bus [expr {$x2+0.20}] 5.80 11.90 $y_rst

    # Corridor 2 [22.4..25.8]: g2 (xg2.y=6.65 & xg3.a=4.10 -> X=23.10 -> y_g2), clk (xg3.b @ 24.10), g4 (xg3.c @ 25.10)
    sky_wire metal2 0.22 [list [list [expr {$x2+9.60}] 6.65] [list 23.10 6.65]]
    sky_wire metal2 0.22 [list [list 23.10 4.10] [list [expr {$x3+0.20}] 4.10]]
    sky_wire metal3 0.30 [list [list 23.10 4.10] [list 23.10 $y_g2]]
    foreach yv [list 4.10 6.65 $y_g2] { sky_via_m2_m3 23.10 $yv }
    tap_bus [expr {$x3+0.20}] 4.95 24.10 $y_clk
    tap_bus [expr {$x3+0.20}] 5.80 25.10 $y_g4

    # Corridor 3 [35.6..39.0]: g3 (xg3.y=6.65 & xg4.a=4.10 -> X=36.30 -> y_g3), rst_b (xg4.b @ 37.50)
    sky_wire metal2 0.22 [list [list [expr {$x3+9.60}] 6.65] [list 36.30 6.65]]
    sky_wire metal2 0.22 [list [list 36.30 4.10] [list [expr {$x4+0.20}] 4.10]]
    sky_wire metal3 0.30 [list [list 36.30 4.10] [list 36.30 $y_g3]]
    foreach yv [list 4.10 6.65 $y_g3] { sky_via_m2_m3 36.30 $yv }
    tap_bus [expr {$x4+0.20}] 4.95 37.50 $y_rst

    # Corridor 4 [45.8..49.2]: g4 (xg4.y=6.65 @ 46.50), g2 (xq.a=4.10 @ 47.50), qb (xq.b=4.95 @ 48.50)
    tap_bus [expr {$x4+6.60}] 6.65 46.50 $y_g4
    tap_bus [expr {$x5+0.20}] 4.10 47.50 $y_g2
    tap_bus [expr {$x5+0.20}] 4.95 48.50 $y_qb

    # Corridor 5 [56.0..59.4]: g3 (xqb.a=4.10 @ 56.70), q (xq.y=6.65 & xqb.b=4.95 @ 57.70 -> y_q), rst_b (xqb.c=5.80 @ 58.70)
    tap_bus [expr {$x6+0.20}] 4.10 56.70 $y_g3
    sky_wire metal2 0.22 [list [list [expr {$x5+6.60}] 6.65] [list 57.70 6.65]]
    sky_wire metal2 0.22 [list [list 57.70 4.95] [list [expr {$x6+0.20}] 4.95]]
    sky_wire metal3 0.30 [list [list 57.70 4.95] [list 57.70 $y_q]]
    foreach yv [list 4.95 6.65 $y_q] { sky_via_m2_m3 57.70 $yv }
    tap_bus [expr {$x6+0.20}] 5.80 58.70 $y_rst

    # Right of xqb: qb (xqb.y=6.65 @ 70.00 -> y_qb)
    tap_bus [expr {$x6+9.60}] 6.65 70.00 $y_qb

    # .subckt pfd_dff_d1 clk rst_b q qb vdd vss
    sky_label metal2 clk   0.20 $y_clk 1
    sky_label metal2 rst_b 0.20 $y_rst 2
    sky_label metal2 q     [expr {$W - 0.20}] $y_q  3
    sky_label metal2 qb    [expr {$W - 0.20}] $y_qb 4
    sky_label metal2 vdd   0.30 11.16  5
    sky_label metal2 vss   0.30  0.24  6

    save pfd_dff_d1
    check_cell_drc pfd_dff_d1
}

# ----------------------------------------------------------------------------
# 6. Skew-Matched Complementary Output Driver (in out outb vdd vss)
#    [X = 0..22.8, Y = 0..15.2]
# ----------------------------------------------------------------------------
proc build_pfd_comp_drv {} {
    cellname create pfd_comp_drv
    load pfd_comp_drv

    proc pc {cname inst x y} {
        sky_box $x $y $x $y
        getcell $cname child 0 0
        identify $inst
    }

    # Row: xtg (4.8) | xinvb (3.6) | xinv1 (3.6) | xinv2 (3.6)
    set x1  1.40  ;# xtg   [ 1.40 ..  6.20]
    set x2  8.00  ;# xinvb [ 8.00 .. 11.60]
    set x3 13.40  ;# xinv1 [13.40 .. 17.00]
    set x4 18.80  ;# xinv2 [18.80 .. 22.40]
    set W  24.00

    pc pfd_tg_12_06  xtg   $x1 0.0
    pc pfd_inv_24_12 xinvb $x2 0.0
    pc pfd_inv_16_08 xinv1 $x3 0.0
    pc pfd_inv_24_12 xinv2 $x4 0.0

    sky_rect metal2 0.0  0.04 $W  0.44
    sky_rect metal2 0.0 10.96 $W 11.36

    # Top bus above row (3 tracks on met2: in=12.20, outb=13.05, out=13.90)
    set y_in   12.20
    set y_outb 13.05
    set y_out  13.90

    # in -> xtg.in (1.60, 4.10) & xinv1.in (13.60, 4.10)
    sky_wire metal2 0.22 [list [list 0.15 $y_in] [list 12.80 $y_in]]
    sky_wire metal2 0.22 [list [list 0.70 4.10] [list 1.60 4.10]]
    sky_wire metal3 0.30 [list [list 0.70 4.10] [list 0.70 $y_in]]
    sky_via_m2_m3 0.70 4.10; sky_via_m2_m3 0.70 $y_in

    sky_wire metal2 0.22 [list [list 12.80 4.10] [list 13.60 4.10]]
    sky_wire metal3 0.30 [list [list 12.80 4.10] [list 12.80 $y_in]]
    sky_via_m2_m3 12.80 4.10; sky_via_m2_m3 12.80 $y_in

    # n_tg: xtg.out (6.00, 6.65) -> xinvb.in (8.20, 4.10) directly on met2 at X=7.10
    sky_wire metal2 0.22 [list [list 6.00 6.65] [list 7.10 6.65] [list 7.10 4.10] [list 8.20 4.10]]

    # outb: xinvb.out (11.40, 6.65) -> X=11.90 up to y_outb -> right pin
    sky_wire metal2 0.22 [list [list 11.40 6.65] [list 11.90 6.65]]
    sky_wire metal3 0.30 [list [list 11.90 6.65] [list 11.90 $y_outb]]
    sky_via_m2_m3 11.90 6.65; sky_via_m2_m3 11.90 $y_outb
    sky_wire metal2 0.22 [list [list 11.90 $y_outb] [list [expr {$W - 0.15}] $y_outb]]

    # n_inv: xinv1.out (16.80, 6.65) -> xinv2.in (19.00, 4.10) directly on met2 at X=17.90
    sky_wire metal2 0.22 [list [list 16.80 6.65] [list 17.90 6.65] [list 17.90 4.10] [list 19.00 4.10]]

    # out: xinv2.out (22.20, 6.65) -> X=23.10 up to y_out -> right pin
    sky_wire metal2 0.22 [list [list 22.20 6.65] [list 23.10 6.65]]
    sky_wire metal3 0.30 [list [list 23.10 6.65] [list 23.10 $y_out]]
    sky_via_m2_m3 23.10 6.65; sky_via_m2_m3 23.10 $y_out
    sky_wire metal2 0.22 [list [list 23.10 $y_out] [list [expr {$W - 0.15}] $y_out]]

    # .subckt pfd_comp_drv in out outb vdd vss
    sky_label metal2 in   0.20 $y_in   1
    sky_label metal2 out  [expr {$W - 0.20}] $y_out  2
    sky_label metal2 outb [expr {$W - 0.20}] $y_outb 3
    sky_label metal2 vdd  0.30 11.16   4
    sky_label metal2 vss  0.30  0.24   5

    save pfd_comp_drv
    check_cell_drc pfd_comp_drv
}

# ----------------------------------------------------------------------------
# 7. Top-Level Tri-State PFD (ref fb up upb dn dnb vdd vss)
#    Symmetric 3-Row Macro:
#      Row 0 (Bottom, Y= 2.0): Xdff_dn (2.0..73.2) + Xdrv_dn (77.0..101.0)
#      Row 1 (Middle, Y=23.0): Reset NAND2 + 2-Stage Delay (Xrd1, Xrd2)
#      Row 2 (Top,    Y=37.0): Xdff_up (2.0..73.2) + Xdrv_up (77.0..101.0)
#    Outer P-Tap Substrate Guard Ring: [-0.8..104.2, -0.8..58.4]
# ----------------------------------------------------------------------------
proc build_pfd_tristate {} {
    cellname create pfd_tristate
    load pfd_tristate

    proc pc {cname inst x y} {
        sky_box $x $y $x $y
        getcell $cname child 0 0
        identify $inst
    }

    # Bottom row (DN path): Y = 2.0
    pc pfd_dff_d1   xdff_dn  2.0  2.0
    pc pfd_comp_drv xdrv_dn 77.0  2.0

    # Middle row (Reset path): Y = 23.0 -> xrst_nand (6.8), xrd1 (3.6), xrd2 (3.6) + shared NWELL
    pc pfd_nand2        xrst_nand 54.0 23.0
    pc pfd_inv_16_08_18 xrd1      62.4 23.0
    pc pfd_inv_24_12_18 xrd2      67.6 23.0
    sky_rect nwell 53.75 31.15 71.45 34.60

    # Top row (UP path): Y = 37.0 (exact mirror of DN row for zero phase offset!)
    pc pfd_dff_d1   xdff_up  2.0 37.0
    pc pfd_comp_drv xdrv_up 77.0 37.0

    # Outer P-Tap Guard Ring: [-0.8 .. 104.2, -0.8 .. 58.4]
    sky_draw_tap ptap -0.80 -0.80 104.20 -0.32
    sky_draw_tap ptap -0.80 57.92 104.20 58.40
    sky_draw_tap ptap -0.80 -0.80  -0.32 58.40
    sky_draw_tap ptap 103.72 -0.80 104.20 58.40
    sky_via_m1_m2 0.20 -0.56; sky_via_m1_m2 52.0 -0.56; sky_via_m1_m2 103.0 -0.56
    sky_via_m1_m2 0.20 58.16; sky_via_m1_m2 52.0 58.16; sky_via_m1_m2 103.0 58.16
    sky_rect metal2 -0.76 -0.76 104.16 -0.36
    sky_rect metal2 -0.76 57.96 104.16 58.36

    # --- Power Distribution (VDD & VSS) ---
    # VSS horizontal met2 rails: Row0=2.24, Row1=23.24, Row2=37.24
    sky_rect metal2 0.40  2.04 103.20  2.44
    sky_rect metal2 0.40 23.04  72.00 23.44
    sky_rect metal2 0.40 37.04 103.20 37.44
    # Left & Right VSS vertical met3 trunks (X=0.60, X=102.90)
    sky_wire metal3 0.50 [list [list   0.60 -0.56] [list   0.60 58.16]]
    foreach yv {-0.56 2.24 23.24 37.24 58.16} { sky_via_m2_m3 0.60 $yv }
    sky_wire metal3 0.50 [list [list 102.90 -0.56] [list 102.90 58.16]]
    foreach yv {-0.56 2.24 37.24 58.16} { sky_via_m2_m3 102.90 $yv }

    # VDD horizontal met2 rails: Row0=13.16, Row1=34.16 (extended to X=76.0), Row2=48.16
    sky_rect metal2 1.80 12.96 101.20 13.36
    sky_rect metal2 53.80 33.96  76.00 34.36
    sky_rect metal2 1.80 47.96 101.20 48.36
    # Central VDD vertical met3 trunk (X = 75.60 -> 1.40 um clear of q_dn/q_up at X=74.20!)
    sky_wire metal3 0.50 [list [list 75.60 13.16] [list 75.60 48.16]]
    foreach yv {13.16 34.16 48.16} { sky_via_m2_m3 75.60 $yv }

    # --- Signal Routing ---
    # 1) q_dn: Xdff_dn.q (73.0, 19.30) -> Xdrv_dn.in (77.2, 14.20) & Xrst_nand.b (54.2, 27.95)
    sky_wire metal2 0.22 [list [list 73.00 19.30] [list 74.20 19.30]]
    sky_wire metal2 0.22 [list [list 74.20 14.20] [list 77.20 14.20]]
    sky_wire metal3 0.30 [list [list 74.20 14.20] [list 74.20 21.80]]
    sky_via_m2_m3 74.20 14.20; sky_via_m2_m3 74.20 19.30; sky_via_m2_m3 74.20 21.80
    sky_wire metal2 0.22 [list [list 52.80 21.80] [list 74.20 21.80]]
    sky_wire metal3 0.30 [list [list 52.80 21.80] [list 52.80 27.95]]
    sky_via_m2_m3 52.80 21.80; sky_via_m2_m3 52.80 27.95
    sky_wire metal2 0.22 [list [list 52.80 27.95] [list 54.20 27.95]]

    # 2) q_up: Xdff_up.q (73.0, 54.30) -> Xdrv_up.in (77.2, 49.20) & Xrst_nand.a (54.2, 27.10)
    sky_wire metal2 0.22 [list [list 73.00 54.30] [list 74.20 54.30]]
    sky_wire metal2 0.22 [list [list 74.20 49.20] [list 77.20 49.20]]
    sky_wire metal3 0.30 [list [list 74.20 35.60] [list 74.20 54.30]]
    sky_via_m2_m3 74.20 35.60; sky_via_m2_m3 74.20 49.20; sky_via_m2_m3 74.20 54.30
    sky_wire metal2 0.22 [list [list 51.80 35.60] [list 74.20 35.60]]
    sky_wire metal3 0.30 [list [list 51.80 27.10] [list 51.80 35.60]]
    sky_via_m2_m3 51.80 27.10; sky_via_m2_m3 51.80 35.60
    sky_wire metal2 0.22 [list [list 51.80 27.10] [list 54.20 27.10]]

    # 3) Reset chain: xrst_nand.y (60.6, 29.65) -> xrd1.in (62.6, 27.10); xrd1.out (65.8, 29.65) -> xrd2.in (67.8, 27.10)
    sky_wire metal2 0.22 [list [list 60.60 29.65] [list 61.60 29.65] [list 61.60 27.10] [list 62.60 27.10]]
    sky_wire metal2 0.22 [list [list 65.80 29.65] [list 66.80 29.65] [list 66.80 27.10] [list 67.80 27.10]]

    # 4) rst_b: xrd2.out (71.0, 29.65) -> X=72.20 up to y=36.35 -> left to X=1.55 -> vertical met3 to Xdff_dn (15.05) & Xdff_up (50.05)
    sky_wire metal2 0.22 [list [list 71.00 29.65] [list 72.20 29.65]]
    sky_wire metal3 0.30 [list [list 72.20 29.65] [list 72.20 36.35]]
    sky_via_m2_m3 72.20 29.65; sky_via_m2_m3 72.20 36.35
    sky_wire metal2 0.22 [list [list  1.55 36.35] [list 72.20 36.35]]
    sky_wire metal3 0.30 [list [list  1.55 15.05] [list  1.55 50.05]]
    foreach yv {15.05 36.35 50.05} { sky_via_m2_m3 1.55 $yv }
    sky_wire metal2 0.22 [list [list  1.55 15.05] [list  2.30 15.05]]
    sky_wire metal2 0.22 [list [list  1.55 50.05] [list  2.30 50.05]]

    # --- Output & Input Pin Stubs ---
    # ref -> Xdff_up.clk (2.20, 49.20); fb -> Xdff_dn.clk (2.20, 14.20)
    sky_wire metal2 0.24 [list [list 1.00 49.20] [list 2.30 49.20]]
    sky_wire metal2 0.24 [list [list 1.00 14.20] [list 2.30 14.20]]
    # up/upb -> Xdrv_up (100.8, 50.90/50.05); dn/dnb -> Xdrv_dn (100.8, 15.90/15.05)
    sky_wire metal2 0.24 [list [list 100.70 50.90] [list 102.00 50.90]]
    sky_wire metal2 0.24 [list [list 100.70 50.05] [list 102.00 50.05]]
    sky_wire metal2 0.24 [list [list 100.70 15.90] [list 102.00 15.90]]
    sky_wire metal2 0.24 [list [list 100.70 15.05] [list 102.00 15.05]]

    # .subckt pfd_tristate ref fb up upb dn dnb vdd vss
    sky_label metal2 ref  1.15 49.20 1
    sky_label metal2 fb   1.15 14.20 2
    sky_label metal2 up  101.85 50.90 3
    sky_label metal2 upb 101.85 50.05 4
    sky_label metal2 dn  101.85 15.90 5
    sky_label metal2 dnb 101.85 15.05 6
    sky_label metal3 vdd  75.60 48.16 7
    sky_label metal3 vss   0.60 58.16 8

    save pfd_tristate
    check_cell_drc pfd_tristate
}

file mkdir layout/pfd
cd layout/pfd
build_pfd_inv pfd_inv_16_08    1.6 0.8 0.15
build_pfd_inv pfd_inv_24_12    2.4 1.2 0.15
build_pfd_inv pfd_inv_16_08_18 1.6 0.8 0.18
build_pfd_inv pfd_inv_24_12_18 2.4 1.2 0.18
build_pfd_tg  pfd_tg_12_06     1.2 0.6 0.15
build_pfd_nand2
build_pfd_nand3
build_pfd_dff_d1
build_pfd_comp_drv
build_pfd_tristate

writeall force
gds write pfd_tristate.gds

# 1. Extract LVS netlist
load pfd_tristate
extract all
ext2spice lvs
ext2spice subcircuits top on
ext2spice -o pfd_tristate_lvs.spice

# 2. Extract flat Post-Layout PEX netlist (C + coupling, zero floating/negative caps!)
extract all
ext2spice lvs
ext2spice hierarchy off
ext2spice cthresh 0.01
ext2spice rthresh 100
ext2spice subcircuits top on
ext2spice -o pfd_tristate_pex.spice

quit -noprompt
