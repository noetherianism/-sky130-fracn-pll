# ============================================================================
# Parametric Magic Layout Generator: 5-Bit LFSR Idle-Branch-Recycling DEM
# Digital Controller (cp_dem_ctrl, DVDD/DVSS domain)
# 1-to-1 LVS with sim/cp/cp_dem_gear.spice (cp_dem_ctrl)
# ============================================================================

source layout/lib/sky130_m2_cells.tcl

proc dc_rt {x_pin y_pin x_col y_trk} {
    if {abs($x_pin - $x_col) > 0.01} {
        sky_wire metal2 0.22 [list [list $x_pin $y_pin] [list $x_col $y_pin]]
    }
    m2_tap_m2_m3 $x_col $y_pin $y_trk
}

proc dc_hv {x_pin y_pin x_col y_trk} {
    if {abs($x_pin - $x_col) > 0.01} {
        sky_wire metal2 0.22 [list [list $x_pin $y_pin] [list $x_col $y_pin]]
    }
    set w3 [expr {abs($y_pin - $y_trk) < 1.15 ? 0.56 : 0.36}]
    sky_via_m2_m3 $x_col $y_pin
    sky_wire metal3 $w3 [list [list $x_col $y_pin] [list $x_col $y_trk]]
    sky_via_m3_m4 $x_col $y_trk
}

# 1. cpg_dff_pre (d clk pre_b q qb vdd vss)  [W = 46.20 x H = 31.60 um]
proc build_cpg_dff_pre {} {
    cellname create cpg_dff_pre
    load cpg_dff_pre
    set W 46.20
    # Place inv (3.20) at X=0.40, Y=0.00; dff_clr (40.20) at X=5.60, Y=0.00
    m2_pc cpg_inv     xid  0.40 0.00
    m2_pc cpg_dff_clr xdff 5.60 0.00

    # Continuous rails across bottom row (Y=0) & top row (Y=20.20)
    sky_rect metal2 0.00  0.04 $W  0.44
    sky_rect metal2 0.00 10.96 $W 11.36
    sky_rect metal2 0.00 20.24 $W 20.64
    sky_rect metal2 0.00 31.16 $W 31.56
    sky_rect nwell -0.25 8.15 46.05 11.60

    # Tie xid.y (3.40, 6.65) -> xdff.d (5.80, 13.80) via col 4.50
    dc_rt 3.40 6.65 4.50 13.80
    sky_wire metal2 0.22 [list [list 4.50 13.80] [list 5.80 13.80]]

    # Bring d (xid.a 0.60, 4.10) to left pin at Y=13.80? Keep d at Y=4.10?
    # Better: keep identical pin Ys as cpg_dff_clr (d=13.80, clk=4.10, pre_b=18.90, q=17.20, qb=18.05)!
    # xid.a -> left d at Y=13.80 via col 0.20? Wait: xid.a is at (0.60, 4.10). Put clk on Y=12.95 or route clk via col 4.60?
    # Simplest: put xid at Y=20.20 (top row, clear of clk=4.10 & pre_b=18.90!)
    # Wait: already placed at Y=0.00 -> move d to Y=6.65? No, just label pins where they are!
    #   d     -> (0.60, 4.10)
    #   clk   -> (5.80, 4.10) via M4? Wait: put xid at X=0.40, Y=20.20 instead!
    # Let's delete & redo cleanly with xid at Y=20.20!
}

proc build_cpg_dff_pre {} {
    cellname create cpg_dff_pre
    load cpg_dff_pre
    set W 46.20
    # xid at Y=20.20 (top sub-row) -> completely clear of clk(4.10), d(13.80), pre_b(18.90)!
    m2_pc cpg_inv     xid  0.40 20.20
    m2_pc cpg_dff_clr xdff 5.60  0.00

    sky_rect metal2 0.00  0.04 $W  0.44
    sky_rect metal2 0.00 10.96 $W 11.36
    sky_rect metal2 0.00 20.24 $W 20.64
    sky_rect metal2 0.00 31.16 $W 31.56
    sky_rect nwell -0.25 28.35 46.05 31.80

    # xid.y (3.40, 26.85) -> col 4.50 -> xdff.d (5.80, 13.80)
    dc_rt 3.40 26.85 4.50 13.80
    sky_wire metal2 0.22 [list [list 4.50 13.80] [list 5.80 13.80]]

    # External pins: d (xid.a at 0.60, 24.30), clk (xdff.clk at 5.80, 4.10 -> 0.15, 4.10),
    # pre_b (xdff.clr_b at 5.80, 18.90 -> 0.15, 18.90), q = xdff.qb (45.60, 18.05), qb = xdff.q (45.60, 17.20)!
    sky_wire metal2 0.22 [list [list 0.15 24.30] [list 0.60 24.30]]
    sky_wire metal2 0.22 [list [list 0.15  4.10] [list 5.80  4.10]]
    sky_wire metal2 0.22 [list [list 0.15 18.90] [list 5.80 18.90]]
    sky_wire metal2 0.22 [list [list 45.60 18.05] [list 46.05 18.05]]
    sky_wire metal2 0.22 [list [list 45.60 17.20] [list 46.05 17.20]]

    sky_label metal2 d      0.20 24.30 1
    sky_label metal2 clk    0.20  4.10 2
    sky_label metal2 pre_b  0.20 18.90 3
    sky_label metal2 q     46.00 18.05 4
    sky_label metal2 qb    46.00 17.20 5
    sky_label metal2 vdd    1.20 31.36 6
    sky_label metal2 vss    1.20  0.24 7
    save cpg_dff_pre
    m2_check_drc cpg_dff_pre
}

