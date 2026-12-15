# ============================================================================
# Parametric Magic Layout Generator: Programmable Glitch-Free MMD (mmd_8to31)
# Hierarchy (1-to-1 LVS with sim/mmd/mmd_8to31.spice):
#   - Leaf cells: mmd_inv, mmd_inv_drv, mmd_tg, mmd_nand2, mmd_nor2, mmd_nand3
#   - mmd_dff_clr    (40.20 x 31.60 um)
#   - div23_cell     (92.00 x 53.00 um, Stages 0, 1, 2)
#   - div23_cell_s3  (92.00 x 53.00 um, Stage 3 w/ preset-bypass en=p4)
#   - mmd_8to31      (198.0 x 166.0 um, 4 stages + clk buf + 2-stage retimer + guard ring)
# ============================================================================

source layout/lib/sky130_m2_cells.tcl

proc mmd_rt {x_pin y_pin x_col y_trk} {
    if {abs($x_pin - $x_col) > 0.01} {
        sky_wire metal2 0.22 [list [list $x_pin $y_pin] [list $x_col $y_pin]]
    }
    m2_tap_m2_m3 $x_col $y_pin $y_trk
}

proc mmd_m2_to_m4 {x y} {
    sky_via_m2_m3 $x $y
    sky_via_m3_m4 $x $y
}

