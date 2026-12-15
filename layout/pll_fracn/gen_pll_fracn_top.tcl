# ============================================================================
# Top-Level Mixed-Signal Magic Layout Generator (Rev-3):
# SkyWater SKY130 400 MHz Idle-Branch-Recycling LFSR-DEM Fractional-N DS-PLL
# Top Cell: pll_fracn_top (726 x 674 um = 0.4893 mm^2)
# ============================================================================
# Floorplan & Isolation Architecture:
#   1. Analog Quiet Domain (Bottom-Left, AVDD/AVSS):
#        Xcp_arr  : cp_dem_array   @ ( 22.0,  12.0) [ 21.2..266.8,  11.2..130.8]
#        Xvco     : vco_diff4      @ ( 22.0, 152.0) [ 21.2..127.4, 151.2..209.0]
#        Xlpf     : lpf_gear_3rd   @ (280.0,  12.0) [279.0..399.2,  11.0..155.0]
#      Surrounded on Top (Y=216.5) and Right (X=405.5) by continuous AVDD N-Tap Guard Moat.
#   2. Digital Switching Domain (L-Shaped Deep N-Well Pocket, DVDD/DVSS):
#        Xcp_ctrl : cp_dem_ctrl    @ ( 24.0, 236.0) [ 23.2..340.8, 235.2..384.8]
#        Xpfd     : pfd_tristate   @ ( 24.0, 404.0) [ 23.2..128.2, 403.2..462.4]
#        Xld      : lock_det_vco   @ (148.0, 404.0) [147.2..340.8, 403.2..554.8]
#        Xdsm     : dsm_mash111_8b @ (424.0,  22.0) [423.2..711.8,  21.2..484.9]
#        Xmmd     : mmd_8to31      @ (424.0, 496.0) [423.2..624.8, 495.2..654.9]
#      Enclosed in Deep N-Well (dnwell + 2.2um nwell ring tied to DVDD) with 8.9um gap to Analog Moat.
# ============================================================================

source layout/lib/sky130_layout_lib.tcl

proc sky_via_m4_m5 {cx cy} {
    sky_rect metal4 [expr {$cx - 0.95}] [expr {$cy - 0.95}] [expr {$cx + 0.95}] [expr {$cy + 0.95}]
    sky_rect via4   [expr {$cx - 0.62}] [expr {$cy - 0.62}] [expr {$cx + 0.62}] [expr {$cy + 0.62}]
    sky_rect metal5 [expr {$cx - 0.95}] [expr {$cy - 0.95}] [expr {$cx + 0.95}] [expr {$cy + 0.95}]
}

proc up_m2_m3 {x y} { sky_via_m2_m3 $x $y }
proc up_m2_m4 {x y} { sky_via_m2_m3 $x $y; sky_via_m3_m4 $x $y }
proc up_m3_m4 {x y} { sky_via_m3_m4 $x $y }
proc up_m3_m5 {x y} { sky_via_m3_m4 $x $y; sky_via_m4_m5 $x $y }
proc up_m2_m5 {x y} { sky_via_m2_m3 $x $y; sky_via_m3_m4 $x $y; sky_via_m4_m5 $x $y }

proc tap_m4_m3 {x1 y1 x2 y2} {
    if {abs($x2 - $x1) > 0.01} {
        sky_wire metal4 0.45 [list [list $x1 $y1] [list $x2 $y1]]
    }
    sky_via_m3_m4 $x2 $y1
    if {abs($y2 - $y1) > 0.01} {
        set w3 [expr {abs($y2 - $y1) < 1.15 ? 0.56 : 0.40}]
        sky_wire metal3 $w3 [list [list $x2 $y1] [list $x2 $y2]]
        sky_via_m3_m4 $x2 $y2
    }
}