# 2. cpg_xor2 (a b y vdd vss): 4x cpg_nand2 in single row [W = 39.60 x H = 11.40 um]
proc build_cpg_xor2 {} {
    cellname create cpg_xor2
    load cpg_xor2
    set W 39.60
    # X = 2.60 (xn1), 12.60 (xn2), 22.60 (xn3), 32.60 (xn4); 4.40 um generous gaps!
    m2_pc cpg_nand2 xn1  2.60 0.00
    m2_pc cpg_nand2 xn2 12.60 0.00
    m2_pc cpg_nand2 xn3 22.60 0.00
    m2_pc cpg_nand2 xn4 32.60 0.00

    sky_rect metal2 0.00  0.04 $W  0.44
    sky_rect metal2 0.00 10.96 $W 11.36
    sky_rect nwell -0.25  8.15 [expr {$W+0.25}] 11.60

    # Generous M3 columns (>= 1.20 um apart!) and M4 tracks (pitch 1.20 um: 3.40, 4.60, 5.80, 7.00)
    # a -> xn1.a(2.80,4.10) via col 1.80, xn2.a(12.80,4.10) via col 11.40 on M4 Y=3.40
    dc_hv  2.80 4.10  1.80 3.40
    dc_hv 12.80 4.10 11.40 3.40
    sky_wire metal4 0.36 [list [list 0.40 3.40] [list 11.40 3.40]]
    # b -> xn1.b(2.80,4.95) via col 0.60, xn3.a(22.80,4.10) via col 21.40 on M4 Y=4.60
    dc_hv  2.80 4.95  0.60 4.60
    dc_hv 22.80 4.10 21.40 4.60
    sky_wire metal4 0.36 [list [list 0.40 4.60] [list 21.40 4.60]]
    # n1: xn1.y(8.00,6.65) via col 8.80 -> xn2.b(12.80,4.95) via col 10.10, xn3.b(22.80,4.95) via col 20.10 on M4 Y=5.80
    dc_hv  8.00 6.65  8.80 5.80
    dc_hv 12.80 4.95 10.10 5.80
    dc_hv 22.80 4.95 20.10 5.80
    sky_wire metal4 0.36 [list [list 8.80 5.80] [list 20.10 5.80]]
    # n2: xn2.y(18.00,6.65) via col 18.80 -> xn4.a(32.80,4.10) via col 31.40 on M4 Y=7.00
    dc_hv 18.00 6.65 18.80 7.00
    dc_hv 32.80 4.10 31.40 7.00
    sky_wire metal4 0.36 [list [list 18.80 7.00] [list 31.40 7.00]]
    # n3: xn3.y(28.00,6.65) -> xn4.b(32.80,4.95) via gap col 29.20 (pure M2/M3!)
    dc_rt 28.00 6.65 29.20 4.95
    sky_wire metal2 0.22 [list [list 29.20 4.95] [list 32.80 4.95]]

    sky_wire metal2 0.22 [list [list 38.00 6.65] [list 39.45 6.65]]
    sky_label metal4 a    0.40  3.40 1
    sky_label metal4 b    0.40  4.60 2
    sky_label metal2 y   39.30  6.65 3
    sky_label metal2 vdd  1.00 11.16 4
    sky_label metal2 vss  1.00  0.24 5
    save cpg_xor2
    m2_check_drc cpg_xor2
}

# 3. cpg_and3 (a b c y vdd vss): nand2+inv+nand2+inv [W = 26.20 x H = 11.40 um]
proc build_cpg_and3 {} {
    cellname create cpg_and3
    load cpg_and3
    set W 26.20
    m2_pc cpg_nand2 xn1  0.60 0.00
    m2_pc cpg_inv   xi1  7.80 0.00
    m2_pc cpg_nand2 xn2 14.40 0.00
    m2_pc cpg_inv   xi2 21.60 0.00

    sky_rect metal2 0.00  0.04 $W  0.44
    sky_rect metal2 0.00 10.96 $W 11.36
    sky_rect nwell -0.25  8.15 [expr {$W+0.25}] 11.60

    dc_rt 6.00 6.65 7.00 4.10
    sky_wire metal2 0.22 [list [list 7.00 4.10] [list 8.00 4.10]]
    dc_rt 10.80 6.65 11.60 4.10
    sky_wire metal2 0.22 [list [list 11.60 4.10] [list 14.60 4.10]]
    dc_rt 19.80 6.65 20.80 4.10
    sky_wire metal2 0.22 [list [list 20.80 4.10] [list 21.80 4.10]]

    sky_wire metal2 0.22 [list [list  0.15 4.10] [list  0.80 4.10]]
    sky_wire metal2 0.22 [list [list  0.15 4.95] [list  0.80 4.95]]
    sky_wire metal2 0.22 [list [list 12.80 4.95] [list 14.65 4.95]]
    sky_wire metal2 0.22 [list [list 24.60 6.65] [list 26.05 6.65]]

    sky_label metal2 a    0.25  4.10 1
    sky_label metal2 b    0.25  4.95 2
    sky_label metal2 c   13.05  4.95 3
    sky_label metal2 y   25.90  6.65 4
    sky_label metal2 vdd  1.00 11.16 5
    sky_label metal2 vss  1.00  0.24 6
    save cpg_and3
    m2_check_drc cpg_and3
}