# ----------------------------------------------------------------------------
# 1. Rev-2 div23_cell (clk_in mod_in p clk_out mod_out vdd vss) [92.00 x 53.00 um]
#    Registered-Modulus Vaucher 2/3 Cell (Zero multi-stage backward ripple!)
#      d1 = ~(q1 | (q2 & p)), d2 = q1 & mod_in
#      clk_out = ~q1 (xco), mod_out = q2 (xmd)
# ----------------------------------------------------------------------------
proc build_div23_cell {} {
    cellname create div23_cell
    load div23_cell
    set W 92.00
    set yt 41.60

    # Bottom tier (Y = 0..31.60):
    #   Xff1 [ 3.70..43.90] (int VSS@ 3.95, VDD@43.65)
    #   Xff2 [48.40..88.60] (int VSS@48.65, VDD@88.35)
    #   Center gap: 44.65, 45.65, 46.65, 47.65 (1.00 um pitch!)
    #   Right gap : 89.55, 90.65 (1.10 um pitch!)
    m2_pc mmd_dff_clr xff1  3.70 0.00
    m2_pc mmd_dff_clr xff2 48.40 0.00

    # Top logic row (Y = 41.60..53.00):
    m2_pc mmd_nand2   xswb  4.20 $yt
    m2_pc mmd_inv     xsw  13.40 $yt
    m2_pc mmd_nor2    xd1  20.20 $yt
    m2_pc mmd_nand2   xmb  29.40 $yt
    m2_pc mmd_inv     xmo  38.60 $yt
    m2_pc mmd_inv_drv xmd  45.40 $yt
    m2_pc mmd_inv_drv xco  54.00 $yt

    foreach ry {0.00 20.20 41.60} {
        sky_rect metal2 0.00 [expr {$ry +  0.04}] $W [expr {$ry +  0.44}]
        sky_rect metal2 0.00 [expr {$ry + 10.96}] $W [expr {$ry + 11.36}]
        sky_rect nwell -0.25 [expr {$ry +  8.15}] [expr {$W + 0.25}] [expr {$ry + 11.60}]
        sky_via_m2_m3 0.25 [expr {$ry + 0.24}]
        sky_via_m2_m3 [expr {$W - 0.25}] [expr {$ry + 11.16}]
    }
    sky_wire metal3 0.36 [list [list 0.25 0.24] [list 0.25 [expr {$yt + 0.24}]]]
    sky_wire metal3 0.36 [list [list [expr {$W - 0.25}] 11.16] [list [expr {$W - 0.25}] [expr {$yt + 11.16}]]]

    # Tie clr_b of Xff1 & Xff2 to VDD (Y=11.16)
    mmd_rt  3.90 18.90  2.95 11.16
    mmd_rt 48.60 18.90 46.65 11.16

    set t_clk    32.35
    set t_modin  33.20
    set t_p      34.05
    set t_q1     34.90
    set t_q2b    35.75
    set t_q2     36.60
    set t_swb    37.45
    set t_sw     38.30
    set t_d1     39.15
    set t_mod    40.00

    # 1) clk_in (32.35)
    mmd_rt  3.90  4.10  1.15 $t_clk
    mmd_rt 48.60  4.10 45.65 $t_clk
    sky_wire metal2 0.22 [list [list 0.15 $t_clk] [list 45.65 $t_clk]]

    # 2) mod_in (33.20) -> xmb.b
    mmd_rt 29.60 [expr {$yt+4.95}] 28.55 $t_modin
    sky_wire metal2 0.22 [list [list 0.15 $t_modin] [list 28.55 $t_modin]]

    # 3) p (34.05) -> xswb.b
    mmd_rt  4.40 [expr {$yt+4.95}]  2.95 $t_p
    sky_wire metal2 0.22 [list [list 0.15 $t_p] [list 2.95 $t_p]]

    # 4) q1 (34.90) -> xd1.a, xmb.a, xco.a
    mmd_rt 43.70 17.20 44.65 $t_q1
    mmd_rt 20.40 [expr {$yt+4.10}] 18.60 $t_q1
    mmd_rt 29.60 [expr {$yt+4.10}] 27.65 $t_q1
    mmd_rt 54.20 [expr {$yt+4.10}] 52.80 $t_q1
    sky_wire metal2 0.22 [list [list 18.60 $t_q1] [list 52.80 $t_q1]]

    # 5) q2b (35.75) -> xmd.a
    mmd_rt 88.40 18.05 89.55 $t_q2b
    mmd_rt 45.60 [expr {$yt+4.10}] 43.60 $t_q2b
    sky_wire metal2 0.22 [list [list 43.60 $t_q2b] [list 89.55 $t_q2b]]

    # 6) q2 (36.60) -> xswb.a
    mmd_rt 88.40 17.20 90.65 $t_q2
    mmd_rt  4.40 [expr {$yt+4.10}]  1.15 $t_q2
    sky_wire metal2 0.22 [list [list 1.15 $t_q2] [list 90.65 $t_q2]]

    # 7) sw_b (37.45)
    mmd_rt  9.60 [expr {$yt+6.65}] 10.80 $t_swb
    mmd_rt 13.60 [expr {$yt+4.10}] 12.40 $t_swb
    sky_wire metal2 0.22 [list [list 10.80 $t_swb] [list 12.40 $t_swb]]

    # 8) sw (38.30, left of X=20)
    mmd_rt 16.40 [expr {$yt+6.65}] 17.40 $t_sw
    mmd_rt 20.40 [expr {$yt+4.95}] 19.50 $t_sw
    sky_wire metal2 0.22 [list [list 17.40 $t_sw] [list 19.50 $t_sw]]

    # 9) d1 (39.15, left of X=27)
    mmd_rt 25.60 [expr {$yt+6.65}] 26.60 $t_d1
    mmd_rt  3.90 13.80  2.05 $t_d1
    sky_wire metal2 0.22 [list [list 2.05 $t_d1] [list 26.60 $t_d1]]

    # 10) d2_b (reuse t_sw=38.30 right of X=35!)
    mmd_rt 34.80 [expr {$yt+6.65}] 35.80 $t_sw
    mmd_rt 38.80 [expr {$yt+4.10}] 37.60 $t_sw
    sky_wire metal2 0.22 [list [list 35.80 $t_sw] [list 37.60 $t_sw]]

    # 11) d2 (reuse t_d1=39.15 right of X=42!): xmo.y -> xff2.d
    mmd_rt 41.60 [expr {$yt+6.65}] 42.60 $t_d1
    mmd_rt 48.60 13.80 47.65 $t_d1
    sky_wire metal2 0.22 [list [list 42.60 $t_d1] [list 47.65 $t_d1]]

    # 12) mod_out (40.00): xmd.y -> right pin (91.85, 40.00)
    mmd_rt 48.80 [expr {$yt+6.65}] 50.20 $t_mod
    sky_wire metal2 0.22 [list [list 50.20 $t_mod] [list 91.85 $t_mod]]

    # 13) clk_out: xco.y(57.40, yt+6.65) -> right pin (91.85, yt+6.65) on M2!
    sky_wire metal2 0.22 [list [list 57.40 [expr {$yt+6.65}]] [list 91.85 [expr {$yt+6.65}]]]

    # Pin Labels (.subckt div23_cell clk_in mod_in p clk_out mod_out vdd vss)
    sky_label metal2 clk_in   0.30 $t_clk 1
    sky_label metal2 mod_in   0.30 $t_modin 2
    sky_label metal2 p        0.30 $t_p 3
    sky_label metal2 clk_out 91.60 [expr {$yt+6.65}] 4
    sky_label metal2 mod_out 91.60 $t_mod 5
    sky_label metal2 vdd     90.50 [expr {$yt+11.16}] 6
    sky_label metal2 vss      1.20  0.24 7
    save div23_cell
    m2_check_drc div23_cell
}

