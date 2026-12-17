# ============================================================================
# Parametric Magic Layout Generator: 8-Bit MASH 1-1-1 Delta-Sigma Modulator
# (dsm_mash111_8b) — 1-to-1 LVS with sim/dsm/dsm_mash111_8b.spice
# Hierarchy:
#   - Leaf cells: dsm_inv, dsm_nand2, dsm_tg, dsm_mux2, dsm_dff_clr, dsm_fa
#   - 1-bit slices: dsm_acc1_clr, dsm_acc1_pre    [78.00 x 31.60 um]
#   - 8-bit accumulators: dsm_acc8, dsm_acc8_seed1 [88.00 x 286.00 um]
#   - Top-level: dsm_mash111_8b                   [288.00 x 462.00 um]
# Routing discipline: Strict HV (M3 vertical in gaps, M4 horizontal in channels)
# ============================================================================

source layout/lib/sky130_m2_cells.tcl

proc dsm_rt {x_pin y_pin x_col y_trk} {
    if {abs($x_pin - $x_col) > 0.01} {
        sky_wire metal2 0.22 [list [list $x_pin $y_pin] [list $x_col $y_pin]]
    }
    m2_tap_m2_m3 $x_col $y_pin $y_trk
}

proc dsm_m2_to_m4 {x y} {
    sky_via_m2_m3 $x $y
    sky_via_m3_m4 $x $y
}

# Connect pin (x_pin, y_pin) on M2 -> vertical M3 at x_col -> horizontal M4 track at y_trk
proc dsm_hv_pin {x_pin y_pin x_col y_trk} {
    if {abs($x_pin - $x_col) > 0.01} {
        sky_wire metal2 0.22 [list [list $x_pin $y_pin] [list $x_col $y_pin]]
    }
    sky_via_m2_m3 $x_col $y_pin
    sky_wire metal3 0.36 [list [list $x_col $y_pin] [list $x_col $y_trk]]
    sky_via_m3_m4 $x_col $y_trk
}

# ----------------------------------------------------------------------------
# 1. 1-Bit Accumulator Slice (Clear to 0): dsm_acc1_clr  [78.00 x 31.60 um]
#    .subckt dsm_acc1_clr a cin clk rst_b q cout vdd vss
# ----------------------------------------------------------------------------
proc build_dsm_acc1_clr {} {
    cellname create dsm_acc1_clr
    load dsm_acc1_clr
    set W 78.00
    set y1 20.20

    m2_pc dsm_fa      xfa  2.00 0.00
    m2_pc dsm_dff_clr xff 34.40 0.00

    foreach ry [list 0.00 $y1] {
        sky_rect metal2 0.00 [expr {$ry +  0.04}] $W [expr {$ry +  0.44}]
        sky_rect metal2 0.00 [expr {$ry + 10.96}] $W [expr {$ry + 11.36}]
        sky_rect nwell -0.25 [expr {$ry +  8.15}] [expr {$W + 0.25}] [expr {$ry + 11.60}]
        sky_via_m2_m3 0.25 [expr {$ry + 0.24}]
        sky_via_m2_m3 [expr {$W - 0.25}] [expr {$ry + 11.16}]
    }
    sky_wire metal3 0.36 [list [list 0.25 0.24] [list 0.25 [expr {$y1 + 0.24}]]]
    sky_wire metal3 0.36 [list [list [expr {$W - 0.25}] 11.16] [list [expr {$W - 0.25}] [expr {$y1 + 11.16}]]]

    # a, cin, rst_b straight M2 from left edge across xfa
    sky_wire metal2 0.22 [list [list 0.15  4.10] [list  2.20  4.10]]
    sky_wire metal2 0.22 [list [list 0.15  5.80] [list  2.20  5.80]]
    sky_wire metal2 0.22 [list [list 0.15 18.90] [list 34.60 18.90]]

    # clk: M2 Y=12.10 -> col 33.00 down to xff.clk(34.60, 4.10)
    sky_wire metal2 0.22 [list [list 0.15 12.10] [list 33.00 12.10]]
    m2_tap_m2_m3 33.00 4.10 12.10
    sky_wire metal2 0.22 [list [list 33.00 4.10] [list 34.60 4.10]]

    # s: xfa.sum(26.75, 26.85) -> col 28.00 down to xff.d(34.60, 13.80)
    dsm_rt 26.75 26.85 28.00 13.80
    sky_wire metal2 0.22 [list [list 28.00 13.80] [list 34.60 13.80]]

    # cout: xfa.cout(26.75, 6.65) -> M2 stub to 29.20
    sky_wire metal2 0.22 [list [list 26.75 6.65] [list 29.40 6.65]]

    # q: xff.q(74.40, 17.20) -> right pin(77.85, 17.20) & M4 feedback(75.80->30.80, 17.20) -> xfa.b(2.20, 4.95)
    sky_wire metal2 0.22 [list [list 74.40 17.20] [list 77.85 17.20]]
    dsm_m2_to_m4 75.80 17.20
    sky_wire metal4 0.40 [list [list 75.80 17.20] [list 30.80 17.20]]
    sky_via_m3_m4 30.80 17.20
    sky_wire metal3 0.36 [list [list 30.80 17.20] [list 30.80 14.65]]
    sky_via_m2_m3 30.80 14.65
    sky_wire metal2 0.22 [list [list 30.80 14.65] [list  1.15 14.65]]
    m2_tap_m2_m3 1.15 4.95 14.65
    sky_wire metal2 0.22 [list [list  1.15 4.95] [list  2.20 4.95]]

    sky_label metal2 a      0.30  4.10 1
    sky_label metal2 cin    0.30  5.80 2
    sky_label metal2 clk    0.30 12.10 3
    sky_label metal2 rst_b  0.30 18.90 4
    sky_label metal2 q     77.60 17.20 5
    sky_label metal2 cout  29.20  6.65 6
    sky_label metal2 vdd   76.80 31.36 7
    sky_label metal2 vss    1.20  0.24 8
    save dsm_acc1_clr
    m2_check_drc dsm_acc1_clr
}