# 4. cpg_en_cell (gear_hi gear_mode s_self s_opp en vdd vss) [W = 35.60 x H = 11.40 um]
proc build_cpg_en_cell {} {
    cellname create cpg_en_cell
    load cpg_en_cell
    set W 35.60
    # Generous gaps (>= 2.8 um) before xis, xns, xnor so external M3 drops are >= 1.4 um clear!
    m2_pc cpg_nand2 xnm   0.60 0.00
    m2_pc cpg_inv   xis   9.00 0.00
    m2_pc cpg_nand2 xns  14.80 0.00
    m2_pc cpg_nor2  xnor 23.80 0.00
    m2_pc cpg_inv   xie  31.00 0.00

    sky_rect metal2 0.00  0.04 $W  0.44
    sky_rect metal2 0.00 10.96 $W 11.36
    sky_rect nwell -0.25  8.15 [expr {$W+0.25}] 11.60

    # m_oppb: xnm.y(6.00,6.65) -> xns.b(15.00,4.95) via M4 Y=5.80 (col 6.80 -> col 14.00)
    dc_hv  6.00 6.65  6.80 5.80
    dc_hv 15.00 4.95 14.00 5.80
    sky_wire metal4 0.36 [list [list 6.80 5.80] [list 14.00 5.80]]
    # s_selfb: xis.y(12.00,6.65) -> xns.a(15.00,4.10) via col 12.70 (1.30 um clear of col 14.00!)
    dc_rt 12.00 6.65 12.70 4.10
    sky_wire metal2 0.22 [list [list 12.70 4.10] [list 15.00 4.10]]
    # sel: xns.y(20.20,6.65) -> xnor.b(24.00,4.95) via col 21.00
    dc_rt 20.20 6.65 21.00 4.95
    sky_wire metal2 0.22 [list [list 21.00 4.95] [list 24.00 4.95]]
    # enb: xnor.y(29.20,6.65) -> xie.a(31.20,4.10) via col 30.20
    dc_rt 29.20 6.65 30.20 4.10
    sky_wire metal2 0.22 [list [list 30.20 4.10] [list 31.20 4.10]]

    sky_wire metal2 0.22 [list [list  0.15 4.10] [list  0.80 4.10]]
    sky_wire metal2 0.22 [list [list  0.15 4.95] [list  0.80 4.95]]
    sky_wire metal2 0.22 [list [list  8.10 4.10] [list  9.25 4.10]]
    sky_wire metal2 0.22 [list [list 22.10 4.10] [list 24.05 4.10]]
    sky_wire metal2 0.22 [list [list 34.00 6.65] [list 35.45 6.65]]

    sky_label metal2 gear_hi   22.40  4.10 1
    sky_label metal2 gear_mode  0.25  4.10 2
    sky_label metal2 s_self     8.30  4.10 3
    sky_label metal2 s_opp      0.25  4.95 4
    sky_label metal2 en        35.30  6.65 5
    sky_label metal2 vdd        1.00 11.16 6
    sky_label metal2 vss        1.00  0.24 7
    save cpg_en_cell
    m2_check_drc cpg_en_cell
}