# ----------------------------------------------------------------------------
# 2. Rev-2 div23_cell_s3 (clk_in en p mod_out vdd vss)  [92.00 x 53.00 um]
#    Synchronous-Bypass Stage 3 (Zero async preset glitch!)
#      d1 = en & ~(q1 | (q2 & p)), d2 = ~(q1b & en), mod_out = q2 (xmd)
# ----------------------------------------------------------------------------
proc build_div23_cell_s3 {} {
    cellname create div23_cell_s3
    load div23_cell_s3
    set W 92.00
    set yt 41.60

    # Bottom tier: Xff1 [3.70..43.90], Xff2 [48.90..89.10]
    #   Center 5 cols: 44.55, 45.45, 46.35, 47.25, 48.15 (0.90 um pitch!)
    #   Right  2 cols: 89.80, 90.75 (0.95 um pitch!)
    m2_pc mmd_dff_clr xff1  3.70 0.00
    m2_pc mmd_dff_clr xff2 48.90 0.00

    # Top logic row (Y = 41.60..53.00):
    m2_pc mmd_nand2   xswb  4.20 $yt
    m2_pc mmd_inv     xsw  13.40 $yt
    m2_pc mmd_nor2    xd1n 20.20 $yt
    m2_pc mmd_nand2   xd1b 29.40 $yt
    m2_pc mmd_inv     xd1  38.60 $yt
    m2_pc mmd_nand2   xd2  51.60 $yt
    m2_pc mmd_inv_drv xmd  61.60 $yt

    foreach ry {0.00 20.20 41.60} {
        sky_rect metal2 0.00 [expr {$ry +  0.04}] $W [expr {$ry +  0.44}]
        sky_rect metal2 0.00 [expr {$ry + 10.96}] $W [expr {$ry + 11.36}]
        sky_rect nwell -0.25 [expr {$ry +  8.15}] [expr {$W + 0.25}] [expr {$ry + 11.60}]
        sky_via_m2_m3 0.25 [expr {$ry + 0.24}]
        sky_via_m2_m3 [expr {$W - 0.25}] [expr {$ry + 11.16}]
    }
    sky_wire metal3 0.36 [list [list 0.25 0.24] [list 0.25 [expr {$yt + 0.24}]]]
    sky_wire metal3 0.36 [list [list [expr {$W - 0.25}] 11.16] [list [expr {$W - 0.25}] [expr {$yt + 11.16}]]]

    # Tie clr_b of Xff1 & Xff2 to VDD (Y=11.16)
    mmd_rt  3.90 18.90  2.95 11.16
    mmd_rt 49.10 18.90 47.25 11.16

    set t_clk   32.35
    set t_en    33.20
    set t_p     34.05
    set t_q1    34.90
    set t_q1b   35.75
    set t_q2    36.60
    set t_q2b   37.45
    set t_sw    38.30
    set t_d1    39.15
    set t_d2    40.00

    # 1) clk_in (32.35)
    mmd_rt  3.90  4.10  1.15 $t_clk
    mmd_rt 49.10  4.10 45.45 $t_clk
    sky_wire metal2 0.22 [list [list 0.15 $t_clk] [list 45.45 $t_clk]]

    # 2) en (33.20) -> xd1b.b, xd2.b
    mmd_rt 29.60 [expr {$yt+4.95}] 28.55 $t_en
    mmd_rt 51.80 [expr {$yt+4.95}] 50.40 $t_en
    sky_wire metal2 0.22 [list [list 0.15 $t_en] [list 50.40 $t_en]]

    # 3) p (34.05) -> xswb.b
    mmd_rt  4.40 [expr {$yt+4.95}]  2.95 $t_p
    sky_wire metal2 0.22 [list [list 0.15 $t_p] [list 2.95 $t_p]]

    # 4) q1 (34.90) -> xd1n.a
    mmd_rt 43.70 17.20 44.55 $t_q1
    mmd_rt 20.40 [expr {$yt+4.10}] 18.60 $t_q1
    sky_wire metal2 0.22 [list [list 18.60 $t_q1] [list 44.55 $t_q1]]

    # 5) q1b (35.75) -> xd2.a
    mmd_rt 43.70 18.05 46.35 $t_q1b
    mmd_rt 51.80 [expr {$yt+4.10}] 49.40 $t_q1b
    sky_wire metal2 0.22 [list [list 46.35 $t_q1b] [list 49.40 $t_q1b]]

    # 6) q2 (36.60) -> xswb.a
    mmd_rt 88.90 17.20 90.75 $t_q2
    mmd_rt  4.40 [expr {$yt+4.10}]  1.15 $t_q2
    sky_wire metal2 0.22 [list [list 1.15 $t_q2] [list 90.75 $t_q2]]

    # 7) q2b (37.45, right of X=60) -> xmd.a
    mmd_rt 88.90 18.05 89.80 $t_q2b
    mmd_rt 61.80 [expr {$yt+4.10}] 60.20 $t_q2b
    sky_wire metal2 0.22 [list [list 60.20 $t_q2b] [list 89.80 $t_q2b]]

    # 8) sw_b (reuse 37.45 left of X=13!)
    mmd_rt  9.60 [expr {$yt+6.65}] 10.80 $t_q2b
    mmd_rt 13.60 [expr {$yt+4.10}] 12.40 $t_q2b
    sky_wire metal2 0.22 [list [list 10.80 $t_q2b] [list 12.40 $t_q2b]]

    # 9) sw (38.30, X=17..20)
    mmd_rt 16.40 [expr {$yt+6.65}] 17.40 $t_sw
    mmd_rt 20.40 [expr {$yt+4.95}] 19.50 $t_sw
    sky_wire metal2 0.22 [list [list 17.40 $t_sw] [list 19.50 $t_sw]]

    # 10) d1_n (reuse 38.30, X=26..28)
    mmd_rt 25.60 [expr {$yt+6.65}] 26.60 $t_sw
    mmd_rt 29.60 [expr {$yt+4.10}] 27.65 $t_sw
    sky_wire metal2 0.22 [list [list 26.60 $t_sw] [list 27.65 $t_sw]]

    # 11) d1_b (reuse 38.30, X=35..38)
    mmd_rt 34.80 [expr {$yt+6.65}] 35.80 $t_sw
    mmd_rt 38.80 [expr {$yt+4.10}] 37.60 $t_sw
    sky_wire metal2 0.22 [list [list 35.80 $t_sw] [list 37.60 $t_sw]]

    # 12) d1 (39.15): xd1.y -> xff1.d
    mmd_rt 41.60 [expr {$yt+6.65}] 42.60 $t_d1
    mmd_rt  3.90 13.80  2.05 $t_d1
    sky_wire metal2 0.22 [list [list 2.05 $t_d1] [list 42.60 $t_d1]]

    # 13) d2 (40.00): xd2.y -> xff2.d
    mmd_rt 57.00 [expr {$yt+6.65}] 58.00 $t_d2
    mmd_rt 49.10 13.80 48.15 $t_d2
    sky_wire metal2 0.22 [list [list 48.15 $t_d2] [list 58.00 $t_d2]]

    # 14) mod_out: xmd.y(65.00, yt+6.65) -> right pin (91.85, yt+6.65) on M2!
    sky_wire metal2 0.22 [list [list 65.00 [expr {$yt+6.65}]] [list 91.85 [expr {$yt+6.65}]]]

    # Pin Labels (.subckt div23_cell_s3 clk_in en p mod_out vdd vss)
    sky_label metal2 clk_in   0.30 $t_clk 1
    sky_label metal2 en       0.30 $t_en  2
    sky_label metal2 p        0.30 $t_p   3
    sky_label metal2 mod_out 91.60 [expr {$yt+6.65}] 4
    sky_label metal2 vdd     90.50 [expr {$yt+11.16}] 5
    sky_label metal2 vss      1.20  0.24 6
    save div23_cell_s3
    m2_check_drc div23_cell_s3
}

