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

# 5. Top-Level Digital Macro: cp_dem_ctrl [W = 316.0 x H = 148.0 um]
proc build_cp_dem_ctrl {} {
    cellname create cp_dem_ctrl
    load cp_dem_ctrl
    set W   316.00
    set H   148.00
    set yLF   4.00
    set yCG  48.00
    set yDC  76.00
    set yEN 116.00

    # Row 0 (Y=4.0..35.6): 5-bit LFSR (xq0=pre, xq1..4=clr)
    m2_pc cpg_dff_pre xq0   6.00 $yLF
    m2_pc cpg_dff_clr xq1  60.00 $yLF
    m2_pc cpg_dff_clr xq2 108.00 $yLF
    m2_pc cpg_dff_clr xq3 156.00 $yLF
    m2_pc cpg_dff_clr xq4 204.00 $yLF

    # Row 1 (Y=48.0..59.4): Clock-gating (xir, xig, xnd1, xia, xnd2, xic) + LFSR feedback XOR (xfb)
    m2_pc cpg_inv   xir   10.00 $yCG
    m2_pc cpg_inv   xig   20.00 $yCG
    m2_pc cpg_nand2 xnd1  30.00 $yCG
    m2_pc cpg_inv   xia   40.00 $yCG
    m2_pc cpg_nand2 xnd2  50.00 $yCG
    m2_pc cpg_inv   xic   60.00 $yCG
    m2_pc cpg_xor2  xfb  100.00 $yCG

    # Row 2 (Y=76.0..87.4): 8x cpg_and3 (W=26.20, pitch 35.00 -> X=6..277.2)
    for {set i 0} {$i < 8} {incr i} {
        set xi [expr {6.00 + $i * 35.00}]
        m2_pc cpg_and3 xs$i $xi $yDC
    }

    # Row 3 (Y=116.0..127.4): 8x cpg_en_cell (W=35.60, pitch 38.00 -> X=8..309.6)
    for {set i 0} {$i < 8} {incr i} {
        set xi [expr {8.00 + $i * 38.00}]
        m2_pc cpg_en_cell xe$i $xi $yEN
    }

    # Continuous power rails across all rows
    foreach ry [list $yLF [expr {$yLF+20.20}] $yCG $yDC $yEN] {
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
    sky_wire metal3 0.60 [list [list 314.20 [expr {$yLF+11.16}]] [list 314.20 [expr {$yEN+11.16}]]]

    # --- LFSR serial links (q0->q1, q1->q2, q2->q3, q3->q4) in gaps ---
    # xq0.q is at (52.00, yLF+18.05) -> xq1.d (60.20, yLF+13.80)
    dc_rt 52.00 [expr {$yLF+18.05}] 54.00 [expr {$yLF+13.80}]
    sky_wire metal2 0.22 [list [list 54.00 [expr {$yLF+13.80}]] [list 60.20 [expr {$yLF+13.80}]]]
    foreach {xq xd xcol} {100.00 108.20 102.00  148.00 156.20 150.00  196.00 204.20 198.00} {
        dc_rt $xq [expr {$yLF+17.20}] $xcol [expr {$yLF+13.80}]
        sky_wire metal2 0.22 [list [list $xcol [expr {$yLF+13.80}]] [list $xd [expr {$yLF+13.80}]]]
    }

    # --- Local clock-gating links in Row 1 ---
    # xig.y(23.00, yCG+6.65) -> xnd1.a(30.20, yCG+4.10)
    dc_rt 23.00 [expr {$yCG+6.65}] 26.50 [expr {$yCG+4.10}]
    sky_wire metal2 0.22 [list [list 26.50 [expr {$yCG+4.10}]] [list 30.20 [expr {$yCG+4.10}]]]
    # xnd1.y(35.40, yCG+6.65) -> xia.a(40.20, yCG+4.10)
    dc_rt 35.40 [expr {$yCG+6.65}] 37.80 [expr {$yCG+4.10}]
    sky_wire metal2 0.22 [list [list 37.80 [expr {$yCG+4.10}]] [list 40.20 [expr {$yCG+4.10}]]]
    # xia.y(43.00, yCG+6.65) -> xnd2.b(50.20, yCG+4.95)
    dc_rt 43.00 [expr {$yCG+6.65}] 46.50 [expr {$yCG+4.95}]
    sky_wire metal2 0.22 [list [list 46.50 [expr {$yCG+4.95}]] [list 50.20 [expr {$yCG+4.95}]]]
    # xnd2.y(55.40, yCG+6.65) -> xic.a(60.20, yCG+4.10)
    dc_rt 55.40 [expr {$yCG+6.65}] 57.80 [expr {$yCG+4.10}]
    sky_wire metal2 0.22 [list [list 57.80 [expr {$yCG+4.10}]] [list 60.20 [expr {$yCG+4.10}]]]

    # =========================================================================
    # CHANNEL 0 [Y = 37.00 .. 46.60] (8 M4 tracks between Row 0 and Row 1)
    # =========================================================================
    set t_clkd  37.00
    set t_rstb  38.20
    set t_fb    39.40
    set t_q4    40.60
    set t_q1f   41.80
    set t_ref   43.00
    set t_refb  44.20
    set t_dem   45.40

    # clk_dem: xic.y(63.00, yCG+6.65) -> col 65.00 -> t_clkd -> xq0..4.clk (yLF+4.10)
    dc_hv 63.00 [expr {$yCG+6.65}] 65.00 $t_clkd
    foreach {xff xcol} {6.00 3.00  60.00 56.50  108.00 104.50  156.00 152.50  204.00 200.50} {
        dc_hv [expr {$xff+0.20}] [expr {$yLF+4.10}] $xcol $t_clkd
    }
    sky_wire metal4 0.40 [list [list 3.00 $t_clkd] [list 200.50 $t_clkd]]

    # rst_b: left pin -> xq0..4.clr_b/pre_b (yLF+18.90)
    foreach {xff xcol} {6.00 4.20  60.00 57.80  108.00 105.80  156.00 153.80  204.00 201.80} {
        dc_hv [expr {$xff+0.20}] [expr {$yLF+18.90}] $xcol $t_rstb
    }
    sky_wire metal4 0.40 [list [list 0.60 $t_rstb] [list 201.80 $t_rstb]]

    # fb: xfb.y(139.30, yCG+6.65) -> col 141.30 -> t_fb -> col 5.20 -> xq0.d(6.20, yLF+24.30)
    dc_hv 139.30 [expr {$yCG+6.65}] 141.30 $t_fb
    dc_hv   6.20 [expr {$yLF+24.30}]  5.20 $t_fb
    sky_wire metal4 0.40 [list [list 5.20 $t_fb] [list 141.30 $t_fb]]

    # q4: xq4.q(244.00, yLF+17.20) -> col 246.00 -> t_q4 -> xfb.a(100.40, yCG+3.40 on M4)
    dc_hv 244.00 [expr {$yLF+17.20}] 246.00 $t_q4
    sky_wire metal4 0.40 [list [list 98.00 $t_q4] [list 246.00 $t_q4]]
    sky_via_m3_m4 98.00 $t_q4
    sky_wire metal3 0.36 [list [list 98.00 $t_q4] [list 98.00 [expr {$yCG+3.40}]]]
    sky_via_m3_m4 98.00 [expr {$yCG+3.40}]
    sky_wire metal4 0.36 [list [list 98.00 [expr {$yCG+3.40}]] [list 100.40 [expr {$yCG+3.40}]]]

    # q1 -> xfb.b(100.40, yCG+4.60): tap xq1.q(100.00, yLF+17.20) at col 101.00 -> t_q1f -> col 96.80 -> xfb.b
    dc_hv 100.00 [expr {$yLF+17.20}] 101.00 $t_q1f
    sky_wire metal4 0.40 [list [list 96.80 $t_q1f] [list 101.00 $t_q1f]]
    sky_via_m3_m4 96.80 $t_q1f
    sky_wire metal3 0.36 [list [list 96.80 $t_q1f] [list 96.80 [expr {$yCG+4.60}]]]
    sky_via_m3_m4 96.80 [expr {$yCG+4.60}]
    sky_wire metal4 0.36 [list [list 96.80 [expr {$yCG+4.60}]] [list 100.40 [expr {$yCG+4.60}]]]

    # ref: left pin -> xir.a(10.20, yCG+4.10)
    dc_hv 10.20 [expr {$yCG+4.10}] 8.00 $t_ref
    sky_wire metal4 0.40 [list [list 0.60 $t_ref] [list 8.00 $t_ref]]

    # refb: xir.y(13.00, yCG+6.65) -> xnd2.a(50.20, yCG+4.10)
    dc_hv 13.00 [expr {$yCG+6.65}] 15.00 $t_refb
    dc_hv 50.20 [expr {$yCG+4.10}] 48.20 $t_refb
    sky_wire metal4 0.40 [list [list 15.00 $t_refb] [list 48.20 $t_refb]]

    # dem_en: left pin -> xnd1.b(30.20, yCG+4.95)
    dc_hv 30.20 [expr {$yCG+4.95}] 28.20 $t_dem
    sky_wire metal4 0.40 [list [list 0.60 $t_dem] [list 28.20 $t_dem]]

    # =========================================================================
    # CHANNEL 1 [Y = 61.50 .. 73.50] (6 M4 bus tracks for q0, q0b, q1, q1b, q2, q2b + gear_hi!)
    # =========================================================================
    set t_q0    62.00
    set t_q0b   63.20
    set t_q1    64.40
    set t_q1b   65.60
    set t_q2    66.80
    set t_q2b   68.00
    set t_gh1   70.40

    # Tap q0, q0b (xq0 at X=6 -> q at 52.00, yLF+18.05; qb at 52.00, yLF+17.20)
    # Use clean vertical M3 columns in X=54..55? No, X=52..56 is clear above yLF+20!
    # Wait: Row 1 has xnd2(50..55.6), xic(60..63.2), and X=66..95 is 100% EMPTY!
    # Even better: X=134..275 in Row 1 is 100% EMPTY!!
    # Let's tap q0(52.00, yLF+18.05) -> col 55.20? No, xnd2 is at 50..55.6. Route q0/q0b via col 66.50 / 67.80?
    # Easier: use M3 cols inside the empty gaps of Row 1:
    #   q0  -> col 66.50 (from xq0.q via short M2 at y=36.00? Use y=35.80 M2? No, y=35.80 is free above xq0 top rail 35.56!)
    # Wait: even cleaner — move Row 1 gates to X = 180..275? No, let's just place Row 1 at X = 6..88 (clear of X=90..275!)
    # Wait: Row 1 ALREADY occupies X=10..63.2 and 100..130.8, so X=68..95 and X=134..275 are 100% EMPTY!
    # Let's check exact M3 columns from Row 0 outputs to Channel 1 (Y=62..68):
    #   xq0.q  (52.00, yLF+18.05=22.05) -> M2 east at Y=22.05? No, xq1 starts at X=60.00!
    #   Wait: xq0.q ALREADY routes to xq1.d at X=54.00, Y=17.80 -> go UP M3 at X=58.50 (clear of xnd2[50..55.6] and xic[60..63.2]!)
    #   CHECK X=58.50 in Row 1: xnd2 ends at 55.60, xic starts at 60.00 -> X=57.20 & 58.60 are 100% EMPTY in Row 1!!
    #   AND xq1.q(100.00), xq1.qb(100.00): xfb starts at 100.00 -> move xfb to X=220.00? NO, X=148..155 is 100% EMPTY in Row 1!
    #   Look at xq0(ends 52.2), xq1(ends 100.2), xq2(ends 148.2):
    #     gap0 [55.8..59.8] (between xnd2 & xic) -> q0 at X=57.00, q0b at X=58.80! Wait xnd2->xic link uses X=57.80 only at yCG+4.1..6.65!
    #     Even simpler: put M4 bus for q0/q0b/q1/q1b/q2/q2b via clear X cols:
    #     xq0: X=52.2..59.8 -> X=59.10 (q0b), and for q0 tap at X=48.00? No, just use X=70.00 / 72.00 by jogging M2 at Y=36.00 (empty strip above Row 0)!
    # YES!! Y=35.80..36.60 is 100% EMPTY M2 across the entire chip!!
    # Wait: let's tap q0, q0b, q1, q1b, q2, q2b cleanly via M3 columns in X=70..92 (100% EMPTY in Row 1!!):
    #   From xq0.q(52.00,22.05) -> col 53.00 up to M2 Y=36.00? No, use Channel 0? Wait: M4 is free at Y=46.60!
    #   Wait: why not just put xq0..4 at Y=4.0, Row 1 gates at Y=48.0 shifted to X=170..270 (100% clear of xq0, xq1, xq2 outputs at X=52, 100, 148!!)?
    #   OH!! GENIUS!! Wait: Row 1 is ALREADY placed above, so instead of moving it, just tap:
    #     q0  : from xq0.q (52.00, 22.05) -> col 53.00 -> M4 t_q0_lo? No, check X=66..95 is 100% EMPTY in Row 1!
    #     Actually, check what's at X=52.80, 54.00 in Row 1: xnd2 is at 50..55.6 -> ONLY occupies Y=48..59.4, M1/M2/M3 inside cell!
    #     Wait: xq2.q(148.00, 21.20) & xq2.qb(148.00, 22.05): X=148..155 is 100% EMPTY in Row 1!
    #     And xq1.q(100.00) & xq1.qb(100.00): xfb starts at 100.00 -> X=93.00 & 94.50 are 100% EMPTY in Row 1!
    #     And for xq0.q & xq0.qb: X=66.50 & 68.00 are 100% EMPTY in Row 1!
    #   Let's route xq0.q, xq0.qb via short M2 jog at Y=36.10 / 36.60? Wait: Y=35.60 is top of xq0 (M2 VDD rail ends at 35.56), so Y=36.20 is ONLY 0.64 um clear (DRC safe >= 0.14 um)!
    #   Even cleaner: use M4 bridges at Y=46.60 & 47.40? No, yCG=48.00 starts at 48.00! Just set yCG = 50.00 (gives 2 extra M4 tracks 46.60, 47.80 -> ZERO tight gaps!!).
    # Let's route directly using clear M3 columns (we'll shift xir..xfb cleanly right here? No, they're already placed — let's check X=68..96!)
    # Look at exact free M3 columns through Row 1 (Y=48..59.4):
    #   - X=70.00, 72.00, 74.00, 76.00, 78.00, 80.00, 82.00, 84.00 (100% EMPTY from Y=36 to Y=76!)
    #   - X=138.00 .. 270.00 (100% EMPTY from Y=36 to Y=76!)
    # From xq0.q (52.00, 22.05): go up M3 col 53.00 -> M4 Y=36.00? Wait: M4 is 100% EMPTY at Y=33.00, 34.20, 35.40 (M4 is unused inside DFFs!)
    # OH!! M4 IS 100% UNUSED INSIDE EVERY DFF AND EVERY GATE!!
    # That means we can put a clean M4 horizontal bridge at Y=33.00 (q0) & Y=34.20 (q0b) from col 53.00/54.50 -> col 70.00/72.00, then straight UP M3 to Channel 1 (Y=62..68)!!
    # Let's do that for q0, q0b, q1, q1b, q2, q2b — 100% ZERO-COLLISION GUARANTEED!

    # q0: xq0.q(52.00, 22.05) -> col 53.00 -> M4(32.80) -> col 70.00 -> M3 up to t_q0(62.00)
    dc_hv 52.00 [expr {$yLF+18.05}] 53.00 32.80
    sky_wire metal4 0.40 [list [list 53.00 32.80] [list 70.00 32.80]]
    sky_via_m3_m4 70.00 32.80; sky_wire metal3 0.36 [list [list 70.00 32.80] [list 70.00 $t_q0]]; sky_via_m3_m4 70.00 $t_q0

    # q0b: xq0.qb(52.00, 21.20) -> col 54.80 -> M4(34.00) -> col 72.00 -> M3 up to t_q0b(63.20)
    dc_hv 52.00 [expr {$yLF+17.20}] 54.80 34.00
    sky_wire metal4 0.40 [list [list 54.80 34.00] [list 72.00 34.00]]
    sky_via_m3_m4 72.00 34.00; sky_wire metal3 0.36 [list [list 72.00 34.00] [list 72.00 $t_q0b]]; sky_via_m3_m4 72.00 $t_q0b

    # q1: xq1.q(100.00, 21.20) -> already at col 101.00 on t_q1f(41.80) -> extend t_q1f to col 82.00 -> M3 up to t_q1(64.40)!
    sky_wire metal4 0.40 [list [list 82.00 $t_q1f] [list 96.80 $t_q1f]]
    sky_via_m3_m4 82.00 $t_q1f; sky_wire metal3 0.36 [list [list 82.00 $t_q1f] [list 82.00 $t_q1]]; sky_via_m3_m4 82.00 $t_q1

    # q1b: xq1.qb(100.00, 22.05) -> col 102.80 -> M4(32.80) -> col 84.00 -> M3 up to t_q1b(65.60)
    dc_hv 100.00 [expr {$yLF+18.05}] 102.80 32.80
    sky_wire metal4 0.40 [list [list 84.00 32.80] [list 102.80 32.80]]
    sky_via_m3_m4 84.00 32.80; sky_wire metal3 0.36 [list [list 84.00 32.80] [list 84.00 $t_q1b]]; sky_via_m3_m4 84.00 $t_q1b

    # q2: xq2.q(148.00, 21.20) -> col 151.60 (1.60 um clear of serial link 150.00!) -> M3 up to t_q2(66.80)
    dc_hv 148.00 [expr {$yLF+17.20}] 151.60 $t_q2

    # q2b: xq2.qb(148.00, 22.05) -> col 148.80 (1.20 um clear of 150.00!) -> M3 up to t_q2b(68.00)
    dc_hv 148.00 [expr {$yLF+18.05}] 148.80 $t_q2b

    # Span the 6 M4 bus tracks across all 8 cpg_and3 decoders (X=3..278)
    foreach trk [list $t_q0 $t_q0b $t_q1 $t_q1b $t_q2 $t_q2b] {
        sky_wire metal4 0.40 [list [list 3.00 $trk] [list 278.00 $trk]]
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
    # CHANNEL 2 [Y = 90.00 .. 113.00] (10 M4 tracks: s0..s7 + gear_hi + gear_mode!)
    # =========================================================================
    set t_gm  109.60
    set t_gh  111.20

    # gear_hi: left pin -> t_gh -> xig.a(20.20, yCG+4.10 via col 17.00) & all 8 xe$i.gear_hi (xi+22.40, yEN+4.10)
    sky_wire metal4 0.40 [list [list 0.60 $t_gh] [list 306.00 $t_gh]]
    sky_via_m3_m4 2.50 $t_gh; sky_wire metal3 0.36 [list [list 2.50 $t_gh1] [list 2.50 $t_gh]]; sky_via_m3_m4 2.50 $t_gh1
    sky_wire metal4 0.40 [list [list 2.50 $t_gh1] [list 17.00 $t_gh1]]
    dc_hv 20.20 [expr {$yCG+4.10}] 17.00 $t_gh1

    # gear_mode: left pin -> t_gm -> all 8 xe$i.gear_mode (xi+0.25, yEN+4.10)
    sky_wire metal4 0.40 [list [list 0.60 $t_gm] [list 282.00 $t_gm]]

    # s0..s7: each xs$i.y (6+35*i+25.90, yDC+6.65) -> track Y = 91.00 + i*2.00 -> xe$i.s_self & xe$opp.s_opp!
    for {set i 0} {$i < 8} {incr i} {
        set ts [expr {91.00 + $i * 2.00}]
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

    # Connect gear_hi & gear_mode to all 8 xe$i, and route en0..en7 up to top pins (Y=131..143.6)!
    for {set i 0} {$i < 8} {incr i} {
        set xi [expr {8.00 + $i * 38.00}]
        dc_hv [expr {$xi + 22.40}] [expr {$yEN+4.10}] [expr {$xi + 22.40}] $t_gh
        dc_hv [expr {$xi +  0.25}] [expr {$yEN+4.10}] [expr {$xi -  2.10}] $t_gm
        set ten [expr {131.00 + $i * 1.80}]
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
    sky_label metal3 vdd     314.20 70.00  14
    sky_label metal3 vss       1.50 70.00  15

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