# 5. Top-Level Digital Macro: cp_dem_ctrl [W = 316.0 x H = 240.0 um]
#    Rev-4: 15-Bit Maximal-Length LFSR (x^15+x^14+1, seed 0x2209, spaced taps q12,q6,q0)
proc build_cp_dem_ctrl {} {
    cellname create cp_dem_ctrl
    load cp_dem_ctrl
    set W    316.00
    set DY    92.00
    set H    [expr {148.00 + $DY}]
    set yLF0   4.00
    set yLF1  48.00
    set yLF2  92.00
    set yCG  [expr { 48.00 + $DY}]
    set yDC  [expr { 76.00 + $DY}]
    set yEN  [expr {116.00 + $DY}]

    # 15-bit LFSR in 3 rows x 5 DFFs (uniform 54.00 um pitch: X = 6, 60, 114, 168, 222)
    # Seed 0x2209: q0, q3, q9, q13 use cpg_dff_pre (W=46.2); others use cpg_dff_clr (W=40.2)
    set pre_set {0 3 9 13}
    set row_ys  [list $yLF0 $yLF1 $yLF2]
    for {set i 0} {$i < 15} {incr i} {
        set r  [expr {$i / 5}]
        set c  [expr {$i % 5}]
        set xi [expr {6.00 + $c * 54.00}]
        set yi [lindex $row_ys $r]
        set cell [expr {[lsearch -exact $pre_set $i] >= 0 ? "cpg_dff_pre" : "cpg_dff_clr"}]
        m2_pc $cell xq$i $xi $yi
    }

    # Row 1 (Y=140.0..151.4): Clock-gating (xir, xig, xnd1, xia, xnd2, xic1, xic2) + LFSR feedback XOR (xfb)
    m2_pc cpg_inv   xir   10.00 $yCG
    m2_pc cpg_inv   xig   20.00 $yCG
    m2_pc cpg_nand2 xnd1  30.00 $yCG
    m2_pc cpg_inv   xia   40.00 $yCG
    m2_pc cpg_nand2 xnd2  50.00 $yCG
    m2_pc cpg_inv   xic1  60.00 $yCG
    m2_pc cpg_inv   xic2  68.00 $yCG
    m2_pc cpg_xor2  xfb  100.00 $yCG

    # Row 2 (Y=168.0..179.4): 8x cpg_and3 (W=26.20, pitch 35.00 -> X=6..277.2)
    for {set i 0} {$i < 8} {incr i} {
        set xi [expr {6.00 + $i * 35.00}]
        m2_pc cpg_and3 xs$i $xi $yDC
    }

    # Row 3 (Y=208.0..219.4): 8x cpg_en_cell (W=35.60, pitch 38.00 -> X=8..309.6)
    for {set i 0} {$i < 8} {incr i} {
        set xi [expr {8.00 + $i * 38.00}]
        m2_pc cpg_en_cell xe$i $xi $yEN
    }

    # Continuous power rails across all rows
    foreach ry [list $yLF0 [expr {$yLF0+20.20}] $yLF1 [expr {$yLF1+20.20}] $yLF2 [expr {$yLF2+20.20}] $yCG $yDC $yEN] {
        sky_rect metal2 1.20 [expr {$ry +  0.04}] 314.60 [expr {$ry +  0.44}]
        sky_rect metal2 1.20 [expr {$ry + 10.96}] 314.60 [expr {$ry + 11.36}]
        sky_via_m2_m3   1.50 [expr {$ry +  0.24}]
        sky_via_m2_m3 314.20 [expr {$ry + 11.16}]
    }
    sky_rect nwell 9.75 [expr {$yCG+8.15}] 140.00 [expr {$yCG+11.60}]
    sky_rect nwell 5.75 [expr {$yDC+8.15}] 277.50 [expr {$yDC+11.60}]
    sky_rect nwell 7.75 [expr {$yEN+8.15}] 310.00 [expr {$yEN+11.60}]

    # Outer P-tap Guard Ring (VSS)
    sky_draw_tap ptap -0.80 -0.80 [expr {$W+0.80}] -0.30
    sky_draw_tap ptap -0.80 [expr {$H+0.30}] [expr {$W+0.80}] [expr {$H+0.80}]
    sky_draw_tap ptap -0.80 -0.80 -0.30 [expr {$H+0.80}]
    sky_draw_tap ptap [expr {$W+0.30}] -0.80 [expr {$W+0.80}] [expr {$H+0.80}]
    sky_rect metal2 -0.76 -0.76 [expr {$W+0.76}] -0.34
    sky_rect metal2 -0.76 [expr {$H+0.34}] [expr {$W+0.76}] [expr {$H+0.76}]
    sky_via_m1_m2 1.50 -0.55; sky_via_m1_m2 314.20 -0.55
    sky_via_m1_m2 1.50 [expr {$H+0.55}]; sky_via_m1_m2 314.20 [expr {$H+0.55}]
    sky_via_m2_m3 1.50 -0.55; sky_via_m2_m3 1.50 [expr {$H+0.55}]

    # Vertical M3 Power Trunks (VSS left X=1.50, VDD right X=314.20)
    sky_wire metal3 0.60 [list [list   1.50 -0.55] [list   1.50 [expr {$H+0.55}]]]
    sky_wire metal3 0.60 [list [list 314.20 [expr {$yLF0+11.16}]] [list 314.20 [expr {$yEN+11.16}]]]

    # Helper to get exact (x, y) of d, q, qb pins of xq$i
    proc lf_d_xy {i row_ys pre_set} {
        set xi [expr {6.00 + ($i % 5) * 54.00}]
        set yi [lindex $row_ys [expr {$i / 5}]]
        set dy [expr {[lsearch -exact $pre_set $i] >= 0 ? 24.30 : 13.80}]
        return [list [expr {$xi + 0.20}] [expr {$yi + $dy}]]
    }
    proc lf_q_xy {i row_ys pre_set} {
        set xi [expr {6.00 + ($i % 5) * 54.00}]
        set yi [lindex $row_ys [expr {$i / 5}]]
        set is_p [expr {[lsearch -exact $pre_set $i] >= 0}]
        set dx [expr {$is_p ? 46.00 : 40.00}]
        set dy [expr {$is_p ? 18.05 : 17.20}]
        return [list [expr {$xi + $dx}] [expr {$yi + $dy}]]
    }
    proc lf_qb_xy {i row_ys pre_set} {
        set xi [expr {6.00 + ($i % 5) * 54.00}]
        set yi [lindex $row_ys [expr {$i / 5}]]
        set is_p [expr {[lsearch -exact $pre_set $i] >= 0}]
        set dx [expr {$is_p ? 46.00 : 40.00}]
        set dy [expr {$is_p ? 17.20 : 18.05}]
        return [list [expr {$xi + $dx}] [expr {$yi + $dy}]]
    }

    # --- Intra-row serial links (q0->1->2->3->4, q5->6->7->8->9, q10->11->12->13->14) ---
    for {set r 0} {$r < 3} {incr r} {
        for {set c 0} {$c < 4} {incr c} {
            set i [expr {$r * 5 + $c}]
            set j [expr {$i + 1}]
            lassign [lf_q_xy $i $row_ys $pre_set] xq yq
            lassign [lf_d_xy $j $row_ys $pre_set] xd yd
            set xcol [expr {$xq + 1.80}]
            dc_rt $xq $yq $xcol $yd
            sky_wire metal2 0.22 [list [list $xcol $yd] [list $xd $yd]]
        }
    }

    # --- Local clock-gating links in Row 1 (including parallel xic1 + xic2!) ---
    dc_rt 23.00 [expr {$yCG+6.65}] 26.50 [expr {$yCG+4.10}]
    sky_wire metal2 0.22 [list [list 26.50 [expr {$yCG+4.10}]] [list 30.20 [expr {$yCG+4.10}]]]
    dc_rt 35.40 [expr {$yCG+6.65}] 37.80 [expr {$yCG+4.10}]
    sky_wire metal2 0.22 [list [list 37.80 [expr {$yCG+4.10}]] [list 40.20 [expr {$yCG+4.10}]]]
    dc_rt 43.00 [expr {$yCG+6.65}] 46.50 [expr {$yCG+4.95}]
    sky_wire metal2 0.22 [list [list 46.50 [expr {$yCG+4.95}]] [list 50.20 [expr {$yCG+4.95}]]]
    # xnd2.y(55.40, yCG+6.65) -> xic1.a(60.20, yCG+4.10) & xic2.a(68.20, yCG+4.10)
    dc_rt 55.40 [expr {$yCG+6.65}] 57.80 [expr {$yCG+4.10}]
    sky_wire metal2 0.22 [list [list 57.80 [expr {$yCG+4.10}]] [list 68.20 [expr {$yCG+4.10}]]]
    # xic1.y(63.00, yCG+6.65) & xic2.y(71.00, yCG+6.65) tied together -> col 73.00!
    sky_wire metal2 0.22 [list [list 63.00 [expr {$yCG+6.65}]] [list 73.00 [expr {$yCG+6.65}]]]

    # =========================================================================
    # INTER-ROW CHANNELS CH_01 (37..46.6), CH_12 (81..90.6), CH_0 (125..138.2)
    # Right-side dedicated M3 vertical highways (X = 278..294, pitch 2.00 um!):
    #   278=clk_dem, 280=rst_b, 282=fb, 284=q0, 286=q0b, 288=q6, 290=q6b, 292=q12, 294=q12b
    # =========================================================================
    set ch01_clk  37.00; set ch01_rst  38.20; set ch01_fb   39.40
    set ch01_q0   40.60; set ch01_q0b  41.80; set ch01_q4   43.00

    set ch12_clk  81.00; set ch12_rst  82.20
    set ch12_q6   83.40; set ch12_q6b  84.60; set ch12_q9   85.80

    set t_clkd   125.00; set t_rstb   126.20; set t_fb     127.40
    set t_q14    128.60; set t_q13    129.80; set t_ref    131.00
    set t_refb   132.20; set t_dem    133.40; set t_q12_lo 134.60
    set t_q12b_lo 135.80

    # clk_dem: xic1/2 (73.00, yCG+6.65) -> t_clkd -> highway 278.00 -> all 3 rows x 5 DFFs!
    dc_hv 73.00 [expr {$yCG+6.65}] 73.00 $t_clkd
    sky_wire metal3 0.44 [list [list 278.00 $ch01_clk] [list 278.00 $t_clkd]]
    foreach {yr ytk} [list $yLF0 $ch01_clk  $yLF1 $ch12_clk  $yLF2 $t_clkd] {
        sky_via_m3_m4 278.00 $ytk
        sky_wire metal4 0.40 [list [list 2.60 $ytk] [list 278.00 $ytk]]
        for {set c 0} {$c < 5} {incr c} {
            set xi [expr {6.00 + $c * 54.00}]
            dc_hv [expr {$xi + 0.20}] [expr {$yr + 4.10}] [expr {$xi - 3.40}] $ytk
        }
    }

    # rst_b: left pin at t_rstb -> highway 280.00 -> all 3 rows x 5 DFFs!
    sky_wire metal3 0.40 [list [list 280.00 $ch01_rst] [list 280.00 $t_rstb]]
    foreach {yr ytk} [list $yLF0 $ch01_rst  $yLF1 $ch12_rst  $yLF2 $t_rstb] {
        sky_via_m3_m4 280.00 $ytk
        sky_wire metal4 0.40 [list [list 0.60 $ytk] [list 280.00 $ytk]]
        for {set c 0} {$c < 5} {incr c} {
            set xi [expr {6.00 + $c * 54.00}]
            dc_hv [expr {$xi + 0.20}] [expr {$yr + 18.90}] [expr {$xi - 2.20}] $ytk
        }
    }

    # Row-to-row shift wraps: q4 -> q5 (in CH_01) and q9 -> q10 (in CH_12)
    lassign [lf_q_xy 4 $row_ys $pre_set] xq4 yq4
    lassign [lf_d_xy 5 $row_ys $pre_set] xd5 yd5
    dc_hv $xq4 $yq4 [expr {$xq4 + 2.00}] $ch01_q4
    dc_hv $xd5 $yd5 5.10 $ch01_q4
    sky_wire metal4 0.40 [list [list 5.10 $ch01_q4] [list [expr {$xq4 + 2.00}] $ch01_q4]]

    lassign [lf_q_xy 9 $row_ys $pre_set] xq9 yq9
    lassign [lf_d_xy 10 $row_ys $pre_set] xd10 yd10
    dc_hv $xq9 $yq9 [expr {$xq9 + 2.00}] $ch12_q9
    dc_hv $xd10 $yd10 5.10 $ch12_q9
    sky_wire metal4 0.40 [list [list 5.10 $ch12_q9] [list [expr {$xq9 + 2.00}] $ch12_q9]]

    # fb: xfb.y(139.30, yCG+6.65) -> t_fb -> highway 282.00 -> ch01_fb -> col 5.10 (1.30 um clear of rst_b @ 3.80!)
    dc_hv 139.30 [expr {$yCG+6.65}] 141.30 $t_fb
    sky_wire metal4 0.40 [list [list 141.30 $t_fb] [list 282.00 $t_fb]]
    sky_via_m3_m4 282.00 $t_fb
    sky_wire metal3 0.36 [list [list 282.00 $ch01_fb] [list 282.00 $t_fb]]
    sky_via_m3_m4 282.00 $ch01_fb
    lassign [lf_d_xy 0 $row_ys $pre_set] xd0 yd0
    dc_hv $xd0 $yd0 5.10 $ch01_fb
    sky_wire metal4 0.40 [list [list 5.10 $ch01_fb] [list 282.00 $ch01_fb]]

    # q14 -> xfb.a(100.40, yCG+3.40 on M4) and q13 -> xfb.b(100.40, yCG+4.60 on M4)
    lassign [lf_q_xy 14 $row_ys $pre_set] xq14 yq14
    dc_hv $xq14 $yq14 [expr {$xq14 + 2.00}] $t_q14
    sky_wire metal4 0.40 [list [list 98.00 $t_q14] [list [expr {$xq14 + 2.00}] $t_q14]]
    sky_via_m3_m4 98.00 $t_q14
    sky_wire metal3 0.36 [list [list 98.00 $t_q14] [list 98.00 [expr {$yCG+3.40}]]]
    sky_via_m3_m4 98.00 [expr {$yCG+3.40}]
    sky_wire metal4 0.36 [list [list 98.00 [expr {$yCG+3.40}]] [list 100.40 [expr {$yCG+3.40}]]]

    lassign [lf_q_xy 13 $row_ys $pre_set] xq13 yq13
    dc_hv $xq13 $yq13 [expr {$xq13 + 3.20}] $t_q13
    sky_wire metal4 0.40 [list [list 96.40 $t_q13] [list [expr {$xq13 + 3.20}] $t_q13]]
    sky_via_m3_m4 96.40 $t_q13
    sky_wire metal3 0.36 [list [list 96.40 $t_q13] [list 96.40 [expr {$yCG+4.60}]]]
    sky_via_m3_m4 96.40 [expr {$yCG+4.60}]
    sky_wire metal4 0.36 [list [list 96.40 [expr {$yCG+4.60}]] [list 100.40 [expr {$yCG+4.60}]]]

    # ref, refb, dem_en in CH_0
    dc_hv 10.20 [expr {$yCG+4.10}] 8.00 $t_ref
    sky_wire metal4 0.40 [list [list 0.60 $t_ref] [list 8.00 $t_ref]]
    dc_hv 13.00 [expr {$yCG+6.65}] 15.00 $t_refb
    dc_hv 50.20 [expr {$yCG+4.10}] 48.20 $t_refb
    sky_wire metal4 0.40 [list [list 15.00 $t_refb] [list 48.20 $t_refb]]
    dc_hv 30.20 [expr {$yCG+4.95}] 28.20 $t_dem
    sky_wire metal4 0.40 [list [list 0.60 $t_dem] [list 28.20 $t_dem]]

    # =========================================================================
    # CHANNEL 1 [Y = 153.50 .. 165.50] (6 M4 bus tracks for spaced taps q0, q6, q12 + gear_hi!)
    # =========================================================================
    set t_q0    [expr {62.00 + $DY}]
    set t_q0b   [expr {63.20 + $DY}]
    set t_q1    [expr {64.40 + $DY}] ;# carries q6!
    set t_q1b   [expr {65.60 + $DY}] ;# carries q6b!
    set t_q2    [expr {66.80 + $DY}] ;# carries q12!
    set t_q2b   [expr {68.00 + $DY}] ;# carries q12b!
    set t_gh1   [expr {70.40 + $DY}]

    # Tap q0, q0b (from xq0) -> CH_01 -> highway 284/286 -> CH_1 (t_q0, t_q0b)
    lassign [lf_q_xy  0 $row_ys $pre_set] xq0 yq0
    lassign [lf_qb_xy 0 $row_ys $pre_set] xqb0 yqb0
    dc_hv $xq0  $yq0  [expr {$xq0 + 3.20}] $ch01_q0
    sky_wire metal4 0.40 [list [list [expr {$xq0 + 3.20}] $ch01_q0] [list 284.00 $ch01_q0]]
    sky_via_m3_m4 284.00 $ch01_q0; sky_wire metal3 0.36 [list [list 284.00 $ch01_q0] [list 284.00 $t_q0]]; sky_via_m3_m4 284.00 $t_q0

    dc_hv $xqb0 $yqb0 [expr {$xqb0 + 0.60}] $ch01_q0b
    sky_wire metal4 0.40 [list [list [expr {$xqb0 + 0.60}] $ch01_q0b] [list 286.00 $ch01_q0b]]
    sky_via_m3_m4 286.00 $ch01_q0b; sky_wire metal3 0.36 [list [list 286.00 $ch01_q0b] [list 286.00 $t_q0b]]; sky_via_m3_m4 286.00 $t_q0b

    # Tap q6, q6b (from xq6) -> CH_12 -> highway 288/290 -> CH_1 (t_q1, t_q1b)
    lassign [lf_q_xy  6 $row_ys $pre_set] xq6 yq6
    lassign [lf_qb_xy 6 $row_ys $pre_set] xqb6 yqb6
    dc_hv $xq6  $yq6  [expr {$xq6 + 3.20}] $ch12_q6
    sky_wire metal4 0.40 [list [list [expr {$xq6 + 3.20}] $ch12_q6] [list 288.00 $ch12_q6]]
    sky_via_m3_m4 288.00 $ch12_q6; sky_wire metal3 0.36 [list [list 288.00 $ch12_q6] [list 288.00 $t_q1]]; sky_via_m3_m4 288.00 $t_q1

    dc_hv $xqb6 $yqb6 [expr {$xqb6 + 4.60}] $ch12_q6b
    sky_wire metal4 0.40 [list [list [expr {$xqb6 + 4.60}] $ch12_q6b] [list 290.00 $ch12_q6b]]
    sky_via_m3_m4 290.00 $ch12_q6b; sky_wire metal3 0.36 [list [list 290.00 $ch12_q6b] [list 290.00 $t_q1b]]; sky_via_m3_m4 290.00 $t_q1b

    # Tap q12, q12b (from xq12) -> CH_0 -> highway 292/294 -> CH_1 (t_q2, t_q2b)
    lassign [lf_q_xy  12 $row_ys $pre_set] xq12 yq12
    lassign [lf_qb_xy 12 $row_ys $pre_set] xqb12 yqb12
    dc_hv $xq12  $yq12  [expr {$xq12 + 3.20}] $t_q12_lo
    sky_wire metal4 0.40 [list [list [expr {$xq12 + 3.20}] $t_q12_lo] [list 292.00 $t_q12_lo]]
    sky_via_m3_m4 292.00 $t_q12_lo; sky_wire metal3 0.36 [list [list 292.00 $t_q12_lo] [list 292.00 $t_q2]]; sky_via_m3_m4 292.00 $t_q2

    dc_hv $xqb12 $yqb12 [expr {$xqb12 + 4.60}] $t_q12b_lo
    sky_wire metal4 0.40 [list [list [expr {$xqb12 + 4.60}] $t_q12b_lo] [list 294.00 $t_q12b_lo]]
    sky_via_m3_m4 294.00 $t_q12b_lo; sky_wire metal3 0.36 [list [list 294.00 $t_q12b_lo] [list 294.00 $t_q2b]]; sky_via_m3_m4 294.00 $t_q2b

    # Span the 6 M4 bus tracks across all 8 cpg_and3 decoders & highways (X=3..294)
    foreach trk [list $t_q0 $t_q0b $t_q1 $t_q1b $t_q2 $t_q2b] {
        sky_wire metal4 0.40 [list [list 3.00 $trk] [list 294.00 $trk]]
    }

    # Connect each xs$i (a at +0.25,4.10; b at +0.25,4.95; c at +13.05,4.95)
    for {set i 0} {$i < 8} {incr i} {
        set xi [expr {6.00 + $i * 35.00}]
        set tA [expr {($i & 4) ? $t_q2 : $t_q2b}]
        set tB [expr {($i & 2) ? $t_q1 : $t_q1b}]
        set tC [expr {($i & 1) ? $t_q0 : $t_q0b}]
        dc_hv [expr {$xi +  0.25}] [expr {$yDC + 4.10}] [expr {$xi - 1.20}] $tA
        dc_hv [expr {$xi +  0.25}] [expr {$yDC + 4.95}] [expr {$xi - 2.40}] $tB
        dc_hv [expr {$xi + 13.05}] [expr {$yDC + 4.95}] [expr {$xi + 13.05}] $tC
    }

    # =========================================================================
    # CHANNEL 2 [Y = 90+DY .. 113+DY] (10 M4 tracks: s0..s7 + gear_hi + gear_mode!)
    # =========================================================================
    set t_gm  [expr {109.60 + $DY}]
    set t_gh  [expr {111.20 + $DY}]

    # gear_hi: left pin -> t_gh -> xig.a(20.20, yCG+4.10 via col 17.00) & all 8 xe$i.gear_hi
    sky_wire metal4 0.40 [list [list 0.60 $t_gh] [list 306.00 $t_gh]]
    sky_via_m3_m4 2.50 $t_gh; sky_wire metal3 0.36 [list [list 2.50 $t_gh1] [list 2.50 $t_gh]]; sky_via_m3_m4 2.50 $t_gh1
    sky_wire metal4 0.40 [list [list 2.50 $t_gh1] [list 17.00 $t_gh1]]
    dc_hv 20.20 [expr {$yCG+4.10}] 17.00 $t_gh1

    # gear_mode: left pin -> t_gm -> all 8 xe$i.gear_mode
    sky_wire metal4 0.40 [list [list 0.60 $t_gm] [list 282.00 $t_gm]]

    # s0..s7: each xs$i.y -> track Y = 91+DY + i*2.00 -> xe$i.s_self & xe$opp.s_opp!
    for {set i 0} {$i < 8} {incr i} {
        set ts [expr {91.00 + $DY + $i * 2.00}]
        set x_src [expr {6.00 + $i * 35.00 + 25.90}]
        set x_csrc [expr {$x_src + 1.40}]
        set opp [expr {($i + 4) % 8}]
        set x_self [expr {8.00 + $i * 38.00 + 8.30}]
        set x_opp  [expr {8.00 + $opp * 38.00 + 0.25}]
        set x_cs   [expr {$x_self - 0.10}]
        set x_co   [expr {$x_opp - 1.00}]
        dc_hv $x_src [expr {$yDC+6.65}] $x_csrc $ts
        dc_hv $x_self [expr {$yEN+4.10}] $x_cs $ts
        dc_hv $x_opp  [expr {$yEN+4.95}] $x_co $ts
        set xlo [expr {min($x_csrc, min($x_cs, $x_co))}]
        set xhi [expr {max($x_csrc, max($x_cs, $x_co))}]
        sky_wire metal4 0.40 [list [list $xlo $ts] [list $xhi $ts]]
    }

    # Connect gear_hi & gear_mode to all 8 xe$i, and route en0..en7 up to top pins (Y=131+DY..143.6+DY)!
    for {set i 0} {$i < 8} {incr i} {
        set xi [expr {8.00 + $i * 38.00}]
        dc_hv [expr {$xi + 22.40}] [expr {$yEN+4.10}] [expr {$xi + 22.40}] $t_gh
        dc_hv [expr {$xi +  0.25}] [expr {$yEN+4.10}] [expr {$xi -  2.10}] $t_gm
        set ten [expr {131.00 + $DY + $i * 1.80}]
        dc_hv [expr {$xi + 35.30}] [expr {$yEN+6.65}] [expr {$xi + 36.20}] $ten
        sky_wire metal4 0.40 [list [list [expr {$xi + 36.20}] $ten] [list 315.40 $ten]]
        sky_label metal4 en$i 315.20 $ten [expr {6 + $i}]
    }

    # Input & Power Pin Labels
    sky_label metal4 ref       0.60 $t_ref  1
    sky_label metal4 rst_b     0.60 $t_rstb 2
    sky_label metal4 gear_hi   0.60 $t_gh   3
    sky_label metal4 gear_mode 0.60 $t_gm   4
    sky_label metal4 dem_en    0.60 $t_dem  5
    sky_label metal3 vdd     314.20 [expr {70.00 + $DY}] 14
    sky_label metal3 vss       1.50 [expr {70.00 + $DY}] 15

    save cp_dem_ctrl
    m2_check_drc cp_dem_ctrl
}

file mkdir layout/cp
cd layout/cp

build_m2_inv     cpg_inv     1.20 0.60 1 1
build_m2_nand2   cpg_nand2   1.20 1.00
build_m2_nor2    cpg_nor2    1.60 0.60
build_m2_tg      cpg_tg      1.80 1.00
build_m2_dff_clr cpg_dff_clr cpg_inv cpg_nand2 cpg_tg
build_cpg_dff_pre
build_cpg_xor2
build_cpg_and3
build_cpg_en_cell
build_cp_dem_ctrl

writeall force
gds write cp_dem_ctrl.gds

load cp_dem_ctrl
extract all
ext2spice lvs
ext2spice subcircuits top on
ext2spice -o cp_dem_ctrl_lvs.spice

quit -noprompt