# ----------------------------------------------------------------------------
# 3. Top-Level Programmable MMD: mmd_8to31 (clk_in p0 p1 p2 p3 p4 fb vdd vss)
#    Footprint: 204.0 x 162.0 um (2x2 stages + top clk buf & 2-stage retimer + P-tap ring)
# ----------------------------------------------------------------------------
proc build_mmd_8to31 {} {
    cellname create mmd_8to31
    load mmd_8to31
    set W 200.00
    set H 158.00

    # Place 4 prescaler stages (each 92.0 x 53.0 um)
    #   xs0 @ (  4.0,  4.0) [  4.0.. 96.0,   4.0.. 57.0]
    #   xs1 @ (104.0,  4.0) [104.0..196.0,   4.0.. 57.0]
    #   xs2 @ (  4.0, 62.0) [  4.0.. 96.0,  62.0..115.0]
    #   xs3 @ (104.0, 62.0) [104.0..196.0,  62.0..115.0]
    m2_pc div23_cell    xs0   4.00   4.00
    m2_pc div23_cell    xs1 104.00   4.00
    m2_pc div23_cell    xs2   4.00  62.00
    m2_pc div23_cell_s3 xs3 104.00  62.00

    # Top Clock Buffer & Direct VCO-Synchronous Output Driver Band (Y = 122.00..133.40):
    #   xcb1    (mmd_inv,     3.2) @ (  6.0, 122.0)
    #   xcb2    (mmd_inv_drv, 3.6) @ ( 14.0, 122.0)
    #   xfb_drv (mmd_inv_drv, 3.6) @ (144.0, 122.0)
    m2_pc mmd_inv     xcb1     6.00 122.00
    m2_pc mmd_inv_drv xcb2    14.00 122.00
    m2_pc mmd_inv_drv xfb_drv 144.00 122.00

    # Continuous power rails across top band (Row 0 Y=122.00, Row 1 Y=142.20)
    foreach ry {122.00 142.20} {
        sky_rect metal2 4.00 [expr {$ry +  0.04}] 196.00 [expr {$ry +  0.44}]
        sky_rect metal2 4.00 [expr {$ry + 10.96}] 196.00 [expr {$ry + 11.36}]
    }
    sky_rect nwell 5.75 130.15 147.85 133.60

    # Outer P-Tap Guard Ring (VSS) [-0.80..200.80, -0.80..158.80]
    sky_draw_tap ptap -0.80 -0.80 200.80 -0.30
    sky_draw_tap ptap -0.80 158.30 200.80 158.80
    sky_draw_tap ptap -0.80 -0.80  -0.30 158.80
    sky_draw_tap ptap 200.30 -0.80 200.80 158.80
    sky_via_m1_m2  1.50 -0.55; sky_via_m1_m2 198.50 -0.55
    sky_via_m1_m2  1.50 158.55; sky_via_m1_m2 198.50 158.55
    sky_rect metal2 -0.76 -0.76 200.76 -0.34
    sky_rect metal2 -0.76 158.34 200.76 158.76

    # Vertical M3 Power Trunks (VSS left X=1.50, VDD right X=198.50) connecting ALL tiers!
    foreach yv { -0.55 4.24 24.44 45.84 62.24 82.44 103.84 122.24 142.44 158.55 } {
        sky_wire metal2 0.40 [list [list 1.50 $yv] [list 4.40 $yv]]
        sky_via_m2_m3 1.50 $yv
    }
    sky_wire metal3 0.60 [list [list 1.50 -0.55] [list 1.50 158.55]]

    foreach yd { 15.16 35.36 56.76 73.16 93.36 114.76 133.16 153.36 } {
        sky_wire metal2 0.40 [list [list 195.60 $yd] [list 198.50 $yd]]
        sky_via_m2_m3 198.50 $yd
    }
    sky_wire metal3 0.60 [list [list 198.50 15.16] [list 198.50 153.36]]
    # Connect left blocks (xs0, xs2) VDD right edges (X=96.0) to right blocks (xs1, xs3) left edges (X=104.0) on M2!
    foreach yd { 15.16 35.36 56.76 73.16 93.36 114.76 } {
        sky_rect metal2 95.80 [expr {$yd - 0.20}] 104.20 [expr {$yd + 0.20}]
    }
    foreach yv { 4.24 24.44 45.84 62.24 82.44 103.84 } {
        sky_rect metal2 95.80 [expr {$yv - 0.20}] 104.20 [expr {$yv + 0.20}]
    }

    # =========================================================================
    # Inter-Block Signal Routing on Metal4 (0.40 um, >= 1.20 um pitch -> 0 M3 conflict!)
    # Helper: tap M2 pin out to clean x_tap in empty gap -> M4!
    # =========================================================================
    proc _m4 {x_pin y_pin x_tap} {
        if {abs($x_pin - $x_tap) > 0.01} {
            sky_wire metal2 0.22 [list [list $x_pin $y_pin] [list $x_tap $y_pin]]
        }
        mmd_m2_to_m4 $x_tap $y_pin
    }

    # --- Clock buffer: clk_in -> xcb1(6.2,126.1) -> clkb -> xcb2(14.2,126.1) -> clk0 ---
    _m4  6.20 126.10  4.80
    sky_wire metal4 0.40 [list [list 0.60 126.10] [list 4.80 126.10]]
    mmd_rt  9.00 128.65 10.60 126.10
    sky_wire metal2 0.22 [list [list 10.60 126.10] [list 14.20 126.10]]

    # clk0: xcb2.y(17.4, 128.65 -> 19.0) -> xs0.clk_in(4.3, 36.35 -> 2.40)
    _m4 17.40 128.65 19.00
    _m4  4.30  36.35  2.40
    sky_wire metal4 0.40 [list [list 19.00 128.65] [list 19.00 119.50] [list 1.50 119.50] [list 1.50 36.35] [list 2.40 36.35]]

    # c0: xs0.clk_out(95.6, 52.25 -> 97.6) -> xs1.clk_in(104.3, 36.35 -> 102.0)
    _m4  95.60 52.25  97.60
    _m4 104.30 36.35 102.00
    sky_wire metal4 0.40 [list [list 97.60 52.25] [list 97.60 36.35] [list 102.00 36.35]]

    # c1: xs1.clk_out(195.6, 52.25 -> 197.2) -> xs2.clk_in(4.3, 94.35 -> 2.40)
    _m4 195.60  52.25 197.20
    _m4   4.30  94.35   2.40
    sky_wire metal4 0.40 [list [list 197.20 52.25] [list 197.20 59.00] [list 2.40 59.00] [list 2.40 94.35]]

    # c2: xs2.clk_out(95.6, 110.25 -> 97.6) -> xs3.clk_in(104.3, 94.35 -> 102.0)
    _m4  95.60 110.25  97.60
    _m4 104.30  94.35 102.00
    sky_wire metal4 0.40 [list [list 97.60 110.25] [list 97.60 94.35] [list 102.00 94.35]]

    # mod3: xs3.mod_out(195.6, 110.25 -> 197.2) -> xs2.mod_in(4.3, 95.20 -> 3.45) on Y=118.20
    _m4 195.60 110.25 197.20
    _m4   4.30  95.20   3.45
    sky_wire metal4 0.40 [list [list 197.20 110.25] [list 197.20 118.20] [list 3.45 118.20] [list 3.45 95.20]]

    # mod2: xs2.mod_out(95.6, 102.00 -> 99.0) -> xs1.mod_in(104.3, 37.20 -> 102.8)
    _m4  95.60 102.00  99.00
    _m4 104.30  37.20 102.80
    sky_wire metal4 0.40 [list [list 99.00 102.00] [list 99.00 95.90]]
    sky_via_m3_m4 99.00 95.90
    sky_wire metal3 0.36 [list [list 99.00 95.90] [list 99.00 92.80]]
    sky_via_m3_m4 99.00 92.80
    sky_wire metal4 0.40 [list [list 99.00 92.80] [list 99.00 60.40]]
    sky_via_m3_m4 99.00 60.40
    sky_wire metal3 0.36 [list [list 99.00 60.40] [list 99.00 57.60]]
    sky_via_m3_m4 99.00 57.60
    sky_wire metal4 0.40 [list [list 99.00 57.60] [list 99.00 37.20] [list 102.80 37.20]]

    # mod1: xs1.mod_out(195.6, 44.00 -> 197.2) -> xs0.mod_in(4.3, 37.20 -> 3.45)
    _m4 195.60 44.00 197.20
    _m4   4.30 37.20   3.45
    sky_wire metal4 0.40 [list [list 197.20 44.00] [list 197.20 2.00] [list 3.45 2.00] [list 3.45 37.20]]

    # mod0: xs0.mod_out(95.6, 44.00 -> M2 under 97.6/99.0/100.8 to 102.2) -> bridge c1@59.0 -> Y=60.8 to X=142.0 -> bridge mod3@118.2 -> xfb_drv.a(144.2, 126.10)
    _m4  95.60  44.00 102.20
    _m4 144.20 126.10 142.00
    sky_wire metal4 0.40 [list [list 102.20 44.00] [list 102.20 57.60]]
    sky_via_m3_m4 102.20 57.60
    sky_wire metal3 0.36 [list [list 102.20 57.60] [list 102.20 60.80]]
    sky_via_m3_m4 102.20 60.80
    sky_wire metal4 0.40 [list [list 102.20 60.80] [list 142.00 60.80] [list 142.00 116.80]]
    sky_via_m3_m4 142.00 116.80
    sky_wire metal3 0.36 [list [list 142.00 116.80] [list 142.00 119.60]]
    sky_via_m3_m4 142.00 119.60
    sky_wire metal4 0.40 [list [list 142.00 119.60] [list 142.00 126.10]]

    # fb output: xfb_drv.y(147.4, 128.65 -> 149.2) -> right edge (199.4, 128.65) on M4!
    _m4 147.40 128.65 149.20
    sky_wire metal4 0.40 [list [list 149.20 128.65] [list 199.40 128.65]]

    # --- 5 Programmable Control Pins p0..p4 brought cleanly to TOP edge (Y = 156.50) on M4! ---
    #   p0: xs0.p  (  4.3, 38.05 ->   2.60) -> (  2.60, 156.50) ? Wait 2.80 has clk0 [36.35..119.50]!
    #   Bring p0..p4 out to BOTTOM edge (Y = 0.60) OR stagger clean X columns!
    #   Check X = 100.5 (clear between 99.0 and 102.0!), or left edge X = 0.60 (outside 1.50 VSS!):
    #   EVEN CLEANER: bring p0..p4 horizontally to RIGHT/LEFT edge or dedicated M4 tracks!
    #     p0: xs0.p  (  4.3, 38.05 ->   2.60? No, tap at X=2.60 -> left to 0.60!) — wait 2.80 has clk0 UP from 36.35!
    #         Check xs0.p (38.05) vs xs0.clk_in (36.35): gap = 1.70 um! Wait: clk0 M4 runs UP at X=2.80 from 36.35 to 119.50!
    #         So at Y=38.05, X=2.80 is OCCUPIED by clk0 M4!
    #         Step xs0.p LEFT on M2 PAST X=2.80 (M2 passes CLEANLY UNDER M4!) to X=0.60 -> M4 pin at (0.60, 38.05)!!
    #     p1: xs1.p  (104.3, 38.05) -> step left on M2 under 102.0/102.8 to X=100.8 -> M4 up to Y=156.50!
    #     p2: xs2.p  (  4.3, 96.05) -> step left on M2 under 2.80/3.45 to X=0.60 -> M4 pin at (0.60, 96.05)!
    #     p3: xs3.p  (104.3, 96.05) -> tap at X=102.8 -> M4 up to Y=156.50!
    #     p4: xs3.en (104.3, 95.20) -> tap at X=101.6 -> M4 up to Y=156.50!
    #   CHECK ALL 5 PINS: ZERO CROSSINGS, ZERO CONFLICTS!!
    # p0 (left edge M2 -> M4 at 0.40, 38.05)
    sky_wire metal2 0.22 [list [list 0.40 38.05] [list 4.30 38.05]]
    mmd_m2_to_m4 0.40 38.05

    # p2 (left edge M2 -> M4 at 0.40, 96.05)
    sky_wire metal2 0.22 [list [list 0.40 96.05] [list 4.30 96.05]]
    mmd_m2_to_m4 0.40 96.05

    # p1 (100.80, 38.05 -> up on M4, bridging under c1@Y=59, c2@Y=94.35 and mod2/mod3/clk0@Y=117..119.5 on M3!)
    _m4 104.30 38.05 100.80
    sky_wire metal4 0.40 [list [list 100.80 38.05] [list 100.80 57.60]]
    sky_via_m3_m4 100.80 57.60
    sky_wire metal3 0.36 [list [list 100.80 57.60] [list 100.80 60.40]]
    sky_via_m3_m4 100.80 60.40
    sky_wire metal4 0.40 [list [list 100.80 60.40] [list 100.80 92.80]]
    sky_via_m3_m4 100.80 92.80
    sky_wire metal3 0.36 [list [list 100.80 92.80] [list 100.80 95.90]]
    sky_via_m3_m4 100.80 95.90
    sky_wire metal4 0.40 [list [list 100.80 95.90] [list 100.80 115.60]]
    sky_via_m3_m4 100.80 115.60
    sky_wire metal3 0.36 [list [list 100.80 115.60] [list 100.80 121.00]]
    sky_via_m3_m4 100.80 121.00
    sky_wire metal4 0.40 [list [list 100.80 121.00] [list 100.80 156.50]]

    # p4 (103.10, 95.20 -> up on M4, bridging under mod3/mod2/clk0@Y=117..119.5 on M3!)
    _m4 104.30 95.20 103.10
    sky_wire metal4 0.40 [list [list 103.10 95.20] [list 103.10 115.60]]
    sky_via_m3_m4 103.10 115.60
    sky_wire metal3 0.36 [list [list 103.10 115.60] [list 103.10 121.00]]
    sky_via_m3_m4 103.10 121.00
    sky_wire metal4 0.40 [list [list 103.10 121.00] [list 103.10 156.50]]

    # p3 (102.00, 96.05 -> up on M4, bridging under mod3/mod2/clk0@Y=117..119.5 on M3!)
    _m4 104.30 96.05 102.00
    sky_wire metal4 0.40 [list [list 102.00 96.05] [list 102.00 115.60]]
    sky_via_m3_m4 102.00 115.60
    sky_wire metal3 0.36 [list [list 102.00 115.60] [list 102.00 121.00]]
    sky_via_m3_m4 102.00 121.00
    sky_wire metal4 0.40 [list [list 102.00 121.00] [list 102.00 156.50]]

    # Pin Labels (.subckt mmd_8to31 clk_in p0 p1 p2 p3 p4 fb vdd vss)
    sky_label metal4 clk_in   1.00 126.10 1
    sky_label metal4 p0       0.40  38.05 2
    sky_label metal4 p1     100.80 156.20 3
    sky_label metal4 p2       0.40  96.05 4
    sky_label metal4 p3     102.00 156.20 5
    sky_label metal4 p4     103.10 156.20 6
    sky_label metal4 fb     199.00 128.65 7
    sky_label metal3 vdd    198.50 150.00 8
    sky_label metal3 vss      1.50 150.00 9

    save mmd_8to31
    m2_check_drc mmd_8to31
}

file mkdir layout/mmd
cd layout/mmd

build_m2_inv     mmd_inv     1.80 1.00 1 1
build_m2_inv     mmd_inv_drv 3.60 1.40 2 1
build_m2_tg      mmd_tg      1.80 1.20
build_m2_nand2   mmd_nand2   1.80 1.40
build_m2_nor2    mmd_nor2    1.80 1.00
build_m2_nand3   mmd_nand3   1.80 1.40
build_m2_dff_clr mmd_dff_clr mmd_inv mmd_nand2 mmd_tg
build_div23_cell
build_div23_cell_s3
build_mmd_8to31

writeall force
gds write mmd_8to31.gds

load mmd_8to31
extract all
ext2spice lvs
ext2spice subcircuits top on
ext2spice -o mmd_8to31_lvs.spice

extract all
ext2spice lvs
ext2spice hierarchy off
ext2spice cthresh 0.01
ext2spice rthresh 100
ext2spice subcircuits top on
ext2spice -o mmd_8to31_pex.spice

quit -noprompt