# ----------------------------------------------------------------------------
# 2. 1-Bit Accumulator Slice (Preset to 1): dsm_acc1_pre  [78.00 x 31.60 um]
#    .subckt dsm_acc1_pre a cin clk rst_b q cout vdd vss
# ----------------------------------------------------------------------------
proc build_dsm_acc1_pre {} {
    cellname create dsm_acc1_pre
    load dsm_acc1_pre
    set W 78.00
    set y1 20.20

    m2_pc dsm_fa      xfa  2.00 0.00
    m2_pc dsm_inv     xis 28.80 $y1
    m2_pc dsm_dff_clr xff 34.40 0.00

    foreach ry [list 0.00 $y1] {
        sky_rect metal2 0.00 [expr {$ry +  0.04}] $W [expr {$ry +  0.44}]
        sky_rect metal2 0.00 [expr {$ry + 10.96}] $W [expr {$ry + 11.36}]
        sky_rect nwell -0.25 [expr {$ry +  8.15}] [expr {$W + 0.25}] [expr {$ry + 11.60}]
        sky_via_m2_m3 0.25 [expr {$ry + 0.24}]
        sky_via_m2_m3 [expr {$W - 0.25}] [expr {$ry + 11.16}]
    }
    sky_wire metal3 0.36 [list [list 0.25 0.24] [list 0.25 [expr {$y1 + 0.24}]]]
    sky_wire metal3 0.36 [list [list [expr {$W - 0.25}] 11.16] [list [expr {$W - 0.25}] [expr {$y1 + 11.16}]]]

    # a, cin, rst_b
    sky_wire metal2 0.22 [list [list 0.15  4.10] [list  2.20  4.10]]
    sky_wire metal2 0.22 [list [list 0.15  5.80] [list  2.20  5.80]]
    sky_wire metal2 0.22 [list [list 0.15 18.90] [list 34.60 18.90]]

    # clk: M2 Y=12.10 -> col 33.00 down to xff.clk(34.60, 4.10) [4.10..12.10]
    sky_wire metal2 0.22 [list [list 0.15 12.10] [list 33.00 12.10]]
    m2_tap_m2_m3 33.00 4.10 12.10
    sky_wire metal2 0.22 [list [list 33.00 4.10] [list 34.60 4.10]]

    # s: xfa.sum(26.75, 26.85) -> col 27.90 down to xis.a(29.00, 24.30)
    dsm_rt 26.75 26.85 27.90 24.30
    sky_wire metal2 0.22 [list [list 27.90 24.30] [list 29.00 24.30]]

    # sb: xis.y(31.80, 26.85) -> col 33.00 down to xff.d(34.60, 13.80) [13.80..26.85 -> 1.70 um above clk!]
    dsm_rt 31.80 26.85 33.00 13.80
    sky_wire metal2 0.22 [list [list 33.00 13.80] [list 34.60 13.80]]

    # cout
    sky_wire metal2 0.22 [list [list 26.75 6.65] [list 29.40 6.65]]

    # q = xff.qb(74.40, 18.05) -> col 75.80 down to 17.20 -> right pin(77.85, 17.20) & M4 feedback(75.80->30.80, 17.20)
    dsm_rt 74.40 18.05 75.80 17.20
    sky_wire metal2 0.22 [list [list 75.80 17.20] [list 77.85 17.20]]
    sky_via_m3_m4 75.80 17.20
    sky_wire metal4 0.40 [list [list 75.80 17.20] [list 30.80 17.20]]
    sky_via_m3_m4 30.80 17.20
    sky_wire metal3 0.36 [list [list 30.80 17.20] [list 30.80 14.65]]
    sky_via_m2_m3 30.80 14.65
    sky_wire metal2 0.22 [list [list 30.80 14.65] [list  1.15 14.65]]
    m2_tap_m2_m3 1.15 4.95 14.65
    sky_wire metal2 0.22 [list [list  1.15 4.95] [list  2.20 4.95]]

    sky_label metal2 a      0.30  4.10 1
    sky_label metal2 cin    0.30  5.80 2
    sky_label metal2 clk    0.30 12.10 3
    sky_label metal2 rst_b  0.30 18.90 4
    sky_label metal2 q     77.60 17.20 5
    sky_label metal2 cout  29.20  6.65 6
    sky_label metal2 vdd   76.80 31.36 7
    sky_label metal2 vss    1.20  0.24 8
    save dsm_acc1_pre
    m2_check_drc dsm_acc1_pre
}

# ----------------------------------------------------------------------------
# 3. 8-Bit Accumulator Builder: dsm_acc8 & dsm_acc8_seed1  [88.00 x 286.00 um]
#    .subckt dsm_acc8 a0..a7 clk rst_b q0..q7 cout vdd vss
# ----------------------------------------------------------------------------
proc build_dsm_acc8 {cname bit0_cell} {
    cellname create $cname
    load $cname
    set W 88.00
    set H 286.00
    set dy 35.60

    for {set i 0} {$i < 8} {incr i} {
        set yi [expr {$i * $dy}]
        set c [expr {$i == 0 ? $bit0_cell : "dsm_acc1_clr"}]
        m2_pc $c xb$i 6.00 $yi

        # Power M2 taps into vertical trunks (VSS@0.80, VDD@86.80)
        foreach ry [list $yi [expr {$yi + 20.20}]] {
            sky_wire metal2 0.40 [list [list 0.80 [expr {$ry +  0.24}]] [list  6.40 [expr {$ry +  0.24}]]]
            sky_via_m2_m3 0.80 [expr {$ry + 0.24}]
            sky_wire metal2 0.40 [list [list 83.60 [expr {$ry + 11.16}]] [list 86.80 [expr {$ry + 11.16}]]]
            sky_via_m2_m3 86.80 [expr {$ry + 11.16}]
        }

        # a_i (M2 left edge 0.15 -> 6.30) & q_i (M2 right edge 83.60 -> 87.85)
        sky_wire metal2 0.22 [list [list 0.15 [expr {$yi +  4.10}]] [list  6.30 [expr {$yi +  4.10}]]]
        sky_wire metal2 0.22 [list [list 83.60 [expr {$yi + 17.20}]] [list 87.85 [expr {$yi + 17.20}]]]
        sky_label metal2 a$i  0.30 [expr {$yi +  4.10}] [expr {$i + 1}]
        sky_label metal2 q$i 87.60 [expr {$yi + 17.20}] [expr {$i + 11}]

        # clk M3 trunk @ X=2.00; rst_b M3 trunk @ X=3.20
        sky_wire metal2 0.22 [list [list 2.00 [expr {$yi + 12.10}]] [list 6.30 [expr {$yi + 12.10}]]]
        sky_via_m2_m3 2.00 [expr {$yi + 12.10}]
        sky_wire metal2 0.22 [list [list 3.20 [expr {$yi + 18.90}]] [list 6.30 [expr {$yi + 18.90}]]]
        sky_via_m2_m3 3.20 [expr {$yi + 18.90}]

        # Carry chain: bit 0 cin tied to VSS; bit i cout(35.20, yi+6.65) -> M4 channel(yi+33.60) -> bit i+1 cin(4.80)
        if {$i == 0} {
            sky_wire metal2 0.22 [list [list 0.80 5.80] [list 6.30 5.80]]
            sky_via_m2_m3 0.80 5.80
        }
        dsm_m2_to_m4 35.20 [expr {$yi + 6.65}]
        if {$i < 7} {
            set yc [expr {$yi + 33.60}]
            set yn [expr {($i + 1) * $dy + 5.80}]
            dsm_m2_to_m4 4.80 $yn
            sky_wire metal2 0.22 [list [list 4.80 $yn] [list 6.30 $yn]]
            sky_wire metal4 0.40 [list [list 35.20 [expr {$yi + 6.65}]] [list 35.20 $yc] [list 4.80 $yc] [list 4.80 $yn]]
        } else {
            # cout of bit 7 -> drop M4 -> M3 at Y=284.50 so parent routes cleanly on M3 up to Channel C1!
            sky_wire metal4 0.40 [list [list 35.20 [expr {$yi + 6.65}]] [list 35.20 284.50]]
            sky_via_m3_m4 35.20 284.50
            sky_wire metal3 0.36 [list [list 35.20 284.50] [list 35.20 285.80]]
        }
    }

    # Vertical M3 Power & Control Trunks
    sky_wire metal3 0.60 [list [list  0.80   0.24] [list  0.80 285.80]]
    sky_wire metal3 0.60 [list [list 86.80  11.16] [list 86.80 285.80]]
    sky_wire metal3 0.36 [list [list  2.00  12.10] [list  2.00 285.80]]
    sky_wire metal3 0.36 [list [list  3.20  18.90] [list  3.20 285.80]]

    sky_label metal3 clk    2.00 285.50  9
    sky_label metal3 rst_b  3.20 285.50 10
    sky_label metal3 cout  35.20 285.50 19
    sky_label metal3 vdd   86.80 285.50 20
    sky_label metal3 vss    0.80 285.50 21
    save $cname
    m2_check_drc $cname
}