proc build_pll_fracn_top {} {
    cellname create pll_fracn_top
    load pll_fracn_top

    proc pc {cname inst x y} {
        sky_box $x $y $x $y
        getcell $cname child 0 0
        identify $inst
    }

    # =========================================================================
    # 1. PLACE ALL 8 VERIFIED SUB-MACRO BLOCKS
    # =========================================================================
    # Analog Quiet Domain (AVDD / AVSS)
    pc cp_dem_array   xcp_arr   22.0  12.0
    pc vco_diff4      xvco      22.0 152.0
    pc lpf_gear_3rd   xlpf     280.0  12.0

    # Digital Switching Domain (DVDD / DVSS inside L-Shaped Deep N-Well)
    pc cp_dem_ctrl    xcp_ctrl  24.0 236.0
    pc pfd_tristate   xpfd      24.0 404.0
    pc lock_det_vco   xld      148.0 404.0
    pc dsm_mash111_8b xdsm     424.0  22.0
    pc mmd_8to31      xmmd     424.0 496.0

    # =========================================================================
    # 2. TRIPLE-WELL (DEEP N-WELL) ISOLATION + ANALOG GUARD MOAT
    # =========================================================================
    # L-Shaped DNW enclosing all 5 digital macros:
    #   Wing 1 (Top):          [ 17.0 .. 717.0, 227.0 .. 661.0 ]
    #   Wing 2 (Bottom-Right): [416.0 .. 717.0,  14.0 .. 661.0 ]
    sky_rect dnwell  17.00 227.00 717.00 661.00
    sky_rect dnwell 416.00  14.00 717.00 661.00

    # Continuous 2.20 um nwell perimeter ring straddling DNW edge +/-1.10 um
    sky_rect nwell  15.90 225.90 417.10 228.10 ;# Bottom of top-left wing
    sky_rect nwell 414.90  12.90 417.10 228.10 ;# Left of bottom-right wing
    sky_rect nwell  15.90 225.90  18.10 662.10 ;# Left edge
    sky_rect nwell 414.90  12.90 718.10  15.10 ;# Bottom of bottom-right wing
    sky_rect nwell  15.90 659.90 718.10 662.10 ;# Top edge
    sky_rect nwell 715.90  12.90 718.10 662.10 ;# Right edge

    # Tie DNW perimeter nwell ring to DVDD along bottom-right edge (X=550..570, Y=13.5..14.5)
    sky_draw_tap ntap 550.00 13.50 570.00 14.50
    sky_via_m1_m2 560.00 14.00
    sky_via_m2_m3 560.00 14.00
    sky_wire metal3 0.60 [list [list 560.00 14.00] [list 560.00 17.50]]
    up_m3_m5 560.00 17.50

    # Continuous Analog N-Well Guard Moat (AVDD-tied ntap) along Top & Right of Analog Domain
    # Gap to DNW outer nwell: Y=225.9 - 217.0 = 8.90 um; X=414.9 - 406.0 = 8.90 um!
    sky_draw_tap ntap  20.00 216.00 406.00 217.00
    sky_draw_tap ntap 405.00  10.00 406.00 217.00
    sky_rect metal2    20.00 216.25 405.75 216.75
    sky_rect metal2   405.25  10.00 405.75 216.75
    foreach xv {24.0 100.0 200.0 300.0 403.0} { sky_via_m1_m2 $xv 216.50 }
    foreach yv {15.0 70.0 140.0 210.0}        { sky_via_m1_m2 405.50 $yv }
    sky_wire metal2 0.60 [list [list 2.00 216.50] [list 20.20 216.50]]
    up_m2_m5 2.00 216.50

    # =========================================================================
    # 3. SIGNAL ROUTING (STRICT HV: M3-Vertical / M4-Horizontal, ZERO CROSSINGS)
    # =========================================================================

    # --- 3a) PFD -> Xld & Xcp_arr: up, dn ---
    # up: Xpfd.up(125.85, 454.90) [M2] -> col 131.0 -> UP to Xld.up(148.60, 531.50) & DOWN to Y=394.0 -> col 14.0 -> Xcp_arr.up(22.60, 73.00)
    sky_wire metal2 0.28 [list [list 125.80 454.90] [list 131.00 454.90]]
    up_m2_m3 131.00 454.90
    sky_wire metal3 0.40 [list [list 131.00 394.00] [list 131.00 531.50]]
    sky_via_m3_m4 131.00 531.50; sky_wire metal4 0.45 [list [list 131.00 531.50] [list 148.60 531.50]]
    sky_via_m3_m4 131.00 394.00; sky_wire metal4 0.45 [list [list  14.00 394.00] [list 131.00 394.00]]
    sky_via_m3_m4  14.00 394.00; sky_wire metal3 0.40 [list [list  14.00  73.00] [list  14.00 394.00]]
    sky_via_m3_m4  14.00  73.00; sky_wire metal4 0.45 [list [list  14.00  73.00] [list  22.60  73.00]]

    # dn: Xpfd.dn(125.85, 419.90) [M2] -> col 132.4 -> UP to Xld.dn(148.60, 532.65) & DOWN to Y=395.5 -> col 15.2 -> Xcp_arr.dn(22.60, 74.20)
    sky_wire metal2 0.28 [list [list 125.80 419.90] [list 132.40 419.90]]
    up_m2_m3 132.40 419.90
    sky_wire metal3 0.40 [list [list 132.40 395.50] [list 132.40 532.65]]
    sky_via_m3_m4 132.40 532.65; sky_wire metal4 0.45 [list [list 132.40 532.65] [list 148.60 532.65]]
    sky_via_m3_m4 132.40 395.50; sky_wire metal4 0.45 [list [list  15.20 395.50] [list 132.40 395.50]]
    sky_via_m3_m4  15.20 395.50; sky_wire metal3 0.40 [list [list  15.20  74.20] [list  15.20 395.50]]
    sky_via_m3_m4  15.20  74.20; sky_wire metal4 0.45 [list [list  15.20  74.20] [list  22.60  74.20]]

    # --- 3b) Xcp_ctrl -> Xcp_arr: 8 quiet slice enable lines en0..en7 ---
    # Xcp_ctrl right (339.20, 367.0+i*1.8) -> east cols 345.0+i*1.2 -> Y=160.0+i*1.2 ->
    #   mid-analog cols 132.0+i*1.2 -> Y=133.0+i*1.2 (between Xcp_arr & Xvco!) ->
    #   west cols 4.2+i*1.2 -> Xcp_arr left pins (22.60, 78.2..81.8 & 124.2..127.8)!
    for {set i 0} {$i < 8} {incr i} {
        set ysrc  [expr {367.00 + $i * 1.80}]
        set xce   [expr {345.00 + $i * 1.20}]
        set ymid1 [expr {160.00 + $i * 1.20}]
        set xcm   [expr {132.00 + $i * 1.20}]
        set ymid2 [expr {133.00 + $i * 1.20}]
        set xcw   [expr {  4.20 + $i * 1.20}]
        set ydst  [expr {$i < 4 ? (78.20 + $i * 1.20) : (124.20 + ($i - 4) * 1.20)}]

        tap_m4_m3 339.20 $ysrc $xce $ymid1
        sky_wire metal4 0.45 [list [list $xcm $ymid1] [list $xce $ymid1]]
        sky_via_m3_m4 $xcm $ymid1
        sky_wire metal3 0.40 [list [list $xcm $ymid2] [list $xcm $ymid1]]
        sky_via_m3_m4 $xcm $ymid2
        sky_wire metal4 0.45 [list [list $xcw $ymid2] [list $xcm $ymid2]]
        sky_via_m3_m4 $xcw $ymid2
        sky_wire metal3 0.40 [list [list $xcw $ydst] [list $xcw $ymid2]]
        sky_via_m3_m4 $xcw $ydst
        sky_wire metal4 0.45 [list [list $xcw $ydst] [list 22.60 $ydst]]
    }

    # --- 3c) Lock Detector -> Xcp_ctrl, Xlpf & Top Pin: gear_hi, gear_hib, locked ---
    # gear_hi: Xld(339.20, 538.40) -> col 356.0 ->
    #   Branch 1 (Xcp_ctrl): Y=397.0 west to col 17.6 -> down to (24.60, 347.20)
    #   Branch 2 (Xlpf): down col 356.0 to Y=200.0 -> east to col 402.0 -> down to Y=8.50 -> Xlpf(323.0, 21.0)
    tap_m4_m3 339.20 538.40 356.00 200.00
    sky_via_m3_m4 356.00 397.00
    sky_wire metal4 0.45 [list [list 17.60 397.00] [list 356.00 397.00]]
    sky_via_m3_m4  17.60 397.00
    sky_wire metal3 0.40 [list [list 17.60 347.20] [list 17.60 397.00]]
    sky_via_m3_m4  17.60 347.20
    sky_wire metal4 0.45 [list [list 17.60 347.20] [list 24.60 347.20]]

    sky_wire metal4 0.45 [list [list 356.00 200.00] [list 402.00 200.00]]
    sky_via_m3_m4 402.00 200.00
    sky_wire metal3 0.40 [list [list 402.00 8.50] [list 402.00 200.00]]
    sky_via_m3_m4 402.00 8.50
    sky_wire metal4 0.45 [list [list 326.00 8.50] [list 402.00 8.50]]
    sky_wire metal4 0.45 [list [list 326.00 8.50] [list 326.00 21.00]]
    up_m2_m4 326.00 21.00
    sky_wire metal2 0.30 [list [list 323.00 21.00] [list 326.00 21.00]]

    # gear_hib: Xld(339.20, 551.20) -> col 357.6 -> Y=201.5 -> col 403.4 -> Y=7.10 -> Xlpf(323.0, 27.0)
    tap_m4_m3 339.20 551.20 357.60 201.50
    sky_wire metal4 0.45 [list [list 357.60 201.50] [list 403.40 201.50]]
    sky_via_m3_m4 403.40 201.50
    sky_wire metal3 0.40 [list [list 403.40 7.10] [list 403.40 201.50]]
    sky_via_m3_m4 403.40 7.10
    sky_wire metal4 0.45 [list [list 319.50 7.10] [list 403.40 7.10]]
    sky_wire metal4 0.45 [list [list 319.50 7.10] [list 319.50 27.00]]
    up_m2_m4 319.50 27.00
    sky_wire metal2 0.30 [list [list 319.50 27.00] [list 323.00 27.00]]

    # locked: Xld(339.20, 537.25) -> col 362.0 -> top pin (362.00, 670.00)
    tap_m4_m3 339.20 537.25 362.00 670.00

    # --- 3d) Analog Star Nodes: vcp, vctrl, clk_out, and VCO Quadrature Pads ---
    # vcp: Xcp_arr.vctrl(265.40, 45.05) [M2] -> col 271.5 -> M3 down to 40.0 -> M4 east to Xlpf.vcp(281.50, 40.00) [M3]
    sky_wire metal2 0.34 [list [list 265.40 45.05] [list 271.50 45.05]]
    up_m2_m3 271.50 45.05
    sky_wire metal3 0.45 [list [list 271.50 40.00] [list 271.50 45.05]]
    sky_via_m3_m4 271.50 40.00
    sky_wire metal4 0.50 [list [list 271.50 40.00] [list 281.50 40.00]]
    up_m3_m4 281.50 40.00

    # vctrl: Xlpf.vctrl_vco(281.50, 32.50) [M4] -> col 273.5 -> M3 UP to Y=146.50 -> M4 west to pin (1.0, 146.5) & col 16.4 -> Xvco.vctrl(23.60, 181.95) [M3]
    tap_m4_m3 281.50 32.50 273.50 146.50
    sky_wire metal4 0.55 [list [list 1.00 146.50] [list 273.50 146.50]]
    sky_via_m3_m4  16.40 146.50
    sky_wire metal3 0.45 [list [list 16.40 146.50] [list 16.40 181.95]]
    sky_via_m3_m4  16.40 181.95
    sky_wire metal4 0.55 [list [list 16.40 181.95] [list 23.60 181.95]]
    up_m3_m4 23.60 181.95

    # clk_out (400 MHz!): Xvco.clk_out(125.45, 170.11) [M2] -> col 129.0 -> M4 170.11 east to col 360.0 ->
    #   UP to Y=670.0 (top pin!) + branch at Y=560.0:
    #     West to col 137.2 -> down to Xld.clk_vco(148.60, 529.20)
    #     East to col 418.0 -> UP to Xmmd.clk_in(425.00, 622.10)
    sky_wire metal2 0.34 [list [list 125.40 170.11] [list 129.00 170.11]]
    up_m2_m4 129.00 170.11
    sky_wire metal4 0.50 [list [list 129.00 170.11] [list 360.00 170.11]]
    sky_via_m3_m4 360.00 170.11
    sky_wire metal3 0.45 [list [list 360.00 170.11] [list 360.00 670.00]]
    sky_via_m3_m4 360.00 670.00
    sky_via_m3_m4 360.00 560.00
    sky_wire metal4 0.50 [list [list 137.20 560.00] [list 418.00 560.00]]
    # Xld.clk_vco branch
    sky_via_m3_m4 137.20 560.00
    sky_wire metal3 0.45 [list [list 137.20 529.20] [list 137.20 560.00]]
    sky_via_m3_m4 137.20 529.20
    sky_wire metal4 0.50 [list [list 137.20 529.20] [list 148.60 529.20]]
    # Xmmd.clk_in branch
    sky_via_m3_m4 418.00 560.00
    sky_wire metal3 0.45 [list [list 418.00 560.00] [list 418.00 622.10]]
    sky_via_m3_m4 418.00 622.10
    sky_wire metal4 0.50 [list [list 418.00 622.10] [list 425.00 622.10]]

    # Quadrature VCO Output Pads directly on Xvco
    foreach {xp yp} {106.10 180.00  107.20 180.00  60.05 180.00  61.05 180.00} {
        up_m3_m4 $xp $yp
    }

    # --- 3e) Feedback Clock fb (25 MHz): Xmmd.fb -> Xdsm.clk & Xpfd.fb & Left Pin ---
    # Xmmd.fb(623.00, 624.65) -> col 626.6 -> Y=661.2 -> west to col 364.0 -> down to Y=328.10 (Xdsm.clk)
    #   & tap at Y=392.0 west to left pin (1.0, 392.0) & col 21.2 -> UP to Xpfd.fb(25.15, 418.20) [M2]
    tap_m4_m3 623.00 624.65 626.60 661.20
    sky_wire metal4 0.45 [list [list 364.00 661.20] [list 626.60 661.20]]
    sky_via_m3_m4 364.00 661.20
    sky_wire metal3 0.40 [list [list 364.00 328.10] [list 364.00 661.20]]
    sky_via_m3_m4 364.00 328.10
    sky_wire metal4 0.45 [list [list 364.00 328.10] [list 424.60 328.10]]
    sky_via_m3_m4 364.00 392.00
    sky_wire metal4 0.45 [list [list 1.00 392.00] [list 364.00 392.00]]
    sky_via_m3_m4  21.20 392.00
    sky_wire metal3 0.40 [list [list 21.20 392.00] [list 21.20 418.20]]
    up_m2_m3 21.20 418.20
    sky_wire metal2 0.30 [list [list 21.20 418.20] [list 25.20 418.20]]

    # --- 3f) DSM -> MMD 5-bit Dynamic Modulus p0..p4 ---
    # Xdsm.no0..4 (M4): X = [455.8, 505.8, 555.8, 605.8, 655.8], Y = 482.20
    # p0 -> Y=487.0 -> col 419.4 -> Xmmd.p0(424.40, 534.05)
    tap_m4_m3 455.80 482.20 455.80 487.00
    sky_wire metal4 0.45 [list [list 419.40 487.00] [list 455.80 487.00]]
    sky_via_m3_m4 419.40 487.00
    sky_wire metal3 0.40 [list [list 419.40 487.00] [list 419.40 534.05]]
    sky_via_m3_m4 419.40 534.05
    sky_wire metal4 0.45 [list [list 419.40 534.05] [list 424.40 534.05]]

    # p2 -> Y=489.8 -> col 420.8 -> Xmmd.p2(424.40, 592.05)
    tap_m4_m3 555.80 482.20 555.80 489.80
    sky_wire metal4 0.45 [list [list 420.80 489.80] [list 555.80 489.80]]
    sky_via_m3_m4 420.80 489.80
    sky_wire metal3 0.40 [list [list 420.80 489.80] [list 420.80 592.05]]
    sky_via_m3_m4 420.80 592.05
    sky_wire metal4 0.45 [list [list 420.80 592.05] [list 424.40 592.05]]

    # p1 (505.8 -> Y=488.4 -> col 628.0 -> Y=657.0 -> 524.8, 652.2)
    # p3 (605.8 -> Y=491.2 -> col 629.4 -> Y=658.4 -> 526.0, 652.2)
    # p4 (655.8 -> Y=492.6 -> col 630.8 -> Y=659.8 -> 527.1, 652.2)
    foreach {xsrc ylo xcol yhi xdst} {
        505.80 488.40 628.00 657.00 524.80
        605.80 491.20 629.40 658.40 526.00
        655.80 492.60 630.80 659.80 527.10
    } {
        tap_m4_m3 $xsrc 482.20 $xsrc $ylo
        sky_wire metal4 0.45 [list [list [expr {min($xsrc,$xcol)}] $ylo] [list [expr {max($xsrc,$xcol)}] $ylo]]
        sky_via_m3_m4 $xcol $ylo
        sky_wire metal3 0.40 [list [list $xcol $ylo] [list $xcol $yhi]]
        sky_via_m3_m4 $xcol $yhi
        sky_wire metal4 0.45 [list [list $xdst $yhi] [list $xcol $yhi]]
        sky_via_m3_m4 $xdst $yhi
        sky_wire metal3 0.40 [list [list $xdst 652.20] [list $xdst $yhi]]
        sky_via_m3_m4 $xdst 652.20
    }

    # --- 3g) External Control & Programming Inputs ---
    # ref: Left pin (1.0, 453.20) -> col 18.80:
    #   East to Xpfd.ref(25.15, 453.20) [M2]
    #   Down to Xcp_ctrl.ref(24.60, 279.00) [M4]
    #   Tap at Y=398.5 east to col 134.0 -> UP to Xld.ref(148.60, 441.00) [M4]
    sky_wire metal4 0.45 [list [list 1.00 453.20] [list 18.80 453.20]]
    up_m2_m4 18.80 453.20
    sky_wire metal2 0.30 [list [list 18.80 453.20] [list 25.20 453.20]]
    sky_wire metal3 0.40 [list [list 18.80 279.00] [list 18.80 453.20]]
    sky_via_m3_m4 18.80 279.00; sky_wire metal4 0.45 [list [list 18.80 279.00] [list 24.60 279.00]]
    sky_via_m3_m4 18.80 398.50; sky_wire metal4 0.45 [list [list 18.80 398.50] [list 134.00 398.50]]
    sky_via_m3_m4 134.00 398.50; sky_wire metal3 0.40 [list [list 134.00 398.50] [list 134.00 441.00]]
    sky_via_m3_m4 134.00 441.00; sky_wire metal4 0.45 [list [list 134.00 441.00] [list 148.60 441.00]]

    # rst_b: Left pin (1.0, 400.00) -> Y=400.00 bus:
    #   col 20.0 down to Xcp_ctrl.rst_b(24.60, 274.20)
    #   col 135.6 UP to Xld.rst_b(148.60, 533.80)
    #   col 366.0 down to Xdsm.rst_b(424.60, 314.35)
    sky_wire metal4 0.45 [list [list 1.00 400.00] [list 366.00 400.00]]
    sky_via_m3_m4  20.00 400.00; sky_wire metal3 0.40 [list [list  20.00 274.20] [list  20.00 400.00]]
    sky_via_m3_m4  20.00 274.20; sky_wire metal4 0.45 [list [list  20.00 274.20] [list  24.60 274.20]]
    sky_via_m3_m4 135.60 400.00; sky_wire metal3 0.40 [list [list 135.60 400.00] [list 135.60 533.80]]
    sky_via_m3_m4 135.60 533.80; sky_wire metal4 0.45 [list [list 135.60 533.80] [list 148.60 533.80]]
    sky_via_m3_m4 366.00 400.00; sky_wire metal3 0.40 [list [list 366.00 314.35] [list 366.00 400.00]]
    sky_via_m3_m4 366.00 314.35; sky_wire metal4 0.45 [list [list 366.00 314.35] [list 424.60 314.35]]

    # gear_auto: Left pin (1.0, 536.10) -> M4 straight east to Xld.gear_auto(148.60, 536.10) (above Xpfd top 462.4!)
    sky_wire metal4 0.45 [list [list 1.00 536.10] [list 148.60 536.10]]

    # gear_mode: Left pin (1.0, 345.60) -> M4 straight east to Xcp_ctrl.gear_mode(24.60, 345.60)
    sky_wire metal4 0.45 [list [list 1.00 345.60] [list 24.60 345.60]]

    # dem_en: Left pin (1.0, 281.40) -> M4 straight east to Xcp_ctrl.dem_en(24.60, 281.40)
    sky_wire metal4 0.45 [list [list 1.00 281.40] [list 24.60 281.40]]

    # dsm_en: Xdsm.dsm_en(424.60, 466.50) -> col 368.0 -> UP to Top pin (368.00, 670.00)
    tap_m4_m3 424.60 466.50 368.00 670.00

    # k0..k7: Xdsm left pins (424.60, 30.10..279.30) -> cols 408.0..417.8 -> bottom edge Y=3.00!
    set k_ys {30.10 65.70 101.30 136.90 172.50 208.10 243.70 279.30}
    for {set i 0} {$i < 8} {incr i} {
        set yk [lindex $k_ys $i]
        set xk [expr {408.00 + $i * 1.40}]
        tap_m4_m3 424.60 $yk $xk 3.00
    }

    # ni0..ni4: Xdsm right pins (711.20, 460.75..465.35) -> right edge X=724.00
    set ni_ys {460.75 461.90 463.05 464.20 465.35}
    for {set i 0} {$i < 5} {incr i} {
        set yn [lindex $ni_ys $i]
        sky_wire metal4 0.45 [list [list 711.20 $yn] [list 724.00 $yn]]
    }

    # =========================================================================
    # 4. ISOLATED POWER DISTRIBUTION ON WIDE METAL5 (2.00 um, 0 CROSSINGS!)
    # =========================================================================

    # 4a) AVDD (Analog Supply, M5):
    #     Left trunk X=2.0 (Y=3.0..216.5) + bottom arm Y=3.0 to Xcp_arr.vdd(264.4,32.36) & Xlpf.vdd(325.0,34.24)
    #     + top arm Y=211.0 to Xvco.vdd(57.2, 206.96)
    up_m3_m5 264.40 32.36
    up_m2_m5 325.00 34.24
    sky_wire metal3 0.60 [list [list 57.20 206.90] [list 57.20 211.00]]
    up_m3_m5 57.20 211.00
    sky_wire metal5 2.00 [list [list 325.00 34.24] [list 325.00 3.00] [list 2.00 3.00] [list 2.00 216.50]]
    sky_wire metal5 2.00 [list [list 264.40 3.00] [list 264.40 32.36]]
    sky_wire metal5 2.00 [list [list 2.00 211.00] [list 57.20 211.00]]

    # 4b) AVSS (Analog Ground, M5):
    #     Xcp_arr.vss(23.40, 92.00) [local Y=80 in analog FET zone, 100% clear of internal M4!] -> UP to Y=148.00 -> east to X=126.20 (UP to Xvco.vss 208.76) -> east to Xlpf.vss(394.0, 145.0)
    up_m3_m5  23.40  92.00
    up_m3_m5 126.20 208.76
    sky_wire metal5 2.00 [list [list 23.40  92.00] [list 23.40 148.00] [list 394.00 148.00] [list 394.00 145.00]]
    sky_wire metal5 2.00 [list [list 126.20 148.00] [list 126.20 208.76]]

    # 4c) DVSS (Digital Ground, M5):
    #     Left trunk X=25.50 (Y=290.0..666.0: local Y=54 in Xcp_ctrl, 100% clear of internal M4!) + Top trunk Y=666.0 ->
    #     drops to Xld.vss(149.5, 484.0), Xmmd.vss(425.5, 646.0), Xdsm.vss(425.5, 472.0)!
    sky_wire metal3 0.60 [list [list 24.60 462.16] [list 25.50 462.16]]
    up_m3_m5  25.50 290.00
    up_m3_m5  25.50 462.16
    up_m3_m5 149.50 484.00
    up_m3_m5 425.50 646.00
    up_m3_m5 425.50 472.00
    sky_wire metal5 2.00 [list [list 25.50 290.00] [list 25.50 666.00] [list 425.50 666.00] [list 425.50 472.00]]
    sky_wire metal5 2.00 [list [list 149.50 666.00] [list 149.50 484.00]]

    # 4d) DVDD (Digital Supply, M5):
    #     Mid trunk X=338.20 (Y=229.0..484.0: Xcp_ctrl.vdd & Xld.vdd, + west arm Y=452.16 to Xpfd.vdd 99.60!)
    #     -> east at Y=229.0 to X=412.0 -> down to Y=17.5 -> east to Xdsm.vdd(710.2, 26.0) [picks up DNW ntap 560.0,17.5]
    #     -> UP right edge X=710.2 to Y=646.0 -> west to Xmmd.vdd(622.5, 646.0)!
    up_m3_m5  99.60 452.16
    up_m3_m5 338.20 306.00
    up_m3_m5 338.20 484.00
    up_m3_m5 710.20  26.00
    up_m3_m5 622.50 646.00
    sky_wire metal5 2.00 [list [list 99.60 452.16] [list 338.20 452.16]]
    sky_wire metal5 2.00 [list [list 338.20 484.00] [list 338.20 229.00] [list 412.00 229.00] [list 412.00 17.50] [list 710.20 17.50] [list 710.20 646.00] [list 622.50 646.00]]

    # =========================================================================
    # 5. TOP-LEVEL PIN LABELS (exact port order of sim/pll_fracn/pll_fracn_top.spice)
    # .subckt pll_fracn_top ref rst_b dsm_en gear_auto gear_mode dem_en
    #   k0..k7 ni0..ni4 clk_out i_p i_n q_p q_n vctrl fb locked avdd avss dvdd dvss
    # =========================================================================
    sky_label metal4 ref        1.20 453.20  1
    sky_label metal4 rst_b      1.20 400.00  2
    sky_label metal4 dsm_en   368.00 670.00  3
    sky_label metal4 gear_auto  1.20 536.10  4
    sky_label metal4 gear_mode  1.20 345.60  5
    sky_label metal4 dem_en     1.20 281.40  6
    for {set i 0} {$i < 8} {incr i} {
        set xk [expr {408.00 + $i * 1.40}]
        sky_label metal4 k$i $xk 3.00 [expr {7 + $i}]
    }
    for {set i 0} {$i < 5} {incr i} {
        set yn [lindex $ni_ys $i]
        sky_label metal4 ni$i 723.80 $yn [expr {15 + $i}]
    }
    sky_label metal4 clk_out  360.00 670.00 20
    sky_label metal4 i_p      106.10 180.00 21
    sky_label metal4 i_n      107.20 180.00 22
    sky_label metal4 q_p       60.05 180.00 23
    sky_label metal4 q_n       61.05 180.00 24
    sky_label metal4 vctrl      1.20 146.50 25
    sky_label metal4 fb         1.20 392.00 26
    sky_label metal4 locked   362.00 670.00 27
    sky_label metal5 avdd       2.00 110.00 28
    sky_label metal5 avss     200.00 148.00 29
    sky_label metal5 dvdd     500.00  17.50 30
    sky_label metal5 dvss     250.00 666.00 31

    save pll_fracn_top
    drc catchup
    select top cell
    set cnt [drc list count total]
    puts "=== pll_fracn_top DRC_COUNT = $cnt ==="
    if {$cnt > 0} {
        foreach item [drc listall why] { puts "  DRC(pll_fracn_top): $item" }
    }
    select clear
}

file mkdir layout/pll_fracn
cd layout/pll_fracn
foreach p {../vco ../cp ../lpf ../pfd ../lock_det ../mmd ../dsm} {
    addpath $p
}
build_pll_fracn_top

save pll_fracn_top
gds write pll_fracn_top.gds

# 1. Extract hierarchical LVS netlist
load pll_fracn_top
extract all
ext2spice lvs
ext2spice subcircuits top on
ext2spice -o pll_fracn_top_lvs.spice

# 2. Extract flat Post-Layout PEX netlist (C + CC across entire chip!)
extract all
ext2spice lvs
ext2spice hierarchy off
ext2spice cthresh 0.01
ext2spice rthresh 100
ext2spice subcircuits top on
ext2spice -o pll_fracn_top_pex.spice

quit -noprompt
