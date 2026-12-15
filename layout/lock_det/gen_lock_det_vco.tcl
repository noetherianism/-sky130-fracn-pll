# ============================================================================
# Parametric Magic Layout Generator: VCO-Clocked PVT-Tracking Lock Detector
# (lock_det_vco) — 1-to-1 LVS with sim/pll_fracn/lock_det_vco.spice
# Hierarchy:
#   - ld_inv, ld_nand2, ld_nor2, ld_tg, ld_dff_clr (all from sky130_m2_cells.tcl)
#   - 3x4 DFF tiers: xsr0..3 (Y=4), xsr4..7 (Y=48), xw0..3 (Y=92) + 6 gates (Y=136)
#   - Footprint: 192.0 x 150.0 um with outer P-tap guard ring
# ============================================================================

source layout/lib/sky130_m2_cells.tcl

proc ld_rt {x_pin y_pin x_col y_trk} {
    if {abs($x_pin - $x_col) > 0.01} {
        sky_wire metal2 0.22 [list [list $x_pin $y_pin] [list $x_col $y_pin]]
    }
    m2_tap_m2_m3 $x_col $y_pin $y_trk
}

proc ld_hv {x_pin y_pin x_col y_trk} {
    if {abs($x_pin - $x_col) > 0.01} {
        sky_wire metal2 0.22 [list [list $x_pin $y_pin] [list $x_col $y_pin]]
    }
    sky_via_m2_m3 $x_col $y_pin
    sky_wire metal3 0.36 [list [list $x_col $y_pin] [list $x_col $y_trk]]
    sky_via_m3_m4 $x_col $y_trk
}