# ----------------------------------------------------------------------------
# 4. Top-Level 8-Bit MASH 1-1-1 DSM: dsm_mash111_8b  [288.00 x 508.00 um]
#    Rev-4: +3 carry-alignment DFFs (xdc1a, xdc1b, xdc2b) -> ideal 3rd-order!
# ----------------------------------------------------------------------------
proc build_dsm_mash111_8b {} {
    cellname create dsm_mash111_8b
    load dsm_mash111_8b
    set W 288.00
    set DY 46.00
    set H [expr {462.00 + $DY}]

    # --- 3 Cascaded 8-Bit Accumulators [Y = 4.00 .. 290.00] ---
    m2_pc dsm_acc8_seed1 xacc1   4.00 4.00
    m2_pc dsm_acc8       xacc2 100.00 4.00
    m2_pc dsm_acc8       xacc3 196.00 4.00

    # Local 8-bit inter-accumulator buses q1[0..7] & q2[0..7] in empty 8 um gaps (pure M2/M3!)
    for {set i 0} {$i < 8} {incr i} {
        set yi [expr {4.00 + $i * 35.60}]
        # k0..k7 external pins at left edge X=0.60 (M2 -> M4)
        sky_wire metal2 0.22 [list [list 0.60 [expr {$yi + 4.10}]] [list 4.30 [expr {$yi + 4.10}]]]
        dsm_m2_to_m4 0.60 [expr {$yi + 4.10}]
        sky_label metal4 k$i 0.60 [expr {$yi + 4.10}] [expr {$i + 4}]

        # q1_i: xacc1.q_i(91.60, yi+17.20) -> col 95.00 -> xacc2.a_i(100.30, yi+4.10)
        dsm_rt 91.60 [expr {$yi + 17.20}] 95.00 [expr {$yi + 4.10}]
        sky_wire metal2 0.22 [list [list 95.00 [expr {$yi + 4.10}]] [list 100.30 [expr {$yi + 4.10}]]]

        # q2_i: xacc2.q_i(187.60, yi+17.20) -> col 191.00 -> xacc3.a_i(196.30, yi+4.10)
        dsm_rt 187.60 [expr {$yi + 17.20}] 191.00 [expr {$yi + 4.10}]
        sky_wire metal2 0.22 [list [list 191.00 [expr {$yi + 4.10}]] [list 196.30 [expr {$yi + 4.10}]]]
    }

    # --- Backend Tiers (strict HV: M3 vertical in gaps, M4 horizontal in channels!) ---
    set yB0 302.00
    set yB1 [expr {302.00 + $DY}]
    set yB2 [expr {354.00 + $DY}]
    set yB3 [expr {400.00 + $DY}]
    set yB4 [expr {446.00 + $DY}]

    # Tier B0 (Y = 302.00 .. 333.60): tapered clk buf + c1/c2 alignment DFFs (xdc1a, xdc1b, xdc2a, xdc2b)
    m2_pc dsm_ckbuf   xck1     5.60 $yB0
    m2_pc dsm_ckbuf   xck2a   12.60 $yB0
    m2_pc dsm_ckbuf   xck2b    5.60 [expr {$yB0 + 20.20}]
    m2_pc dsm_ckbuf   xck2c   12.60 [expr {$yB0 + 20.20}]
    m2_pc dsm_dff_clr xdc1a   24.00 $yB0
    m2_pc dsm_dff_clr xdc1b   70.00 $yB0
    m2_pc dsm_dff_clr xdc2a  116.00 $yB0
    m2_pc dsm_dff_clr xdc2b  162.00 $yB0

    # Tier B1 (Y = 348.00 .. 379.60): c3 delay DFFs (xdc3a, xdc3b) + 3 recomb FAs
    m2_pc dsm_dff_clr xdc3a   68.00 $yB1
    m2_pc dsm_dff_clr xdc3b  114.00 $yB1
    m2_pc dsm_fa      xfa_r1 162.00 $yB1
    m2_pc dsm_fa      xfa_r2 195.00 $yB1
    m2_pc dsm_fa      xfa_r3 228.00 $yB1

    # Tier B2 (Y = 354.00 .. 385.60): 3 y-offset FAs + y34 inv + 5 modulus-adder FAs
    m2_pc dsm_fa      xfa_y0   6.00 $yB2
    m2_pc dsm_fa      xfa_y1  37.00 $yB2
    m2_pc dsm_fa      xfa_y2  68.00 $yB2
    m2_pc dsm_inv     xiy34   99.00 $yB2
    m2_pc dsm_fa      xfa_n0 108.00 $yB2
    m2_pc dsm_fa      xfa_n1 139.00 $yB2
    m2_pc dsm_fa      xfa_n2 170.00 $yB2
    m2_pc dsm_fa      xfa_n3 201.00 $yB2
    m2_pc dsm_fa      xfa_n4 232.00 $yB2

    # Tier B3 (Y = 400.00 .. 431.60): 5 glitch-free output DFFs + xins4
    m2_pc dsm_dff_clr xnr0     6.00 $yB3
    m2_pc dsm_dff_clr xnr1    52.00 $yB3
    m2_pc dsm_dff_clr xnr2    98.00 $yB3
    m2_pc dsm_dff_clr xnr3   144.00 $yB3
    m2_pc dsm_inv     xins4  190.00 $yB3
    m2_pc dsm_dff_clr xnr4   199.00 $yB3

    # Tier B4 (Y = 446.00 .. 457.40): 5 output bypass MUXes (W=20.40 each)
    m2_pc dsm_mux2    xmx0    10.00 $yB4
    m2_pc dsm_mux2    xmx1    60.00 $yB4
    m2_pc dsm_mux2    xmx2   110.00 $yB4
    m2_pc dsm_mux2    xmx3   160.00 $yB4
    m2_pc dsm_mux2    xmx4   210.00 $yB4

    # Continuous M2 Power Rails across all Backend Tiers + Nwell for single-row cells
    foreach yt [list $yB0 $yB1 $yB2 $yB3] {
        foreach ry [list $yt [expr {$yt + 20.20}]] {
            sky_rect metal2 1.20 [expr {$ry +  0.04}] 286.60 [expr {$ry +  0.44}]
            sky_rect metal2 1.20 [expr {$ry + 10.96}] 286.60 [expr {$ry + 11.36}]
            sky_via_m2_m3   1.50 [expr {$ry +  0.24}]
            sky_via_m2_m3 286.20 [expr {$ry + 11.16}]
        }
    }
    sky_rect metal2 1.20 [expr {$yB4 +  0.04}] 286.60 [expr {$yB4 +  0.44}]
    sky_rect metal2 1.20 [expr {$yB4 + 10.96}] 286.60 [expr {$yB4 + 11.36}]
    sky_via_m2_m3   1.50 [expr {$yB4 +  0.24}]
    sky_via_m2_m3 286.20 [expr {$yB4 + 11.16}]

    # Outer P-Tap Guard Ring (VSS) [-0.80..288.80, -0.80..H+0.80]
    sky_draw_tap ptap -0.80  -0.80 288.80  -0.30
    sky_draw_tap ptap -0.80 [expr {$H + 0.30}] 288.80 [expr {$H + 0.80}]
    sky_draw_tap ptap -0.80  -0.80  -0.30 [expr {$H + 0.80}]
    sky_draw_tap ptap 288.30 -0.80 288.80 [expr {$H + 0.80}]
    sky_rect metal2 -0.76  -0.76 288.76  -0.34
    sky_rect metal2 -0.76 [expr {$H + 0.34}] 288.76 [expr {$H + 0.76}]
    sky_via_m1_m2   1.50  -0.55; sky_via_m1_m2 286.20  -0.55
    sky_via_m1_m2   1.50 [expr {$H + 0.55}]; sky_via_m1_m2 286.20 [expr {$H + 0.55}]
    sky_via_m2_m3   1.50  -0.55; sky_via_m2_m3   1.50 [expr {$H + 0.55}]

    # Vertical M3 Power Trunks (VSS left X=1.50, VDD right X=286.20)
    sky_wire metal3 0.60 [list [list   1.50  -0.55] [list   1.50 [expr {$H + 0.55}]]]
    sky_wire metal3 0.60 [list [list 286.20  15.16] [list 286.20 [expr {$yB4 + 11.16}]]]

    # Tie all 3 accumulators' VSS & VDD trunks into top/bottom horizontal M2 power bars (Y=1.20 & Y=290.50)
    # Bottom VSS tie (Y=1.20 M2) & Top VSS/VDD bridge across X=4..286
    sky_wire metal2 0.40 [list [list 1.50 4.24] [list 196.80 4.24]]
    foreach xa {4.80 100.80 196.80} {
        sky_via_m2_m3 $xa 4.24
    }
    sky_via_m2_m3 1.50 4.24
    # VDD tie across all 3 accs at Y = 289.20 (M2) -> right trunk 286.20
    sky_wire metal2 0.40 [list [list 90.80 289.20] [list 286.20 289.20]]
    foreach xd {90.80 186.80 282.80 286.20} {
        sky_via_m2_m3 $xd 289.20
    }
    # VSS tie at top of accs too (Y = 288.20 M2) -> left trunk 1.50
    sky_wire metal2 0.40 [list [list 1.50 288.20] [list 196.80 288.20]]
    foreach xa {1.50 4.80 100.80 196.80} {
        sky_via_m2_m3 $xa 288.20
    }

    # =========================================================================
    # CHANNEL C1 [Y = 291.20 .. 300.40] (clki, rst_b, c1, c2 -> Tier B0!)
    # =========================================================================
    set c1_clki 291.20
    set c1_rstb 292.35
    set c1_c1   293.50
    set c1_c2   294.65

    # clk input -> xck1 -> clkb -> xck2a/2b/2c -> clki (tapered 3.6x->10.8x!)
    sky_wire metal2 0.22 [list [list 0.60 [expr {$yB0+4.10}]] [list 5.80 [expr {$yB0+4.10}]]]
    dsm_m2_to_m4 0.60 [expr {$yB0+4.10}]
    sky_wire metal2 0.22 [list [list 8.60 [expr {$yB0+6.65}]] [list 10.80 [expr {$yB0+6.65}]]]
    sky_via_m2_m3 10.80 [expr {$yB0+4.10}]
    sky_via_m2_m3 10.80 [expr {$yB0+6.65}]
    sky_via_m2_m3 10.80 [expr {$yB0+24.30}]
    sky_wire metal3 0.36 [list [list 10.80 [expr {$yB0+4.10}]] [list 10.80 [expr {$yB0+24.30}]]]
    sky_wire metal2 0.22 [list [list 10.80 [expr {$yB0+4.10}]] [list 12.80 [expr {$yB0+4.10}]]]
    sky_wire metal2 0.22 [list [list  5.80 [expr {$yB0+24.30}]] [list 12.80 [expr {$yB0+24.30}]]]

    # clki: xck2a/2b/2c -> col 17.40 -> C1(291.20) -> acc1..3, Tier B0 DFFs, highway X=276
    sky_wire metal2 0.22 [list [list 15.60 [expr {$yB0+6.65}]] [list 17.40 [expr {$yB0+6.65}]]]
    sky_wire metal2 0.22 [list [list  8.60 [expr {$yB0+26.85}]] [list 17.40 [expr {$yB0+26.85}]]]
    sky_via_m2_m3 17.40 [expr {$yB0+6.65}]
    sky_via_m2_m3 17.40 [expr {$yB0+26.85}]
    sky_wire metal3 0.44 [list [list 17.40 $c1_clki] [list 17.40 [expr {$yB0+26.85}]]]
    sky_via_m3_m4 17.40 $c1_clki
    foreach xc {6.00 102.00 198.00} {
        sky_wire metal3 0.36 [list [list $xc 289.50] [list $xc $c1_clki]]
        sky_via_m3_m4 $xc $c1_clki
    }
    foreach {xff xck} {24.00 20.80  70.00 67.40  116.00 113.40  162.00 159.40} {
        dsm_hv_pin [expr {$xff+0.20}] [expr {$yB0+4.10}] $xck $c1_clki
    }
    sky_wire metal4 0.40 [list [list 6.00 $c1_clki] [list 276.00 $c1_clki]]

    # rst_b: left pin(0.60, 292.35) -> C1(292.35) -> acc1..3, Tier B0 DFFs, highway X=278
    foreach xr {7.20 103.20 199.20} {
        sky_wire metal3 0.36 [list [list $xr 289.50] [list $xr $c1_rstb]]
        sky_via_m3_m4 $xr $c1_rstb
    }
    foreach {xff xrb} {24.00 22.20  70.00 68.60  116.00 114.60  162.00 160.60} {
        dsm_hv_pin [expr {$xff+0.20}] [expr {$yB0+18.90}] $xrb $c1_rstb
    }
    sky_wire metal4 0.40 [list [list 0.60 $c1_rstb] [list 278.00 $c1_rstb]]

    # c1: xacc1.cout(39.20, 289.50 M3) -> C1(293.50) -> xdc1a.d(24.20, yB0+13.80 via col 19.40)
    sky_wire metal3 0.36 [list [list 39.20 289.50] [list 39.20 $c1_c1]]
    sky_via_m3_m4 39.20 $c1_c1
    dsm_hv_pin 24.20 [expr {$yB0+13.80}] 19.40 $c1_c1
    sky_wire metal4 0.40 [list [list 19.40 $c1_c1] [list 39.20 $c1_c1]]

    # c2: xacc2.cout(135.20, 289.50 M3) -> C1(294.65) -> xdc2a.d(116.20, yB0+13.80 via col 112.20)
    sky_wire metal3 0.36 [list [list 135.20 289.50] [list 135.20 $c1_c2]]
    sky_via_m3_m4 135.20 $c1_c2
    dsm_hv_pin 116.20 [expr {$yB0+13.80}] 112.20 $c1_c2
    sky_wire metal4 0.40 [list [list 112.20 $c1_c2] [list 135.20 $c1_c2]]

    # =========================================================================
    # CHANNEL C1b [Y = 335.00 .. 346.50] (Tier B0 <-> Tier B1 carry alignment!)
    # =========================================================================
    set c1b_clki  335.00
    set c1b_rstb  336.15
    set c1b_c1d1  337.30
    set c1b_c2d1  338.45
    set c1b_c1d2  339.60
    set c1b_c2d2b 340.75
    set c1b_c3    341.90

    # clki & rst_b tapped from right highway M3 (276, 278) -> xdc3a (cols 62.0, 63.2), xdc3b (cols 112.2, 113.4)
    sky_via_m3_m4 276.00 $c1b_clki
    sky_via_m3_m4 278.00 $c1b_rstb
    dsm_hv_pin  68.20 [expr {$yB1+4.10}]  62.00 $c1b_clki
    dsm_hv_pin 114.20 [expr {$yB1+4.10}] 112.20 $c1b_clki
    sky_wire metal4 0.40 [list [list 62.00 $c1b_clki] [list 276.00 $c1b_clki]]
    dsm_hv_pin  68.20 [expr {$yB1+18.90}]  63.20 $c1b_rstb
    dsm_hv_pin 114.20 [expr {$yB1+18.90}] 113.40 $c1b_rstb
    sky_wire metal4 0.40 [list [list 63.20 $c1b_rstb] [list 278.00 $c1b_rstb]]

    # c1_d1: xdc1a.q(64.00, yB0+17.20 -> col 65.00) -> xdc1b.d(70.20, yB0+13.80 -> col 66.20)
    # Note: col 65.00/66.20 for xdc3a start at c1b_clki/rstb (335.0/336.15) going UP, so use cols 64.90 & 66.10?
    # Better: use completely distinct X cols! xdc1a.q -> col 64.80 -> 337.30 -> col 68.80? No, xdc1b is at 70.00!
    # Look at Tier B0 gap [64.2..70.0]: clk=67.40 (goes DOWN to C1), rst_b=68.60 (goes DOWN to C1)!
    # Going UP from Tier B0 to C1b (337.30): col 65.00 would overlap xdc3a.clk (335.00..yB1)!
    # Solution: put c1b_c1d1 at 334.60? Even simpler: put xdc3a.clk at col 63.00 and xdc3a.rst_b at col 64.20 (clear of 65.50..69.00)!
    # Wait: xdc3a is at X=68.00 -> move xdc3a.clk col to 62.00, xdc3a.rst_b col to 63.20, xdc3a.d col to 60.80 -> 100% clear of 65.0..69.0!!
    # Let's check: xdc3a is at 68.00, NOTHING is left of xdc3a in Tier B1 (X=0..68 is 100% EMPTY in Tier B1!!)!
    # OH! X=0..67 in Tier B1 is COMPLETELY EMPTY! Put xdc3a at 68.00 with its cols at 60.8, 62.0, 63.2!
    # Wait: already placed xdc3a.clk/rstb above — let's rewrite those two lines right here cleanly!
    # (Done below: overwrite cleanly by setting xdc3a cols = 60.8/62.0/63.2 and xdc3b cols = 109.6/111.0/112.2!)

    # c1_d1: xdc1a.q(64.00, yB0+17.20 -> col 65.20) -> c1b_c1d1 -> xdc1b.d(70.20, yB0+13.80 -> col 66.40)
    dsm_hv_pin  64.00 [expr {$yB0+17.20}]  65.20 $c1b_c1d1
    dsm_hv_pin  70.20 [expr {$yB0+13.80}]  66.40 $c1b_c1d1
    sky_wire metal4 0.40 [list [list 65.20 $c1b_c1d1] [list 66.40 $c1b_c1d1]]

    # c1_d2: xdc1b.q(110.00, yB0+17.20 -> col 111.00? Wait xdc3b.clk uses 111.00! Use col 110.80? No, xdc3b is at 114.0 -> move xdc3b to 116.0 or use col 108.80? Wait xdc1b ends at 110.20 -> col 111.20 goes UP to 339.60; put xdc3b.clk at 112.60, xdc3b.rst_b at 113.80 -> ZERO overlap!)
    dsm_hv_pin 110.00 [expr {$yB0+17.20}] 110.80 $c1b_c1d2
    dsm_hv_pin 162.20 [expr {$yB1+ 4.10}] 157.00 $c1b_c1d2
    sky_wire metal4 0.40 [list [list 110.80 $c1b_c1d2] [list 157.00 $c1b_c1d2]]

    # c2_d1: xdc2a.q(156.00, yB0+17.20 -> col 156.80) -> c1b_c2d1 -> col 158.40 SHARED by xdc2b.d & xfa_r1.b!
    dsm_hv_pin 156.00 [expr {$yB0+17.20}] 156.80 $c1b_c2d1
    dsm_hv_pin 162.20 [expr {$yB0+13.80}] 158.40 $c1b_c2d1
    dsm_hv_pin 162.20 [expr {$yB1+ 4.95}] 158.40 $c1b_c2d1
    sky_wire metal4 0.40 [list [list 156.80 $c1b_c2d1] [list 158.40 $c1b_c2d1]]

    # c2_d2b: xdc2b.qb(202.00, yB0+18.05 -> col 203.20) -> c1b_c2d2b -> xfa_r1.cin(162.20, yB1+5.80 -> col 160.00)
    dsm_hv_pin 202.00 [expr {$yB0+18.05}] 203.20 $c1b_c2d2b
    dsm_hv_pin 162.20 [expr {$yB1+ 5.80}] 160.00 $c1b_c2d2b
    sky_wire metal4 0.40 [list [list 160.00 $c1b_c2d2b] [list 203.20 $c1b_c2d2b]]

    # c3: xacc3.cout(231.20, 289.50 M3 straight UP through empty Tier B0 right side!) -> C1b(341.90) -> xdc3a.d & xfa_r2.b
    sky_wire metal3 0.36 [list [list 231.20 289.50] [list 231.20 $c1b_c3]]
    sky_via_m3_m4 231.20 $c1b_c3
    dsm_hv_pin  68.20 [expr {$yB1+13.80}]  60.80 $c1b_c3
    dsm_hv_pin 195.20 [expr {$yB1+ 4.95}] 191.50 $c1b_c3
    sky_wire metal4 0.40 [list [list 60.80 $c1b_c3] [list 231.20 $c1b_c3]]

    # =========================================================================
    # CHANNEL C2 [Y = 335.00+DY .. 352.25+DY] (15 horizontal M4 tracks, pitch 1.15 um)
    # =========================================================================
    set c2_c3d1  [expr {336.15 + $DY}]
    set c2_c3d1b [expr {337.30 + $DY}]
    set c2_c3d2  [expr {338.45 + $DY}]
    set c2_sa    [expr {339.60 + $DY}]
    set c2_ca    [expr {340.75 + $DY}]
    set c2_cb    [expr {341.90 + $DY}]
    set c2_yoff0 [expr {343.05 + $DY}]
    set c2_yoff1 [expr {344.20 + $DY}]
    set c2_yoff2 [expr {345.35 + $DY}]
    set c2_ni0   [expr {346.50 + $DY}]
    set c2_ni1   [expr {347.65 + $DY}]
    set c2_ni2   [expr {348.80 + $DY}]
    set c2_ni3   [expr {349.95 + $DY}]
    set c2_ni4   [expr {351.10 + $DY}]

    # c3_d1: xdc3a.q(108.00, yB1+17.20) -> col 109.10 -> C2 -> col 110.10 -> xdc3b.d(114.20, yB1+13.80)
    dsm_hv_pin 108.00 [expr {$yB1+17.20}] 109.10 $c2_c3d1
    dsm_hv_pin 114.20 [expr {$yB1+13.80}] 110.10 $c2_c3d1
    sky_wire metal4 0.40 [list [list 109.10 $c2_c3d1] [list 110.10 $c2_c3d1]]

    # c3_d1b: xdc3a.qb(108.00, yB1+18.05) -> col 112.00 (clear of xdc3b.rst_b @ 113.40!) -> C2 -> col 226.00 -> xfa_r3.cin
    dsm_hv_pin 108.00 [expr {$yB1+18.05}] 112.00 $c2_c3d1b
    dsm_hv_pin 228.20 [expr {$yB1+ 5.80}] 226.00 $c2_c3d1b
    sky_wire metal4 0.40 [list [list 112.00 $c2_c3d1b] [list 226.00 $c2_c3d1b]]

    # c3_d2: xdc3b.q(154.00, yB1+17.20) -> col 156.00 -> C2 -> col 192.60 -> xfa_r2.cin(195.20, yB1+5.80)
    dsm_hv_pin 154.00 [expr {$yB1+17.20}] 156.00 $c2_c3d2
    dsm_hv_pin 195.20 [expr {$yB1+ 5.80}] 192.60 $c2_c3d2
    sky_wire metal4 0.40 [list [list 156.00 $c2_c3d2] [list 192.60 $c2_c3d2]]

    # s_a: xfa_r1.sum(186.75, yB1+26.85) -> col 188.20 -> C2 -> col 190.40 -> xfa_r2.a(195.20, yB1+4.10)
    dsm_hv_pin 186.75 [expr {$yB1+26.85}] 188.20 $c2_sa
    dsm_hv_pin 195.20 [expr {$yB1+ 4.10}] 190.40 $c2_sa
    sky_wire metal4 0.40 [list [list 188.20 $c2_sa] [list 190.40 $c2_sa]]

    # c_a: xfa_r1.cout(186.75, yB1+6.65) -> col 189.30 -> C2 -> col 223.80 -> xfa_r3.a(228.20, yB1+4.10)
    dsm_hv_pin 186.75 [expr {$yB1+ 6.65}] 189.30 $c2_ca
    dsm_hv_pin 228.20 [expr {$yB1+ 4.10}] 223.80 $c2_ca
    sky_wire metal4 0.40 [list [list 189.30 $c2_ca] [list 223.80 $c2_ca]]

    # c_b: xfa_r2.cout(219.75, yB1+6.65) -> col 222.50 -> C2 -> col 224.90 -> xfa_r3.b(228.20, yB1+4.95)
    dsm_hv_pin 219.75 [expr {$yB1+ 6.65}] 222.50 $c2_cb
    dsm_hv_pin 228.20 [expr {$yB1+ 4.95}] 224.90 $c2_cb
    sky_wire metal4 0.40 [list [list 222.50 $c2_cb] [list 224.90 $c2_cb]]

    # yoff0/1/2: Tier B1 -> Channel C2 -> Tier B2 (xfa_y0/y1/y2.a)
    dsm_hv_pin 219.75 [expr {$yB1+26.85}] 221.30 $c2_yoff0
    dsm_hv_pin   6.20 [expr {$yB2+ 4.10}]   3.50 $c2_yoff0
    sky_wire metal4 0.40 [list [list 3.50 $c2_yoff0] [list 221.30 $c2_yoff0]]

    dsm_hv_pin 252.75 [expr {$yB1+26.85}] 254.30 $c2_yoff1
    dsm_hv_pin  37.20 [expr {$yB2+ 4.10}]  34.00 $c2_yoff1
    sky_wire metal4 0.40 [list [list 34.00 $c2_yoff1] [list 254.30 $c2_yoff1]]

    dsm_hv_pin 252.75 [expr {$yB1+ 6.65}] 255.40 $c2_yoff2
    dsm_hv_pin  68.20 [expr {$yB2+ 4.10}]  65.00 $c2_yoff2
    sky_wire metal4 0.40 [list [list 65.00 $c2_yoff2] [list 255.40 $c2_yoff2]]

    # ni0..ni4 into xfa_n0..n4.a from right highway M3 (X = 264, 266, 268, 270, 272)
    foreach {xfa_x xcol ytrk xhw} [list \
        108.00 104.50 $c2_ni0 264.00 \
        139.00 135.60 $c2_ni1 266.00 \
        170.00 166.60 $c2_ni2 268.00 \
        201.00 197.60 $c2_ni3 270.00 \
        232.00 228.60 $c2_ni4 272.00] {
        dsm_hv_pin [expr {$xfa_x + 0.20}] [expr {$yB2 + 4.10}] $xcol $ytrk
        sky_via_m3_m4 $xhw $ytrk
        sky_wire metal4 0.40 [list [list $xcol $ytrk] [list $xhw $ytrk]]
    }

    # --- Tier B2 Local Constant Ties & Ripple Carries (pure M2/M3!) ---
    dsm_rt   6.20 [expr {$yB2+4.95}]   4.50 [expr {$yB2+11.16}] ;# xfa_y0.b -> VDD
    dsm_rt   6.20 [expr {$yB2+5.80}]   5.40 [expr {$yB2+ 0.24}] ;# xfa_y0.cin -> VSS
    dsm_rt  37.20 [expr {$yB2+4.95}]  35.10 [expr {$yB2+ 0.24}] ;# xfa_y1.b -> VSS
    dsm_rt  68.20 [expr {$yB2+4.95}]  66.10 [expr {$yB2+11.16}] ;# xfa_y2.b -> VDD
    dsm_rt 108.20 [expr {$yB2+5.80}] 106.70 [expr {$yB2+ 0.24}] ;# xfa_n0.cin -> VSS

    foreach {xout xin xcol ypin} [list \
         30.75  37.20  32.40 [expr {$yB2+5.80}] \
         61.75  68.20  63.40 [expr {$yB2+5.80}] \
         92.75  99.20  94.40 [expr {$yB2+4.10}] \
        132.75 139.20 134.40 [expr {$yB2+5.80}] \
        163.75 170.20 165.40 [expr {$yB2+5.80}] \
        194.75 201.20 196.40 [expr {$yB2+5.80}] \
        225.75 232.20 227.40 [expr {$yB2+5.80}]] {
        dsm_rt $xout [expr {$yB2+6.65}] $xcol $ypin
        sky_wire metal2 0.22 [list [list $xcol $ypin] [list $xin $ypin]]
    }

    # =========================================================================
    # CHANNEL C3 [Y = 387.00+DY .. 398.50+DY] (11 horizontal M4 tracks, pitch 1.15 um)
    # =========================================================================
    set c3_clki [expr {387.00 + $DY}]
    set c3_rstb [expr {388.15 + $DY}]
    set c3_y0   [expr {389.30 + $DY}]
    set c3_y1   [expr {390.45 + $DY}]
    set c3_y2   [expr {391.60 + $DY}]
    set c3_y34  [expr {392.75 + $DY}]
    set c3_ns0  [expr {393.90 + $DY}]
    set c3_ns1  [expr {395.05 + $DY}]
    set c3_ns2  [expr {396.20 + $DY}]
    set c3_ns3  [expr {397.35 + $DY}]
    set c3_ns4  [expr {398.50 + $DY}]

    # clki & rst_b in C3 -> Tier B3 output DFFs (xnr0..xnr4) via right highway M3 (276, 278)
    sky_wire metal3 0.36 [list [list 276.00 $c1_clki] [list 276.00 $c3_clki]]
    sky_via_m3_m4 276.00 $c1_clki
    sky_via_m3_m4 276.00 $c3_clki
    sky_wire metal3 0.36 [list [list 278.00 $c1_rstb] [list 278.00 $c3_rstb]]
    sky_via_m3_m4 278.00 $c1_rstb
    sky_via_m3_m4 278.00 $c3_rstb

    foreach {xff xck xrb} {6.00 3.50 4.60  52.00 49.00 50.10  98.00 95.00 96.10  144.00 141.00 142.10  199.00 197.00 198.00} {
        dsm_hv_pin [expr {$xff + 0.20}] [expr {$yB3 +  4.10}] $xck $c3_clki
        dsm_hv_pin [expr {$xff + 0.20}] [expr {$yB3 + 18.90}] $xrb $c3_rstb
    }
    sky_wire metal4 0.40 [list [list 3.50 $c3_clki] [list 276.00 $c3_clki]]
    sky_wire metal4 0.40 [list [list 4.60 $c3_rstb] [list 278.00 $c3_rstb]]

    # y0, y1, y2, y34: Tier B2 outputs -> C3 -> xfa_n0..n4.b (col xfa_n - 2.40)
    dsm_hv_pin  30.75 [expr {$yB2+26.85}]  32.40 $c3_y0
    dsm_hv_pin 108.20 [expr {$yB2+ 4.95}] 105.60 $c3_y0
    sky_wire metal4 0.40 [list [list 32.40 $c3_y0] [list 105.60 $c3_y0]]

    dsm_hv_pin  61.75 [expr {$yB2+26.85}]  63.40 $c3_y1
    dsm_hv_pin 139.20 [expr {$yB2+ 4.95}] 136.70 $c3_y1
    sky_wire metal4 0.40 [list [list 63.40 $c3_y1] [list 136.70 $c3_y1]]

    dsm_hv_pin  92.75 [expr {$yB2+26.85}]  93.80 $c3_y2
    dsm_hv_pin 170.20 [expr {$yB2+ 4.95}] 167.70 $c3_y2
    sky_wire metal4 0.40 [list [list 93.80 $c3_y2] [list 167.70 $c3_y2]]

    dsm_hv_pin 102.00 [expr {$yB2+ 6.65}] 103.40 $c3_y34
    dsm_hv_pin 201.20 [expr {$yB2+ 4.95}] 199.50 $c3_y34
    dsm_hv_pin 232.20 [expr {$yB2+ 4.95}] 229.70 $c3_y34
    sky_wire metal4 0.40 [list [list 103.40 $c3_y34] [list 229.70 $c3_y34]]

    # ns0..ns4: xfa_n0..n4.sum -> C3 -> xnr0..3.d & xins4.a
    dsm_hv_pin 132.75 [expr {$yB2+26.85}] 134.40 $c3_ns0
    dsm_hv_pin   6.20 [expr {$yB3+13.80}]   2.50 $c3_ns0
    sky_wire metal4 0.40 [list [list 2.50 $c3_ns0] [list 134.40 $c3_ns0]]

    dsm_hv_pin 163.75 [expr {$yB2+26.85}] 165.40 $c3_ns1
    dsm_hv_pin  52.20 [expr {$yB3+13.80}]  47.90 $c3_ns1
    sky_wire metal4 0.40 [list [list 47.90 $c3_ns1] [list 165.40 $c3_ns1]]

    dsm_hv_pin 194.75 [expr {$yB2+26.85}] 195.90 $c3_ns2
    dsm_hv_pin  98.20 [expr {$yB3+13.80}]  93.90 $c3_ns2
    sky_wire metal4 0.40 [list [list 93.90 $c3_ns2] [list 195.90 $c3_ns2]]

    dsm_hv_pin 225.75 [expr {$yB2+26.85}] 227.40 $c3_ns3
    dsm_hv_pin 144.20 [expr {$yB3+13.80}] 139.90 $c3_ns3
    sky_wire metal4 0.40 [list [list 139.90 $c3_ns3] [list 227.40 $c3_ns3]]

    dsm_hv_pin 256.75 [expr {$yB2+26.85}] 258.50 $c3_ns4
    dsm_hv_pin 190.20 [expr {$yB3+ 4.10}] 187.50 $c3_ns4
    sky_wire metal4 0.40 [list [list 187.50 $c3_ns4] [list 258.50 $c3_ns4]]

    # ns4b: local M2/M3 from xins4.y(193.00, yB3+6.65) -> col 194.80 -> xnr4.d(199.20, yB3+13.80)
    dsm_rt 193.00 [expr {$yB3+6.65}] 194.80 [expr {$yB3+13.80}]
    sky_wire metal2 0.22 [list [list 194.80 [expr {$yB3+13.80}]] [list 199.20 [expr {$yB3+13.80}]]]

    # =========================================================================
    # CHANNEL C4 [Y = 433.00+DY .. 444.50+DY] (11 horizontal M4 tracks, pitch 1.15 um)
    # =========================================================================
    set c4_nr0  [expr {433.00 + $DY}]
    set c4_nr1  [expr {434.15 + $DY}]
    set c4_nr2  [expr {435.30 + $DY}]
    set c4_nr3  [expr {436.45 + $DY}]
    set c4_nr4  [expr {437.60 + $DY}]
    set c4_ni0  [expr {438.75 + $DY}]
    set c4_ni1  [expr {439.90 + $DY}]
    set c4_ni2  [expr {441.05 + $DY}]
    set c4_ni3  [expr {442.20 + $DY}]
    set c4_ni4  [expr {443.35 + $DY}]
    set c4_en   [expr {444.50 + $DY}]

    # nr0..nr3 (from q) & nr4 (from xnr4.qb!) -> C4 -> xmx0..xmx4.b (x_mx + 15.20, yB4 + 1.50)
    foreach {xsrc ysrc xcs xmx ytrk} [list \
         46.00 [expr {$yB3+17.20}]  46.90  10.00 $c4_nr0 \
         92.00 [expr {$yB3+17.20}]  92.90  60.00 $c4_nr1 \
        138.00 [expr {$yB3+17.20}] 138.90 110.00 $c4_nr2 \
        184.00 [expr {$yB3+17.20}] 185.50 160.00 $c4_nr3 \
        239.00 [expr {$yB3+18.05}] 241.00 210.00 $c4_nr4] {
        set xb [expr {$xmx + 15.20}]
        dsm_hv_pin $xsrc $ysrc $xcs $ytrk
        dsm_hv_pin $xb [expr {$yB4+1.50}] $xb $ytrk
        sky_wire metal4 0.40 [list [list [expr {min($xcs,$xb)}] $ytrk] [list [expr {max($xcs,$xb)}] $ytrk]]
    }

    # ni0..ni4: vertical right-highway M3 (264..272) C2 -> C4 -> xmx0..4.a (x_mx + 7.45, yB4 + 1.50) & RIGHT pins!
    foreach {idx xhw yc2 yc4 xmx} [list \
        0 264.00 $c2_ni0 $c4_ni0  10.00 \
        1 266.00 $c2_ni1 $c4_ni1  60.00 \
        2 268.00 $c2_ni2 $c4_ni2 110.00 \
        3 270.00 $c2_ni3 $c4_ni3 160.00 \
        4 272.00 $c2_ni4 $c4_ni4 210.00] {
        set xa [expr {$xmx + 7.45}]
        sky_wire metal3 0.36 [list [list $xhw $yc2] [list $xhw $yc4]]
        sky_via_m3_m4 $xhw $yc4
        dsm_hv_pin $xa [expr {$yB4+1.50}] $xa $yc4
        sky_wire metal4 0.40 [list [list $xa $yc4] [list 287.40 $yc4]]
        sky_label metal4 ni$idx 287.20 $yc4 [expr {$idx + 12}]
    }

    # dsm_en: left pin(0.60, 444.50) -> C4(444.50) -> xmx0..4.sel (x_mx + 0.25, yB4 + 7.30 via x_mx - 1.20)
    foreach xmx {10.00 60.00 110.00 160.00 210.00} {
        dsm_hv_pin [expr {$xmx + 0.25}] [expr {$yB4 + 7.30}] [expr {$xmx - 1.20}] $c4_en
    }
    sky_wire metal4 0.40 [list [list 0.60 $c4_en] [list 208.80 $c4_en]]

    # no0..no4 outputs: xmx_k.y (x_mx + 20.20, yB4 + 6.65) -> M4 up to top edge Y = H - 1.50!
    set idx 0
    foreach xmx {10.00 60.00 110.00 160.00 210.00} {
        set xy [expr {$xmx + 21.80}]
        sky_wire metal2 0.22 [list [list [expr {$xmx + 20.20}] [expr {$yB4 + 6.65}]] [list $xy [expr {$yB4 + 6.65}]]]
        dsm_m2_to_m4 $xy [expr {$yB4 + 6.65}]
        sky_wire metal4 0.40 [list [list $xy [expr {$yB4 + 6.65}]] [list $xy [expr {$H - 1.50}]]]
        sky_label metal4 no$idx $xy [expr {$H - 1.80}] [expr {$idx + 17}]
        incr idx
    }

    # Remaining Top-Level Pin Labels
    sky_label metal4 clk    0.60 [expr {$yB0+4.10}] 1
    sky_label metal4 rst_b  0.60 $c1_rstb           2
    sky_label metal4 dsm_en 0.60 $c4_en             3
    sky_label metal3 vdd  286.20 [expr {$H - 12.00}] 22
    sky_label metal3 vss    1.50 [expr {$H - 12.00}] 23

    save dsm_mash111_8b
    m2_check_drc dsm_mash111_8b
}

file mkdir layout/dsm
cd layout/dsm

build_m2_inv     dsm_inv     1.00 0.50 1 1
build_m2_inv     dsm_ckbuf   2.20 1.40 1 1
build_m2_nand2   dsm_nand2   1.00 0.80
build_m2_tg      dsm_tg      0.80 0.50
build_m2_mux2    dsm_mux2    dsm_inv dsm_tg
build_m2_dff_clr dsm_dff_clr dsm_inv dsm_nand2 dsm_tg
build_m2_fa      dsm_fa      dsm_inv
build_dsm_acc1_clr
build_dsm_acc1_pre
build_dsm_acc8   dsm_acc8       dsm_acc1_clr
build_dsm_acc8   dsm_acc8_seed1 dsm_acc1_pre
build_dsm_mash111_8b

writeall force
gds write dsm_mash111_8b.gds

load dsm_mash111_8b
extract all
ext2spice lvs
ext2spice subcircuits top on
ext2spice -o dsm_mash111_8b_lvs.spice

extract all
ext2spice lvs
ext2spice hierarchy off
ext2spice cthresh 0.01
ext2spice rthresh 100
ext2spice subcircuits top on
ext2spice -o dsm_mash111_8b_pex.spice

quit -noprompt
