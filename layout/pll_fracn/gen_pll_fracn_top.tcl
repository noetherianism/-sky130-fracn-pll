# ============================================================================
# Top-Level Mixed-Signal Magic Layout Generator (Rev-4):
# SkyWater SKY130 400 MHz Idle-Branch-Recycling 15-Bit LFSR-DEM Fractional-N PLL
# Top Cell: pll_fracn_top (726 x 766 um = 0.5561 mm^2)
# ============================================================================
# Rev-4 Upgrades:
#   - vco_diff4      : Low-noise delay cell + 3-bit coarse bank cb0..cb2 [193.2 x 57.8 um]
#   - cp_dem_ctrl    : 15-bit LFSR (x^15+x^14+1, seed 0x2209, spaced taps) [316.0 x 240.0 um]
#   - dsm_mash111_8b : +3 carry-alignment DFFs -> true 3rd-order MASH 1-1-1 [288.0 x 508.0 um]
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

    set DYT 92.00 ;# Top digital tier shift (accommodates 15-bit LFSR +92 um & DSM +46 um!)
    set DYD 46.00 ;# DSM top-section shift

    # =========================================================================
    # 1. PLACE ALL 8 VERIFIED SUB-MACRO BLOCKS
    # =========================================================================
    # Analog Quiet Domain (AVDD / AVSS) — same compact footprint as Rev-3!
    pc cp_dem_array   xcp_arr   22.0  12.0
    pc vco_diff4      xvco      22.0 152.0
    pc lpf_gear_3rd   xlpf     280.0  12.0

    # Digital Switching Domain (DVDD / DVSS inside L-Shaped Deep N-Well)
    pc cp_dem_ctrl    xcp_ctrl  24.0 236.0
    pc pfd_tristate   xpfd      24.0 [expr {404.0 + $DYT}]
    pc lock_det_vco   xld      148.0 [expr {404.0 + $DYT}]
    pc dsm_mash111_8b xdsm     424.0  22.0
    pc mmd_8to31      xmmd     424.0 [expr {496.0 + $DYT}]

    # =========================================================================
    # 2. TRIPLE-WELL (DEEP N-WELL) ISOLATION + ANALOG GUARD MOAT
    # =========================================================================
    set yDNW_top [expr {661.00 + $DYT}]
    sky_rect dnwell  17.00 227.00 717.00 $yDNW_top
    sky_rect dnwell 416.00  14.00 717.00 $yDNW_top

    # Continuous 2.20 um nwell perimeter ring straddling DNW edge +/-1.10 um
    sky_rect nwell  15.90 225.90 417.10 228.10
    sky_rect nwell 414.90  12.90 417.10 228.10
    sky_rect nwell  15.90 225.90  18.10 [expr {$yDNW_top + 1.10}]
    sky_rect nwell 414.90  12.90 718.10  15.10
    sky_rect nwell  15.90 [expr {$yDNW_top - 1.10}] 718.10 [expr {$yDNW_top + 1.10}]
    sky_rect nwell 715.90  12.90 718.10 [expr {$yDNW_top + 1.10}]

    # Tie DNW perimeter nwell ring to DVDD along bottom-right edge
    sky_draw_tap ntap 550.00 13.50 570.00 14.50
    sky_via_m1_m2 560.00 14.00
    sky_via_m2_m3 560.00 14.00
    sky_wire metal3 0.60 [list [list 560.00 14.00] [list 560.00 17.50]]
    up_m3_m5 560.00 17.50

    # Continuous Analog N-Well Guard Moat (AVDD-tied ntap) along Top & Right of Analog Domain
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
    set y_pfd_up [expr {454.90 + $DYT}]
    set y_pfd_dn [expr {419.90 + $DYT}]
    set y_ld_up  [expr {531.50 + $DYT}]
    set y_ld_dn  [expr {532.65 + $DYT}]
    set y_bus_up [expr {394.00 + $DYT}]
    set y_bus_dn [expr {395.50 + $DYT}]

    sky_wire metal2 0.28 [list [list 125.80 $y_pfd_up] [list 131.00 $y_pfd_up]]
    up_m2_m3 131.00 $y_pfd_up
    sky_wire metal3 0.40 [list [list 131.00 $y_bus_up] [list 131.00 $y_ld_up]]
    sky_via_m3_m4 131.00 $y_ld_up;  sky_wire metal4 0.45 [list [list 131.00 $y_ld_up]  [list 148.60 $y_ld_up]]
    sky_via_m3_m4 131.00 $y_bus_up; sky_wire metal4 0.45 [list [list  14.00 $y_bus_up] [list 131.00 $y_bus_up]]
    sky_via_m3_m4  14.00 $y_bus_up; sky_wire metal3 0.40 [list [list  14.00  73.00]    [list  14.00 $y_bus_up]]
    sky_via_m3_m4  14.00  73.00;    sky_wire metal4 0.45 [list [list  14.00  73.00]    [list  22.60  73.00]]

    sky_wire metal2 0.28 [list [list 125.80 $y_pfd_dn] [list 132.40 $y_pfd_dn]]
    up_m2_m3 132.40 $y_pfd_dn
    sky_wire metal3 0.40 [list [list 132.40 $y_bus_dn] [list 132.40 $y_ld_dn]]
    sky_via_m3_m4 132.40 $y_ld_dn;  sky_wire metal4 0.45 [list [list 132.40 $y_ld_dn]  [list 148.60 $y_ld_dn]]
    sky_via_m3_m4 132.40 $y_bus_dn; sky_wire metal4 0.45 [list [list  15.20 $y_bus_dn] [list 132.40 $y_bus_dn]]
    sky_via_m3_m4  15.20 $y_bus_dn; sky_wire metal3 0.40 [list [list  15.20  74.20]    [list  15.20 $y_bus_dn]]
    sky_via_m3_m4  15.20  74.20;    sky_wire metal4 0.45 [list [list  15.20  74.20]    [list  22.60  74.20]]

    # --- 3b) Xcp_ctrl -> Xcp_arr: 8 quiet slice enable lines en0..en7 ---
    # Mid-analog cols shifted east to 220.0+i*1.20 (clear of Rev-4 Xvco right edge 214.4!)
    for {set i 0} {$i < 8} {incr i} {
        set ysrc  [expr {367.00 + $DYT + $i * 1.80}]
        set xce   [expr {345.00 + $i * 1.20}]
        set ymid1 [expr {160.00 + $i * 1.20}]
        set xcm   [expr {220.00 + $i * 1.20}]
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
    set y_ld_gh   [expr {538.40 + $DYT}]
    set y_ld_ghb  [expr {551.20 + $DYT}]
    set y_ld_lk   [expr {537.25 + $DYT}]
    set y_bus_gh  [expr {397.00 + $DYT}]
    set y_ctrl_gh [expr {347.20 + $DYT}]
    set y_top_pin [expr {670.00 + $DYT}]

    tap_m4_m3 339.20 $y_ld_gh 356.00 200.00
    sky_via_m3_m4 356.00 $y_bus_gh
    sky_wire metal4 0.45 [list [list 17.60 $y_bus_gh] [list 356.00 $y_bus_gh]]
    sky_via_m3_m4  17.60 $y_bus_gh
    sky_wire metal3 0.40 [list [list 17.60 $y_ctrl_gh] [list 17.60 $y_bus_gh]]
    sky_via_m3_m4  17.60 $y_ctrl_gh
    sky_wire metal4 0.45 [list [list 17.60 $y_ctrl_gh] [list 24.60 $y_ctrl_gh]]

    sky_wire metal4 0.45 [list [list 356.00 200.00] [list 402.00 200.00]]
    sky_via_m3_m4 402.00 200.00
    sky_wire metal3 0.40 [list [list 402.00 8.50] [list 402.00 200.00]]
    sky_via_m3_m4 402.00 8.50
    sky_wire metal4 0.45 [list [list 326.00 8.50] [list 402.00 8.50]]
    sky_wire metal4 0.45 [list [list 326.00 8.50] [list 326.00 21.00]]
    up_m2_m4 326.00 21.00
    sky_wire metal2 0.30 [list [list 323.00 21.00] [list 326.00 21.00]]

    tap_m4_m3 339.20 $y_ld_ghb 357.60 201.50
    sky_wire metal4 0.45 [list [list 357.60 201.50] [list 403.40 201.50]]
    sky_via_m3_m4 403.40 201.50
    sky_wire metal3 0.40 [list [list 403.40 7.10] [list 403.40 201.50]]
    sky_via_m3_m4 403.40 7.10
    sky_wire metal4 0.45 [list [list 319.50 7.10] [list 403.40 7.10]]
    sky_wire metal4 0.45 [list [list 319.50 7.10] [list 319.50 27.00]]
    up_m2_m4 319.50 27.00
    sky_wire metal2 0.30 [list [list 319.50 27.00] [list 323.00 27.00]]

    tap_m4_m3 339.20 $y_ld_lk 362.00 $y_top_pin

    # --- 3d) Analog Star Nodes: vcp, vctrl, cb0..cb2, clk_out, and VCO Quadrature Pads ---
    # vcp: Xcp_arr.vctrl(265.40, 45.05) -> Xlpf.vcp(281.50, 40.00)
    sky_wire metal2 0.34 [list [list 265.40 45.05] [list 271.50 45.05]]
    up_m2_m3 271.50 45.05
    sky_wire metal3 0.45 [list [list 271.50 40.00] [list 271.50 45.05]]
    sky_via_m3_m4 271.50 40.00
    sky_wire metal4 0.50 [list [list 271.50 40.00] [list 281.50 40.00]]
    up_m3_m4 281.50 40.00

    # vctrl: Xlpf.vctrl_vco(281.50, 32.50) -> Y=146.50 -> left pin (1.0, 146.5) & col 16.4 -> Xvco.vctrl(23.60, 184.20)
    tap_m4_m3 281.50 32.50 273.50 146.50
    sky_wire metal4 0.55 [list [list 1.00 146.50] [list 273.50 146.50]]
    sky_via_m3_m4  16.40 146.50
    sky_wire metal3 0.45 [list [list 16.40 146.50] [list 16.40 184.20]]
    sky_via_m3_m4  16.40 184.20
    sky_wire metal4 0.55 [list [list 16.40 184.20] [list 23.60 184.20]]
    up_m3_m4 23.60 184.20

    # Rev-4 3-bit VCO coarse bank inputs cb0, cb1, cb2: Xvco left pins (23.60, 181.2/182.2/183.2) -> M4 straight west to X=1.00!
    foreach {ycb} {181.20 182.20 183.20} {
        up_m3_m4 23.60 $ycb
        sky_wire metal4 0.45 [list [list 1.00 $ycb] [list 23.60 $ycb]]
    }

    # clk_out (400 MHz): Xvco.clk_out(212.45, 170.11) [M2] -> col 216.0 -> M4 170.11 east to col 360.0 ->
    #   UP to y_top_pin + branch at 560.0+DYT -> Xld.clk_vco & Xmmd.clk_in
    set y_clk_br  [expr {560.00 + $DYT}]
    set y_ld_clk  [expr {529.20 + $DYT}]
    set y_mmd_clk [expr {622.10 + $DYT}]
    sky_wire metal2 0.34 [list [list 212.40 170.11] [list 216.00 170.11]]
    up_m2_m4 216.00 170.11
    sky_wire metal4 0.50 [list [list 216.00 170.11] [list 360.00 170.11]]
    sky_via_m3_m4 360.00 170.11
    sky_wire metal3 0.45 [list [list 360.00 170.11] [list 360.00 $y_top_pin]]
    sky_via_m3_m4 360.00 $y_top_pin
    sky_via_m3_m4 360.00 $y_clk_br
    sky_wire metal4 0.50 [list [list 137.20 $y_clk_br] [list 418.00 $y_clk_br]]
    sky_via_m3_m4 137.20 $y_clk_br; sky_wire metal3 0.45 [list [list 137.20 $y_ld_clk] [list 137.20 $y_clk_br]]
    sky_via_m3_m4 137.20 $y_ld_clk; sky_wire metal4 0.50 [list [list 137.20 $y_ld_clk] [list 148.60 $y_ld_clk]]
    sky_via_m3_m4 418.00 $y_clk_br; sky_wire metal3 0.45 [list [list 418.00 $y_clk_br] [list 418.00 $y_mmd_clk]]
    sky_via_m3_m4 418.00 $y_mmd_clk; sky_wire metal4 0.50 [list [list 418.00 $y_mmd_clk] [list 425.00 $y_mmd_clk]]

    # Quadrature VCO Output Pads directly on Rev-4 Xvco (22 + local)
    foreach {xp yp} {192.10 180.00  193.20 180.00  102.05 180.00  103.05 180.00} {
        up_m3_m4 $xp $yp
    }

    # --- 3e) Feedback Clock fb (25 MHz): Xmmd.fb -> Xdsm.clk & Xpfd.fb & Left Pin ---
    set y_mmd_fb  [expr {624.65 + $DYT}]
    set y_fb_top  [expr {661.20 + $DYT}]
    set y_fb_bus  [expr {392.00 + $DYT}]
    set y_pfd_fb  [expr {418.20 + $DYT}]
    tap_m4_m3 623.00 $y_mmd_fb 626.60 $y_fb_top
    sky_wire metal4 0.45 [list [list 364.00 $y_fb_top] [list 626.60 $y_fb_top]]
    sky_via_m3_m4 364.00 $y_fb_top
    sky_wire metal3 0.40 [list [list 364.00 328.10] [list 364.00 $y_fb_top]]
    sky_via_m3_m4 364.00 328.10
    sky_wire metal4 0.45 [list [list 364.00 328.10] [list 424.60 328.10]]
    sky_via_m3_m4 364.00 $y_fb_bus
    sky_wire metal4 0.45 [list [list 1.00 $y_fb_bus] [list 364.00 $y_fb_bus]]
    sky_via_m3_m4  21.20 $y_fb_bus
    sky_wire metal3 0.40 [list [list 21.20 $y_fb_bus] [list 21.20 $y_pfd_fb]]
    up_m2_m3 21.20 $y_pfd_fb
    sky_wire metal2 0.30 [list [list 21.20 $y_pfd_fb] [list 25.20 $y_pfd_fb]]

    # --- 3f) DSM -> MMD 5-bit Dynamic Modulus p0..p4 ---
    set y_dsm_no  [expr {482.20 + $DYD}]
    set y_p0_bus  [expr {487.00 + $DYD}]
    set y_p2_bus  [expr {489.80 + $DYD}]
    set y_mmd_p0  [expr {534.05 + $DYT}]
    set y_mmd_p2  [expr {592.05 + $DYT}]
    set y_mmd_top [expr {652.20 + $DYT}]

    tap_m4_m3 455.80 $y_dsm_no 455.80 $y_p0_bus
    sky_wire metal4 0.45 [list [list 419.40 $y_p0_bus] [list 455.80 $y_p0_bus]]
    sky_via_m3_m4 419.40 $y_p0_bus
    sky_wire metal3 0.40 [list [list 419.40 $y_p0_bus] [list 419.40 $y_mmd_p0]]
    sky_via_m3_m4 419.40 $y_mmd_p0
    sky_wire metal4 0.45 [list [list 419.40 $y_mmd_p0] [list 424.40 $y_mmd_p0]]

    tap_m4_m3 555.80 $y_dsm_no 555.80 $y_p2_bus
    sky_wire metal4 0.45 [list [list 420.80 $y_p2_bus] [list 555.80 $y_p2_bus]]
    sky_via_m3_m4 420.80 $y_p2_bus
    sky_wire metal3 0.40 [list [list 420.80 $y_p2_bus] [list 420.80 $y_mmd_p2]]
    sky_via_m3_m4 420.80 $y_mmd_p2
    sky_wire metal4 0.45 [list [list 420.80 $y_mmd_p2] [list 424.40 $y_mmd_p2]]

    foreach {xsrc ylo_base xcol yhi_base xdst} {
        505.80 488.40 628.00 657.00 524.80
        605.80 491.20 629.40 658.40 526.00
        655.80 492.60 630.80 659.80 527.10
    } {
        set ylo [expr {$ylo_base + $DYD}]
        set yhi [expr {$yhi_base + $DYT}]
        tap_m4_m3 $xsrc $y_dsm_no $xsrc $ylo
        sky_wire metal4 0.45 [list [list [expr {min($xsrc,$xcol)}] $ylo] [list [expr {max($xsrc,$xcol)}] $ylo]]
        sky_via_m3_m4 $xcol $ylo
        sky_wire metal3 0.40 [list [list $xcol $ylo] [list $xcol $yhi]]
        sky_via_m3_m4 $xcol $yhi
        sky_wire metal4 0.45 [list [list $xdst $yhi] [list $xcol $yhi]]
        sky_via_m3_m4 $xdst $yhi
        sky_wire metal3 0.40 [list [list $xdst $y_mmd_top] [list $xdst $yhi]]
        sky_via_m3_m4 $xdst $y_mmd_top
    }

    # --- 3g) External Control & Programming Inputs ---
    # ref: Left pin -> Xpfd.ref, Xcp_ctrl.ref(367.00), Xld.ref
    set y_pfd_ref  [expr {453.20 + $DYT}]
    set y_ref_br   [expr {398.50 + $DYT}]
    set y_ld_ref   [expr {441.00 + $DYT}]
    set y_ctrl_ref 367.00
    sky_wire metal4 0.45 [list [list 1.00 $y_pfd_ref] [list 18.80 $y_pfd_ref]]
    up_m2_m4 18.80 $y_pfd_ref
    sky_wire metal2 0.30 [list [list 18.80 $y_pfd_ref] [list 25.20 $y_pfd_ref]]
    sky_wire metal3 0.40 [list [list 18.80 $y_ctrl_ref] [list 18.80 $y_pfd_ref]]
    sky_via_m3_m4 18.80 $y_ctrl_ref; sky_wire metal4 0.45 [list [list 18.80 $y_ctrl_ref] [list 24.60 $y_ctrl_ref]]
    sky_via_m3_m4 18.80 $y_ref_br;   sky_wire metal4 0.45 [list [list 18.80 $y_ref_br]   [list 134.00 $y_ref_br]]
    sky_via_m3_m4 134.00 $y_ref_br;  sky_wire metal3 0.40 [list [list 134.00 $y_ref_br]  [list 134.00 $y_ld_ref]]
    sky_via_m3_m4 134.00 $y_ld_ref;  sky_wire metal4 0.45 [list [list 134.00 $y_ld_ref]  [list 148.60 $y_ld_ref]]

    # rst_b: Left pin -> Xcp_ctrl.rst_b(362.20), Xld.rst_b, Xdsm.rst_b(314.35)
    set y_rst_bus  [expr {400.00 + $DYT}]
    set y_ld_rst   [expr {533.80 + $DYT}]
    set y_ctrl_rst 362.20
    sky_wire metal4 0.45 [list [list 1.00 $y_rst_bus] [list 366.00 $y_rst_bus]]
    sky_via_m3_m4  20.00 $y_rst_bus; sky_wire metal3 0.40 [list [list  20.00 $y_ctrl_rst] [list  20.00 $y_rst_bus]]
    sky_via_m3_m4  20.00 $y_ctrl_rst; sky_wire metal4 0.45 [list [list 20.00 $y_ctrl_rst] [list  24.60 $y_ctrl_rst]]
    sky_via_m3_m4 135.60 $y_rst_bus; sky_wire metal3 0.40 [list [list 135.60 $y_rst_bus]  [list 135.60 $y_ld_rst]]
    sky_via_m3_m4 135.60 $y_ld_rst;  sky_wire metal4 0.45 [list [list 135.60 $y_ld_rst]   [list 148.60 $y_ld_rst]]
    sky_via_m3_m4 366.00 $y_rst_bus; sky_wire metal3 0.40 [list [list 366.00 314.35]      [list 366.00 $y_rst_bus]]
    sky_via_m3_m4 366.00 314.35;     sky_wire metal4 0.45 [list [list 366.00 314.35]      [list 424.60 314.35]]

    # gear_auto, gear_mode, dem_en
    set y_gauto [expr {536.10 + $DYT}]
    set y_gmode [expr {345.60 + $DYT}]
    set y_demen 369.40
    sky_wire metal4 0.45 [list [list 1.00 $y_gauto] [list 148.60 $y_gauto]]
    sky_wire metal4 0.45 [list [list 1.00 $y_gmode] [list  24.60 $y_gmode]]
    sky_wire metal4 0.45 [list [list 1.00 $y_demen] [list  24.60 $y_demen]]

    # dsm_en: Xdsm.dsm_en(424.60, 466.50+DYD) -> col 368.0 -> Top pin
    tap_m4_m3 424.60 [expr {466.50 + $DYD}] 368.00 $y_top_pin

    # k0..k7: Xdsm left pins (unchanged!) -> bottom edge Y=3.00
    set k_ys {30.10 65.70 101.30 136.90 172.50 208.10 243.70 279.30}
    for {set i 0} {$i < 8} {incr i} {
        set yk [lindex $k_ys $i]
        set xk [expr {408.00 + $i * 1.40}]
        tap_m4_m3 424.60 $yk $xk 3.00
    }

    # ni0..ni4: Xdsm right pins (+DYD) -> right edge X=724.00
    set ni_ys {}
    foreach y0 {460.75 461.90 463.05 464.20 465.35} {
        set yn [expr {$y0 + $DYD}]
        lappend ni_ys $yn
        sky_wire metal4 0.45 [list [list 711.20 $yn] [list 724.00 $yn]]
    }

    # =========================================================================
    # 4. ISOLATED POWER DISTRIBUTION ON WIDE METAL5 (2.00 um, 0 CROSSINGS!)
    # =========================================================================

    # 4a) AVDD (Analog Supply, M5): Rev-4 Xvco.vdd at (99.20, 206.96)!
    up_m3_m5 264.40 32.36
    up_m2_m5 325.00 34.24
    sky_wire metal3 0.60 [list [list 99.20 206.90] [list 99.20 211.00]]
    up_m3_m5 99.20 211.00
    sky_wire metal5 2.00 [list [list 325.00 34.24] [list 325.00 3.00] [list 2.00 3.00] [list 2.00 216.50]]
    sky_wire metal5 2.00 [list [list 264.40 3.00] [list 264.40 32.36]]
    sky_wire metal5 2.00 [list [list 2.00 211.00] [list 99.20 211.00]]

    # 4b) AVSS (Analog Ground, M5): Rev-4 Xvco.vss at (213.20, 208.76)!
    up_m3_m5  23.40  92.00
    up_m3_m5 213.20 208.76
    sky_wire metal5 2.00 [list [list 23.40  92.00] [list 23.40 148.00] [list 394.00 148.00] [list 394.00 145.00]]
    sky_wire metal5 2.00 [list [list 213.20 148.00] [list 213.20 208.76]]

    # 4c) DVSS (Digital Ground, M5)
    set y_dvss_top [expr {666.00 + $DYT}]
    set y_pfd_vss  [expr {462.16 + $DYT}]
    set y_ld_vss   [expr {484.00 + $DYT}]
    set y_mmd_vss  [expr {646.00 + $DYT}]
    set y_dsm_vss  [expr {472.00 + $DYD}]
    sky_wire metal3 0.60 [list [list 24.60 $y_pfd_vss] [list 25.50 $y_pfd_vss]]
    up_m3_m5  25.50 384.00
    up_m3_m5  25.50 $y_pfd_vss
    up_m3_m5 149.50 $y_ld_vss
    up_m3_m5 425.50 $y_mmd_vss
    up_m3_m5 425.50 $y_dsm_vss
    sky_wire metal5 2.00 [list [list 25.50 384.00] [list 25.50 $y_dvss_top] [list 425.50 $y_dvss_top] [list 425.50 $y_dsm_vss]]
    sky_wire metal5 2.00 [list [list 149.50 $y_dvss_top] [list 149.50 $y_ld_vss]]

    # 4d) DVDD (Digital Supply, M5)
    set y_pfd_vdd [expr {452.16 + $DYT}]
    set y_ld_vdd  [expr {484.00 + $DYT}]
    set y_mmd_vdd [expr {646.00 + $DYT}]
    up_m3_m5  99.60 $y_pfd_vdd
    up_m3_m5 338.20 398.00
    up_m3_m5 338.20 $y_ld_vdd
    up_m3_m5 710.20  26.00
    up_m3_m5 622.50 $y_mmd_vdd
    sky_wire metal5 2.00 [list [list 99.60 $y_pfd_vdd] [list 338.20 $y_pfd_vdd]]
    sky_wire metal5 2.00 [list [list 338.20 $y_ld_vdd] [list 338.20 229.00] [list 412.00 229.00] [list 412.00 17.50] [list 710.20 17.50] [list 710.20 $y_mmd_vdd] [list 622.50 $y_mmd_vdd]]

    # =========================================================================
    # 5. TOP-LEVEL PIN LABELS (exact port order of sim/pll_fracn/pll_fracn_top.spice)
    # .subckt pll_fracn_top ref rst_b dsm_en gear_auto gear_mode dem_en cb0 cb1 cb2
    #   k0..k7 ni0..ni4 clk_out i_p i_n q_p q_n vctrl fb locked avdd avss dvdd dvss
    # =========================================================================
    sky_label metal4 ref        1.20 $y_pfd_ref  1
    sky_label metal4 rst_b      1.20 $y_rst_bus  2
    sky_label metal4 dsm_en   368.00 $y_top_pin  3
    sky_label metal4 gear_auto  1.20 $y_gauto    4
    sky_label metal4 gear_mode  1.20 $y_gmode    5
    sky_label metal4 dem_en     1.20 $y_demen    6
    sky_label metal4 cb0        1.20 181.20      7
    sky_label metal4 cb1        1.20 182.20      8
    sky_label metal4 cb2        1.20 183.20      9
    for {set i 0} {$i < 8} {incr i} {
        set xk [expr {408.00 + $i * 1.40}]
        sky_label metal4 k$i $xk 3.00 [expr {10 + $i}]
    }
    for {set i 0} {$i < 5} {incr i} {
        set yn [lindex $ni_ys $i]
        sky_label metal4 ni$i 723.80 $yn [expr {18 + $i}]
    }
    sky_label metal4 clk_out  360.00 $y_top_pin 23
    sky_label metal4 i_p      192.10 180.00     24
    sky_label metal4 i_n      193.20 180.00     25
    sky_label metal4 q_p      102.05 180.00     26
    sky_label metal4 q_n      103.05 180.00     27
    sky_label metal4 vctrl      1.20 146.50     28
    sky_label metal4 fb         1.20 $y_fb_bus  29
    sky_label metal4 locked   362.00 $y_top_pin 30
    sky_label metal5 avdd       2.00 110.00     31
    sky_label metal5 avss     200.00 148.00     32
    sky_label metal5 dvdd     500.00  17.50     33
    sky_label metal5 dvss     250.00 $y_dvss_top 34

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

load pll_fracn_top
extract all
ext2spice lvs
ext2spice subcircuits top on
ext2spice -o pll_fracn_top_lvs.spice

extract all
ext2spice lvs
ext2spice hierarchy off
ext2spice cthresh 0.01
ext2spice rthresh 100
ext2spice subcircuits top on
ext2spice -o pll_fracn_top_pex.spice

quit -noprompt
