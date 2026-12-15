# ============================================================================
# Top-Level Mixed-Signal Magic Layout Generator:
# SkyWater SKY130 400 MHz Dual-Bandwidth Gear-Shifting Fractional-N DS-PLL
# Top Cell: pll_fracn_top (568 x 512 um = 0.2908 mm^2)
# ============================================================================
# Floorplan & Isolation Architecture:
#   1. Analog Quiet Domain (Bottom-Left, AVDD/AVSS):
#        Xcp  : cp_gear_20u_2p5u @ ( 12.0,  12.0) [ 11.2..112.8,  11.2.. 83.8]
#        Xvco : vco_diff4        @ ( 12.0,  96.0) [ 11.2..117.4,  95.2..153.0]
#        Xlpf : lpf_gear_3rd     @ (126.0,  12.0) [125.0..245.2,  11.0..155.0]
#      Surrounded on Top (Y=162.5) and Right (X=250.5) by continuous AVDD N-Tap Guard Moat.
#   2. Digital Switching Domain (L-Shaped Deep N-Well Pocket, DVDD/DVSS):
#        Xpfd : pfd_tristate     @ ( 18.0, 180.0) [ 17.2..122.2, 179.2..238.4]
#        Xld  : lock_det         @ ( 18.0, 252.0) [ 17.2..210.8, 251.2..320.9]
#        Xmmd : mmd_8to31        @ ( 18.0, 334.0) [ 17.2..218.8, 333.2..492.9]
#        Xdsm : dsm_mash111_8b   @ (268.0,  22.0) [267.2..556.8,  21.2..484.9]
#      Enclosed in Deep N-Well (dnwell + 2.2um nwell ring tied to DVDD) with >= 6.9um gap to Analog Moat.
#   3. Strict Conflict-Free Routing Grid (in empty inter-block corridors):
#        Metal3 (0.40 um) : Vertical corridor trunks
#        Metal4 (0.45 um) : Horizontal corridor trunks & pin extensions
#        Metal5 (2.00 um) : Isolated AVDD, AVSS, DVDD, DVSS power trunks (0 crossings!)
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
    # Connect M4 (x1,y1) -> M4 (x2,y1) -> M3 (x2,y1) -> M3 (x2,y2) -> M4 via at (x2,y2)
    if {abs($x2 - $x1) > 0.01} {
        sky_wire metal4 0.45 [list [list $x1 $y1] [list $x2 $y1]]
    }
    sky_via_m3_m4 $x2 $y1
    if {abs($y2 - $y1) > 0.01} {
        sky_wire metal3 0.40 [list [list $x2 $y1] [list $x2 $y2]]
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
    # 1. PLACE ALL 7 VERIFIED MACRO BLOCKS
    # =========================================================================
    # Analog Quiet Domain (AVDD / AVSS)
    pc cp_gear_20u_2p5u xcp   12.0  12.0
    pc vco_diff4        xvco  12.0  96.0
    pc lpf_gear_3rd     xlpf 126.0  12.0

    # Digital Switching Domain (DVDD / DVSS inside Deep N-Well)
    pc pfd_tristate     xpfd  18.0 180.0
    pc lock_det         xld   18.0 252.0
    pc mmd_8to31        xmmd  18.0 334.0
    pc dsm_mash111_8b   xdsm 268.0  22.0

    # =========================================================================
    # 2. TRIPLE-WELL (DEEP N-WELL) ISOLATION + ANALOG GUARD MOAT
    # =========================================================================
    # 2a) L-Shaped Deep N-Well enclosing ALL 4 Digital blocks:
    #     Wing 1 (Top-Left+Top-Right): [ 11.0 .. 561.0, 173.0 .. 498.0 ]
    #     Wing 2 (Bottom-Right):       [261.0 .. 561.0,  14.0 .. 498.0 ]
    sky_rect dnwell  11.00 173.00 561.00 498.00
    sky_rect dnwell 261.00  14.00 561.00 498.00

    # Continuous 2.20 um nwell perimeter ring straddling DNW edge +/-1.10 um
    # (satisfies nwell.6 >= 1.03 um & outer overlap >= 0.40 um at all edges and reflex corner)
    sky_rect nwell   9.90 171.90 262.10 174.10 ;# Bottom of top-left wing
    sky_rect nwell 259.90  12.90 262.10 174.10 ;# Left of bottom-right wing
    sky_rect nwell   9.90 171.90  12.10 499.10 ;# Left of top-left wing
    sky_rect nwell 259.90  12.90 562.10  15.10 ;# Bottom of bottom-right wing
    sky_rect nwell   9.90 496.90 562.10 499.10 ;# Top edge
    sky_rect nwell 559.90  12.90 562.10 499.10 ;# Right edge

    # Tie DNW perimeter nwell ring to DVDD along bottom-right edge (X=400..420, Y=13.5..14.5)
    sky_draw_tap ntap 400.00 13.50 420.00 14.50
    sky_via_m1_m2 410.00 14.00
    sky_via_m2_m3 410.00 14.00
    sky_wire metal3 0.60 [list [list 410.00 14.00] [list 410.00 17.50]]
    up_m3_m5 410.00 17.50

    # 2b) Continuous Analog N-Well Guard Moat (AVDD-tied ntap) along Top & Right of Analog Domain
    #     Gap to DNW outer nwell: Y=171.90 - 163.00 = 8.90 um >= 4.50 um; X=259.90 - 251.00 = 8.90 um >= 4.50 um!
    sky_draw_tap ntap  10.00 162.00 251.00 163.00
    sky_draw_tap ntap 250.00  10.00 251.00 163.00
    sky_rect metal2    10.00 162.25 250.75 162.75
    sky_rect metal2   250.25  10.00 250.75 162.75
    foreach xv {14.0 70.0 130.0 190.0 248.0} { sky_via_m1_m2 $xv 162.50 }
    foreach yv {15.0 60.0 110.0 155.0}       { sky_via_m1_m2 250.50 $yv }
    # Tie moat to AVDD M5 trunk at (2.00, 162.50)
    sky_wire metal2 0.60 [list [list 2.00 162.50] [list 10.20 162.50]]
    up_m2_m5 2.00 162.50

    # =========================================================================
    # 3. SIGNAL ROUTING (STRICT HV: M3-Vertical / M4-Horizontal in empty corridors!)
    # =========================================================================

    # --- 3a) PFD -> CP & LD: up, upb, dn, dnb ---
    # Xpfd right pins (M2): up(119.85,230.90), upb(119.85,230.05), dn(119.85,195.90), dnb(119.85,195.05)
    # Xcp  left  pins (M4): up( 12.60, 60.70), upb( 12.60, 61.85), dn( 12.60, 63.00), dnb( 12.60, 76.50)
    # Xld  left  pins (M4): up( 18.60,291.30), dn ( 18.60,292.45)
    foreach {ypfd xmid ybus xcol ycp} {
        230.90 124.20 158.60  3.60  60.70
        230.05 125.50 159.90  4.80  61.85
        195.90 126.80 161.20  6.00  63.00
        195.05 128.10 162.50  7.20  76.50
    } {
        sky_wire metal2 0.28 [list [list 119.80 $ypfd] [list $xmid $ypfd]]
        up_m2_m3 $xmid $ypfd
        sky_wire metal3 0.40 [list [list $xmid $ypfd] [list $xmid $ybus]]
        sky_via_m3_m4 $xmid $ybus
        sky_wire metal4 0.45 [list [list $xcol $ybus] [list $xmid $ybus]]
        sky_via_m3_m4 $xcol $ybus
        sky_wire metal3 0.40 [list [list $xcol $ycp] [list $xcol $ybus]]
        sky_via_m3_m4 $xcol $ycp
        sky_wire metal4 0.45 [list [list $xcol $ycp] [list 12.60 $ycp]]
    }
    # Tap up (col 3.60) and dn (col 6.00) UP from ybus to Xld.up (18.60, 291.30) & Xld.dn (18.60, 292.45)
    sky_wire metal3 0.40 [list [list 3.60 158.60] [list 3.60 291.30]]
    sky_via_m3_m4 3.60 291.30
    sky_wire metal4 0.45 [list [list 3.60 291.30] [list 18.60 291.30]]

    sky_wire metal3 0.40 [list [list 6.00 161.20] [list 6.00 292.45]]
    sky_via_m3_m4 6.00 292.45
    sky_wire metal4 0.45 [list [list 6.00 292.45] [list 18.60 292.45]]

    # --- 3b) Lock Detector -> CP & LPF: gear_hi, gear_hib, and top pin locked ---
    # Xld  right pins (M4): locked(209.20, 298.20), gear_hi(209.20, 300.50), gear_hib(209.20, 301.65)
    # Xcp  left  pins (M4): gear_hi(12.60, 58.40), gear_hib(12.60, 59.55)
    # Xlpf bottom-mid (M2): gear_hi(169.00, 21.00 -> M4 drop at X=172.0 down to Y=8.50),
    #                       gear_hib(169.00, 27.00 -> M2 left to 165.50 -> M4 drop down to Y=7.10)
    # Route gear_hi & gear_hib from Xld right -> central cols 214.0/215.5 -> M4 corridor Y=164.6/166.0 ->
    #   LEFT to Xcp cols 8.40/9.60 (down to 58.40/59.55) AND DOWN at X=121.0/122.4? No, go down at X=247.0/248.4 -> bottom bus Y=8.50/7.10 -> Xlpf!
    # Check X=247.0/248.4: Xlpf right is 245.2, Guard Moat vertical is 250.0 (on M1/M2, NO M3!) -> X=247.0/248.4 is 100% empty on M3!!
    # gear_hi:
    tap_m4_m3 209.20 300.50 214.00 164.60
    sky_wire metal4 0.45 [list [list 8.40 164.60] [list 247.00 164.60]]
    # Branch to Xcp.gear_hi (12.60, 58.40) via col 8.40
    sky_via_m3_m4 8.40 164.60
    sky_wire metal3 0.40 [list [list 8.40 58.40] [list 8.40 164.60]]
    sky_via_m3_m4 8.40 58.40
    sky_wire metal4 0.45 [list [list 8.40 58.40] [list 12.60 58.40]]
    # Branch to Xlpf.gear_hi (172.00, 21.00) via col 247.00 -> bottom M4 Y=8.50 -> X=172.00 -> M4 up to 21.00 -> M2
    sky_via_m3_m4 247.00 164.60
    sky_wire metal3 0.40 [list [list 247.00 8.50] [list 247.00 164.60]]
    sky_via_m3_m4 247.00 8.50
    sky_wire metal4 0.45 [list [list 172.00 8.50] [list 247.00 8.50]]
    sky_wire metal4 0.45 [list [list 172.00 8.50] [list 172.00 21.00]]
    up_m2_m4 172.00 21.00
    sky_wire metal2 0.30 [list [list 169.00 21.00] [list 172.00 21.00]]

    # gear_hib:
    tap_m4_m3 209.20 301.65 215.50 166.00
    sky_wire metal4 0.45 [list [list 9.60 166.00] [list 248.40 166.00]]
    # Branch to Xcp.gear_hib (12.60, 59.55) via col 9.60
    sky_via_m3_m4 9.60 166.00
    sky_wire metal3 0.40 [list [list 9.60 59.55] [list 9.60 166.00]]
    sky_via_m3_m4 9.60 59.55
    sky_wire metal4 0.45 [list [list 9.60 59.55] [list 12.60 59.55]]
    # Branch to Xlpf.gear_hib (165.50, 27.00) via col 248.40 -> bottom M4 Y=7.10 -> X=165.50 -> M4 up to 27.00 -> M2 right to 169.00
    sky_via_m3_m4 248.40 166.00
    sky_wire metal3 0.40 [list [list 248.40 7.10] [list 248.40 166.00]]
    sky_via_m3_m4 248.40 7.10
    sky_wire metal4 0.45 [list [list 165.50 7.10] [list 248.40 7.10]]
    sky_wire metal4 0.45 [list [list 165.50 7.10] [list 165.50 27.00]]
    up_m2_m4 165.50 27.00
    sky_wire metal2 0.30 [list [list 165.50 27.00] [list 169.00 27.00]]

    # locked -> Top chip pin at (224.00, 509.00) via col 224.00
    tap_m4_m3 209.20 298.20 224.00 509.00

    # --- 3c) Analog Star Nodes: vcp, vctrl, clk_out, and VCO Quadrature Pads ---
    # vcp: Xcp.vctrl (111.20, 22.20) [M2] -> col 119.50 -> M3 up to 40.00 -> M4 right to Xlpf.vcp (127.50, 40.00) [M3]
    sky_wire metal2 0.34 [list [list 111.20 22.20] [list 119.50 22.20]]
    up_m2_m3 119.50 22.20
    sky_wire metal3 0.45 [list [list 119.50 22.20] [list 119.50 40.00]]
    sky_via_m3_m4 119.50 40.00
    sky_wire metal4 0.50 [list [list 119.50 40.00] [list 127.50 40.00]]
    up_m3_m4 127.50 40.00

    # vctrl: Xlpf.vctrl_vco (127.50, 32.50) [M4] -> col 121.00 -> M3 up to 89.50 -> M4 left to 1.00 (pin) & col 10.60 -> M3 up to 125.95 -> Xvco.vctrl (13.60, 125.95) [M3]
    tap_m4_m3 127.50 32.50 121.00 89.50
    sky_wire metal4 0.55 [list [list 1.00 89.50] [list 121.00 89.50]]
    sky_via_m3_m4 10.60 89.50
    sky_wire metal3 0.45 [list [list 10.60 89.50] [list 10.60 125.95]]
    sky_via_m3_m4 10.60 125.95
    sky_wire metal4 0.55 [list [list 10.60 125.95] [list 13.60 125.95]]
    up_m3_m4 13.60 125.95

    # clk_out (400 MHz!): Xvco.clk_out (115.45, 114.11) [M2] -> col 122.60 -> M3 up to Y=167.50 -> M4 left to col 12.40 -> M3 up to 460.10 (Xmmd.clk_in) & 509.00 (top pin!)
    sky_wire metal2 0.34 [list [list 115.40 114.11] [list 122.60 114.11]]
    up_m2_m3 122.60 114.11
    sky_wire metal3 0.45 [list [list 122.60 114.11] [list 122.60 167.50]]
    sky_via_m3_m4 122.60 167.50
    sky_wire metal4 0.50 [list [list 12.40 167.50] [list 122.60 167.50]]
    sky_via_m3_m4 12.40 167.50
    sky_wire metal3 0.45 [list [list 12.40 167.50] [list 12.40 509.00]]
    sky_via_m3_m4 12.40 460.10
    sky_wire metal4 0.50 [list [list 12.40 460.10] [list 19.00 460.10]]
    sky_via_m3_m4 12.40 509.00

    # Quadrature VCO Outputs i_p, i_n, q_p, q_n -> compact M4 pin pads directly on Xvco (0 extra Miller C!)
    foreach {xp yp} {
        96.10 124.00
        97.20 124.00
        50.05 124.00
        51.05 124.00
    } {
        up_m3_m4 $xp $yp
    }

    # --- 3d) Feedback Clock fb (25 MHz): Xmmd.fb -> Xdsm.clk & Xpfd.fb & Left pin ---
    # Xmmd.fb (217.00, 462.65) [M4] -> col 226.00 -> M3 down to Y=328.10 (tap M4 right to Xdsm.clk 268.60, 328.10)
    #   and continue M3 down to Y=243.00 -> M4 left to 1.00 (pin) & col 14.00 -> M3 down to 194.20 -> M2 to Xpfd.fb (19.15, 194.20)
    tap_m4_m3 217.00 462.65 226.00 243.00
    sky_via_m3_m4 226.00 328.10
    sky_wire metal4 0.45 [list [list 226.00 328.10] [list 268.60 328.10]]
    sky_wire metal4 0.45 [list [list 1.00 243.00] [list 226.00 243.00]]
    sky_via_m3_m4 14.00 243.00
    sky_wire metal3 0.40 [list [list 14.00 194.20] [list 14.00 243.00]]
    up_m2_m3 14.00 194.20
    sky_wire metal2 0.30 [list [list 14.00 194.20] [list 19.20 194.20]]

    # --- 3e) DSM -> MMD 5-bit Dynamic Modulus p0..p4 (Top Corridor Y = 493.8..499.4) ---
    # Xdsm.no0..4 (M4): X=[299.80, 349.80, 399.80, 449.80, 499.80], Y=482.20
    # Xmmd.p0(18.40, 372.05), p2(18.40, 430.05), p1(118.80, 490.20), p3(120.00, 490.20), p4(121.10, 490.20)
    # p0 (no0 -> Y=493.8 -> col 14.00 -> 372.05)
    tap_m4_m3 299.80 482.20 299.80 493.80
    sky_wire metal4 0.45 [list [list 14.00 493.80] [list 299.80 493.80]]
    sky_via_m3_m4 14.00 493.80
    sky_wire metal3 0.40 [list [list 14.00 372.05] [list 14.00 493.80]]
    sky_via_m3_m4 14.00 372.05
    sky_wire metal4 0.45 [list [list 14.00 372.05] [list 18.40 372.05]]

    # p2 (no2 -> Y=496.6 -> col 15.20 -> 430.05)
    tap_m4_m3 399.80 482.20 399.80 496.60
    sky_wire metal4 0.45 [list [list 15.20 496.60] [list 399.80 496.60]]
    sky_via_m3_m4 15.20 496.60
    sky_wire metal3 0.40 [list [list 15.20 430.05] [list 15.20 496.60]]
    sky_via_m3_m4 15.20 430.05
    sky_wire metal4 0.45 [list [list 15.20 430.05] [list 18.40 430.05]]

    # p1 (no1 -> Y=495.2 -> 118.80), p3 (no3 -> Y=498.0 -> 120.00), p4 (no4 -> Y=499.4 -> 121.10)
    foreach {xdsm_x ytrk xmmd_x} {
        349.80 495.20 118.80
        449.80 498.00 120.00
        499.80 499.40 121.10
    } {
        tap_m4_m3 $xdsm_x 482.20 $xdsm_x $ytrk
        sky_wire metal4 0.45 [list [list $xmmd_x $ytrk] [list $xdsm_x $ytrk]]
        sky_via_m3_m4 $xmmd_x $ytrk
        sky_wire metal3 0.40 [list [list $xmmd_x 490.20] [list $xmmd_x $ytrk]]
        sky_via_m3_m4 $xmmd_x 490.20
    }

    # --- 3f) External Control & Programming Inputs ---
    # ref: Left pin (1.0, 229.20) -> Xpfd.ref (19.15, 229.20) [M2] & col 15.40 UP to Xld.ref (18.60, 289.00) [M4]
    sky_wire metal4 0.45 [list [list 1.00 229.20] [list 15.40 229.20]]
    up_m2_m4 15.40 229.20
    sky_wire metal2 0.30 [list [list 15.40 229.20] [list 19.20 229.20]]
    sky_wire metal3 0.40 [list [list 15.40 229.20] [list 15.40 289.00]]
    sky_via_m3_m4 15.40 289.00
    sky_wire metal4 0.45 [list [list 15.40 289.00] [list 18.60 289.00]]

    # gear_auto: Left pin (1.0, 299.35) -> Xld.gear_auto (18.60, 299.35) [M4]
    sky_wire metal4 0.45 [list [list 1.00 299.35] [list 18.60 299.35]]

    # rst_b: Left pin (1.0, 297.05) -> Xld.rst_b (18.60, 297.05) [M4]
    #   & col 11.00 UP to Y=326.00 -> M4 right to col 228.00 -> M3 down to Y=314.35 -> M4 right to Xdsm.rst_b (268.60, 314.35)
    sky_wire metal4 0.45 [list [list 1.00 297.05] [list 18.60 297.05]]
    sky_via_m3_m4 11.00 297.05
    sky_wire metal3 0.40 [list [list 11.00 297.05] [list 11.00 326.00]]
    sky_via_m3_m4 11.00 326.00
    sky_wire metal4 0.45 [list [list 11.00 326.00] [list 228.00 326.00]]
    sky_via_m3_m4 228.00 326.00
    sky_wire metal3 0.40 [list [list 228.00 314.35] [list 228.00 326.00]]
    sky_via_m3_m4 228.00 314.35
    sky_wire metal4 0.45 [list [list 228.00 314.35] [list 268.60 314.35]]

    # dsm_en: Xdsm.dsm_en (268.60, 466.50) [M4] -> col 246.00 -> M3 UP to Top pin (246.00, 509.00)
    tap_m4_m3 268.60 466.50 246.00 509.00

    # k0..k7: Xdsm left pins (268.60, 30.10..279.30) -> staggered cols 254.0..263.8 -> M3 DOWN to bottom edge Y=3.00!
    set k_ys {30.10 65.70 101.30 136.90 172.50 208.10 243.70 279.30}
    for {set i 0} {$i < 8} {incr i} {
        set yk [lindex $k_ys $i]
        set xk [expr {254.00 + $i * 1.40}]
        tap_m4_m3 268.60 $yk $xk 3.00
    }

    # ni0..ni4: Xdsm right pins (555.20, 460.75..465.35) -> M4 straight RIGHT to chip right edge X=566.00!
    set ni_ys {460.75 461.90 463.05 464.20 465.35}
    for {set i 0} {$i < 5} {incr i} {
        set yn [lindex $ni_ys $i]
        sky_wire metal4 0.45 [list [list 555.20 $yn] [list 566.00 $yn]]
    }

    # =========================================================================
    # 4. ISOLATED POWER DISTRIBUTION ON WIDE METAL5 (2.00 um, 0 CROSSINGS!)
    # =========================================================================

    # 4a) AVDD (Analog Supply, M5):
    #     Left trunk X=2.00 (Y=3.00..162.50) + bottom arm Y=3.00 to Xlpf.vdd(171.00, 34.24) + top arm Y=156.50 to Xvco.vdd(47.20, 150.96)
    #     Xcp.vdd (13.65, 52.36) [M3] -> M4 left to (2.00, 52.36) -> M5
    up_m3_m4 13.65 52.36
    sky_wire metal4 0.60 [list [list 2.00 52.36] [list 13.65 52.36]]
    sky_via_m4_m5 2.00 52.36
    #     Xvco.vdd (47.20, 150.96) [M3] -> M3 up to 156.50 -> M5
    sky_wire metal3 0.60 [list [list 47.20 150.90] [list 47.20 156.50]]
    up_m3_m5 47.20 156.50
    #     Xlpf.vdd (171.00, 34.24) [M2] -> M5 straight down to Y=3.00 (X=171.00 is clear of C1/C2 M5!)
    up_m2_m5 171.00 34.24
    sky_wire metal5 2.00 [list [list 171.00 34.24] [list 171.00 3.00] [list 2.00 3.00] [list 2.00 162.50]]
    sky_wire metal5 2.00 [list [list 2.00 156.50] [list 47.20 156.50]]

    # 4b) AVSS (Analog Ground, M5):
    #     Xcp right VSS trunk (110.80, 82.56) [M3] -> Xvco right VSS trunk (116.20, 152.76) [M3] -> Y=158.00 -> Xlpf M5 VSS bus (240.00, 145.00)!
    up_m3_m5 110.80  82.56
    up_m3_m5 116.20 152.76
    sky_wire metal5 2.00 [list [list 110.80 82.56] [list 116.20 82.56] [list 116.20 158.00] [list 240.00 158.00] [list 240.00 145.00]]

    # 4c) DVSS (Digital Ground, M5):
    #     Left digital vertical trunk X=19.50 (Y=238.16..506.00) -> Top horizontal Y=506.00 -> Xdsm.vss (269.50, 472.00) [M3]!
    sky_wire metal3 0.60 [list [list 18.60 238.16] [list 19.50 238.16]]
    up_m3_m5  19.50 238.16
    up_m3_m5  19.50 312.00
    up_m3_m5  19.50 484.00
    up_m3_m5 269.50 472.00
    sky_wire metal5 2.00 [list [list 19.50 238.16] [list 19.50 506.00] [list 269.50 506.00] [list 269.50 472.00]]

    # 4d) DVDD (Digital Supply, M5):
    #     Middle vertical trunk X=221.00 (Y=174.00..484.00) connects Xpfd/Xld/Xmmd vdd ->
    #     Steps right at Y=174.00 to X=252.00 -> DOWN to Y=17.50 -> RIGHT to Xdsm.vdd (554.20, 26.00) [M3] (and picks up DNW ntap at 410.00, 17.50)!
    up_m3_m5  93.60 228.16
    up_m3_m5 208.20 312.00
    up_m3_m5 216.50 484.00
    up_m3_m5 554.20  26.00
    sky_wire metal5 2.00 [list [list 93.60 228.16] [list 221.00 228.16]]
    sky_wire metal5 2.00 [list [list 208.20 312.00] [list 221.00 312.00]]
    sky_wire metal5 2.00 [list [list 216.50 484.00] [list 221.00 484.00] [list 221.00 174.00] [list 252.00 174.00] [list 252.00 17.50] [list 554.20 17.50] [list 554.20 26.00]]

    # =========================================================================
    # 5. TOP-LEVEL PIN LABELS (exact port order of sim/pll_fracn/pll_fracn_top.spice)
    # .subckt pll_fracn_top ref rst_b dsm_en gear_auto
    #   k0 k1 k2 k3 k4 k5 k6 k7 ni0 ni1 ni2 ni3 ni4
    #   clk_out i_p i_n q_p q_n vctrl fb locked avdd avss dvdd dvss
    # =========================================================================
    sky_label metal4 ref        1.20 229.20  1
    sky_label metal4 rst_b      1.20 297.05  2
    sky_label metal4 dsm_en   246.00 509.00  3
    sky_label metal4 gear_auto  1.20 299.35  4
    for {set i 0} {$i < 8} {incr i} {
        set xk [expr {254.00 + $i * 1.40}]
        sky_label metal4 k$i $xk 3.00 [expr {5 + $i}]
    }
    for {set i 0} {$i < 5} {incr i} {
        set yn [lindex $ni_ys $i]
        sky_label metal4 ni$i 565.80 $yn [expr {13 + $i}]
    }
    sky_label metal4 clk_out   12.40 509.00 18
    sky_label metal4 i_p       96.10 124.00 19
    sky_label metal4 i_n       97.20 124.00 20
    sky_label metal4 q_p       50.05 124.00 21
    sky_label metal4 q_n       51.05 124.00 22
    sky_label metal4 vctrl      1.20  89.50 23
    sky_label metal4 fb         1.20 243.00 24
    sky_label metal4 locked   224.00 509.00 25
    sky_label metal5 avdd       2.00 110.00 26
    sky_label metal5 avss     180.00 158.00 27
    sky_label metal5 dvdd     350.00  17.50 28
    sky_label metal5 dvss     150.00 506.00 29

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