proc build_lock_det_vco {} {
    cellname create lock_det_vco
    load lock_det_vco
    set W  192.00
    set H  150.00
    set y0   4.00
    set y1  48.00
    set y2  92.00
    set yT 136.00

    # Tier 0 (xsr0..3: ref lock counter stages 0..3)
    m2_pc ld_dff_clr xsr0   6.00 $y0
    m2_pc ld_dff_clr xsr1  52.00 $y0
    m2_pc ld_dff_clr xsr2  98.00 $y0
    m2_pc ld_dff_clr xsr3 144.00 $y0

    # Tier 1 (xsr4..7: ref lock counter stages 4..7 -> locked)
    m2_pc ld_dff_clr xsr4   6.00 $y1
    m2_pc ld_dff_clr xsr5  52.00 $y1
    m2_pc ld_dff_clr xsr6  98.00 $y1
    m2_pc ld_dff_clr xsr7 144.00 $y1

    # Tier 2 (xw0..3: VCO-clocked 4-stage phase window counter -> err_b = w3b)
    m2_pc ld_dff_clr xw0    6.00 $y2
    m2_pc ld_dff_clr xw1   52.00 $y2
    m2_pc ld_dff_clr xw2   98.00 $y2
    m2_pc ld_dff_clr xw3  144.00 $y2

    # Top combinational row (6 standard gates, spaced >= 3.6 um apart)
    m2_pc ld_nor2  xnor_p  12.00 $yT
    m2_pc ld_inv   xinv_p  22.00 $yT
    m2_pc ld_nand2 xcl1    50.00 $yT
    m2_pc ld_inv   xcl2    60.00 $yT
    m2_pc ld_nand2 xgh    120.00 $yT
    m2_pc ld_inv   xghb   130.00 $yT

    # Continuous power rails across all 3 DFF tiers (each has sub-rows at +0.00 & +20.20) + top row
    foreach ry [list $y0 [expr {$y0+20.20}] $y1 [expr {$y1+20.20}] $y2 [expr {$y2+20.20}] $yT] {
        sky_rect metal2 1.20 [expr {$ry +  0.04}] 190.60 [expr {$ry +  0.44}]
        sky_rect metal2 1.20 [expr {$ry + 10.96}] 190.60 [expr {$ry + 11.36}]
        sky_via_m2_m3   1.50 [expr {$ry +  0.24}]
        sky_via_m2_m3 190.20 [expr {$ry + 11.16}]
    }
    sky_rect nwell 11.75 [expr {$yT + 8.15}] 134.00 [expr {$yT + 11.60}]

    # Outer P-Tap Guard Ring (VSS)
    sky_draw_tap ptap -0.80 -0.80 192.80 -0.30
    sky_draw_tap ptap -0.80 [expr {$H+0.30}] 192.80 [expr {$H+0.80}]
    sky_draw_tap ptap -0.80 -0.80 -0.30 [expr {$H+0.80}]
    sky_draw_tap ptap 192.30 -0.80 192.80 [expr {$H+0.80}]
    sky_rect metal2 -0.76 -0.76 192.76 -0.34
    sky_rect metal2 -0.76 [expr {$H+0.34}] 192.76 [expr {$H+0.76}]
    sky_via_m1_m2 1.50 -0.55; sky_via_m1_m2 190.20 -0.55
    sky_via_m1_m2 1.50 [expr {$H+0.55}]; sky_via_m1_m2 190.20 [expr {$H+0.55}]
    sky_via_m2_m3 1.50 -0.55; sky_via_m2_m3 1.50 [expr {$H+0.55}]

    # Vertical M3 Power Trunks (VSS left X=1.50, VDD right X=190.20)
    sky_wire metal3 0.60 [list [list   1.50 -0.55] [list   1.50 [expr {$H+0.55}]]]
    sky_wire metal3 0.60 [list [list 190.20 [expr {$y0+11.16}]] [list 190.20 [expr {$yT+11.16}]]]

    # Tie xsr0.d (6.20, y0+13.80) and xw0.d (6.20, y2+13.80) to local VDD rail (+11.16)
    ld_rt 6.20 [expr {$y0+13.80}] 4.80 [expr {$y0+11.16}]
    ld_rt 6.20 [expr {$y2+13.80}] 4.80 [expr {$y2+11.16}]

    # Serial shift links inside each tier (pure M2/M3 in 5.8 um gaps!)
    foreach yt [list $y0 $y1 $y2] {
        foreach {xq xd xcol} {46.00 52.20 47.40  92.00 98.20 93.40  138.00 144.20 139.40} {
            ld_rt $xq [expr {$yt+17.20}] $xcol [expr {$yt+13.80}]
            sky_wire metal2 0.22 [list [list $xcol [expr {$yt+13.80}]] [list $xd [expr {$yt+13.80}]]]
        }
    }

    # Local top-row combinational links (pure M2/M3 in 4.4 um gaps!)
    # xnor_p.y (17.40, yT+6.65) -> xinv_p.a (22.20, yT+4.10)
    ld_rt 17.40 [expr {$yT+6.65}] 19.60 [expr {$yT+4.10}]
    sky_wire metal2 0.22 [list [list 19.60 [expr {$yT+4.10}]] [list 22.20 [expr {$yT+4.10}]]]
    # xcl1.y (55.40, yT+6.65) -> xcl2.a (60.20, yT+4.10)
    ld_rt 55.40 [expr {$yT+6.65}] 57.60 [expr {$yT+4.10}]
    sky_wire metal2 0.22 [list [list 57.60 [expr {$yT+4.10}]] [list 60.20 [expr {$yT+4.10}]]]
    # xgh.y (125.40, yT+6.65) -> xghb.a (130.20, yT+4.10)
    ld_rt 125.40 [expr {$yT+6.65}] 127.60 [expr {$yT+4.10}]
    sky_wire metal2 0.22 [list [list 127.60 [expr {$yT+4.10}]] [list 130.20 [expr {$yT+4.10}]]]

    # =========================================================================
    # CHANNEL 0 [Y = 37.00 .. 45.05] (between Tier 0 and Tier 1)
    # =========================================================================
    set t_ref    37.00
    set t_clrb   38.20
    set t_s3     39.40

    # ref -> xsr0..3.clk (y0+4.10) & xsr4..7.clk (y1+4.10) & left pin
    foreach {xff xcol} {6.00 2.80  52.00 48.80  98.00 94.80  144.00 140.80} {
        ld_hv [expr {$xff+0.20}] [expr {$y0+4.10}] $xcol $t_ref
        ld_hv [expr {$xff+0.20}] [expr {$y1+4.10}] $xcol $t_ref
    }
    sky_wire metal4 0.40 [list [list 0.60 $t_ref] [list 140.80 $t_ref]]

    # cnt_clrb -> xsr0..3.clr_b (y0+18.90) & xsr4..7.clr_b (y1+18.90) & up col 65.50 to xcl2.y!
    foreach {xff xcol} {6.00 3.90  52.00 50.00  98.00 96.00  144.00 142.00} {
        ld_hv [expr {$xff+0.20}] [expr {$y0+18.90}] $xcol $t_clrb
        ld_hv [expr {$xff+0.20}] [expr {$y1+18.90}] $xcol $t_clrb
    }
    sky_wire metal4 0.40 [list [list 3.90 $t_clrb] [list 142.00 $t_clrb]]

    # s3: xsr3.q (184.00, y0+17.20) -> col 185.60 -> t_s3 -> col 4.90 -> xsr4.d (6.20, y1+13.80)
    ld_hv 184.00 [expr {$y0+17.20}] 185.60 $t_s3
    ld_hv   6.20 [expr {$y1+13.80}]   4.90 $t_s3
    sky_wire metal4 0.40 [list [list 4.90 $t_s3] [list 185.60 $t_s3]]

    # =========================================================================
    # CHANNEL 2 [Y = 125.20 .. 134.80] (between Tier 2 and Top Logic Row)
    # =========================================================================
    set t_clkv   125.20
    set t_perr   126.35
    set t_up     127.50
    set t_dn     128.65
    set t_rstb   129.80
    set t_errb   130.95
    set t_auto   132.10
    set t_lock   133.25
    set t_ghi    134.40
    # Put gear_hib on Channel 1 [Y=82..88] or above top row Y=148.50! Let's use Channel 1 [Y=82..88]!
    set t_ghib    84.00
    set t_lk_mid  85.20

    # clk_vco -> xw0..3.clk (y2+4.10) & left pin
    foreach {xff xcol} {6.00 2.80  52.00 48.80  98.00 94.80  144.00 140.80} {
        ld_hv [expr {$xff+0.20}] [expr {$y2+4.10}] $xcol $t_clkv
    }
    sky_wire metal4 0.40 [list [list 0.60 $t_clkv] [list 140.80 $t_clkv]]

    # p_err: xinv_p.y (25.00, yT+6.65) -> col 27.00 -> t_perr -> xw0..3.clr_b (y2+18.90)
    ld_hv 25.00 [expr {$yT+6.65}] 27.00 $t_perr
    foreach {xff xcol} {6.00 3.90  52.00 50.00  98.00 96.00  144.00 142.00} {
        ld_hv [expr {$xff+0.20}] [expr {$y2+18.90}] $xcol $t_perr
    }
    sky_wire metal4 0.40 [list [list 3.90 $t_perr] [list 142.00 $t_perr]]

    # up: left pin -> xnor_p.a (12.20, yT+4.10)
    ld_hv 12.20 [expr {$yT+4.10}] 10.20 $t_up
    sky_wire metal4 0.40 [list [list 0.60 $t_up] [list 10.20 $t_up]]

    # dn: left pin -> xnor_p.b (12.20, yT+4.95)
    ld_hv 12.20 [expr {$yT+4.95}] 9.00 $t_dn
    sky_wire metal4 0.40 [list [list 0.60 $t_dn] [list 9.00 $t_dn]]

    # rst_b: left pin -> xcl1.a (50.20, yT+4.10)
    ld_hv 50.20 [expr {$yT+4.10}] 48.00 $t_rstb
    sky_wire metal4 0.40 [list [list 0.60 $t_rstb] [list 48.00 $t_rstb]]

    # err_b: xw3.qb (184.00, y2+18.05) -> col 185.80 -> t_errb -> xcl1.b (50.20, yT+4.95)
    ld_hv 184.00 [expr {$y2+18.05}] 185.80 $t_errb
    ld_hv  50.20 [expr {$yT+4.95}]   46.80 $t_errb
    sky_wire metal4 0.40 [list [list 46.80 $t_errb] [list 185.80 $t_errb]]

    # cnt_clrb vertical link from xcl2.y (63.00, yT+6.65) -> col 187.40 (right clear gutter!) down to t_clrb!
    # Wait: use col 187.40 (completely empty from y=38 to y=144!) on M3, via to M4 t_clrb(38.20) & M4 t_cnt_top(134.40? No use y=148.50!)
    # Even simpler: run col 187.40 from y=38.20 to y=148.40 on M3!
    # Wait: at y=148.40 (above top row!), run M4 from col 65.00 (xcl2.y) to col 187.40!
    set t_clrb_top 148.40
    ld_hv 63.00 [expr {$yT+6.65}] 65.00 $t_clrb_top
    sky_wire metal4 0.40 [list [list 65.00 $t_clrb_top] [list 187.40 $t_clrb_top]]
    sky_via_m3_m4 187.40 $t_clrb_top
    sky_wire metal3 0.36 [list [list 187.40 $t_clrb] [list 187.40 $t_clrb_top]]
    sky_via_m3_m4 187.40 $t_clrb
    sky_wire metal4 0.40 [list [list 142.00 $t_clrb] [list 187.40 $t_clrb]]

    # gear_auto: left pin -> xgh.a (120.20, yT+4.10)
    ld_hv 120.20 [expr {$yT+4.10}] 118.20 $t_auto
    sky_wire metal4 0.40 [list [list 0.60 $t_auto] [list 118.20 $t_auto]]

    # locked: xsr7.q (184.00, y1+17.20) -> col 185.60 up to t_lock (133.25) -> xgh.b (120.20, yT+4.95) & right pin!
    # Check col 185.60: xsr3.q used 185.60 ONLY from y=21.2..39.4; xw3.qb used 185.80 from y=110.05..130.95!
    # So use col 188.60 (1.20 um clear of 187.40!) for locked from y1+17.20(65.20) up to t_lock(133.25)!
    ld_hv 184.00 [expr {$y1+17.20}] 188.60 $t_lock
    ld_hv 120.20 [expr {$yT+4.95}]  117.00 $t_lock
    sky_wire metal4 0.40 [list [list 117.00 $t_lock] [list 191.40 $t_lock]]

    # gear_hi: xgh.y (125.40, yT+6.65) -> col 127.60 already M2/M3 at yT+4.10 -> tap col 128.40 up to t_ghi(134.40) -> right pin!
    ld_hv 127.60 [expr {$yT+4.10}] 128.60 $t_ghi
    sky_wire metal4 0.40 [list [list 128.60 $t_ghi] [list 191.40 $t_ghi]]

    # gear_hib: xghb.y (133.00, yT+6.65) -> col 135.00 up to y=148.40? Wait: t_clrb_top ends at 187.40; put gear_hib at y=147.20!
    set t_ghib_top 147.20
    ld_hv 133.00 [expr {$yT+6.65}] 135.00 $t_ghib_top
    sky_wire metal4 0.40 [list [list 135.00 $t_ghib_top] [list 191.40 $t_ghib_top]]

    # Pin Labels (.subckt lock_det_vco up dn clk_vco ref rst_b gear_auto gear_hi gear_hib locked vdd vss)
    sky_label metal4 up         0.60 $t_up       1
    sky_label metal4 dn         0.60 $t_dn       2
    sky_label metal4 clk_vco    0.60 $t_clkv     3
    sky_label metal4 ref        0.60 $t_ref      4
    sky_label metal4 rst_b      0.60 $t_rstb     5
    sky_label metal4 gear_auto  0.60 $t_auto     6
    sky_label metal4 gear_hi  191.20 $t_ghi      7
    sky_label metal4 gear_hib 191.20 $t_ghib_top 8
    sky_label metal4 locked   191.20 $t_lock     9
    sky_label metal3 vdd      190.20 80.00      10
    sky_label metal3 vss        1.50 80.00      11

    save lock_det_vco
    m2_check_drc lock_det_vco
}

file mkdir layout/lock_det
cd layout/lock_det

build_m2_inv     ld_inv     1.00 0.50 1 1
build_m2_nand2   ld_nand2   1.00 0.80
build_m2_nor2    ld_nor2    1.60 0.60
build_m2_tg      ld_tg      0.80 0.50
build_m2_dff_clr ld_dff_clr ld_inv ld_nand2 ld_tg
build_lock_det_vco

writeall force
gds write lock_det_vco.gds

load lock_det_vco
extract all
ext2spice lvs
ext2spice subcircuits top on
ext2spice -o lock_det_vco_lvs.spice

extract all
ext2spice lvs
ext2spice hierarchy off
ext2spice cthresh 0.01
ext2spice rthresh 100
ext2spice subcircuits top on
ext2spice -o lock_det_vco_pex.spice

quit -noprompt
