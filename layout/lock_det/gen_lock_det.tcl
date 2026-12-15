# ============================================================================
# Parametric Magic Layout Generator: DSM-Aware Lock Detector (lock_det)
# 1-to-1 LVS with sim/pll_fracn/lock_det.spice
# Hierarchy:
#   - ld_inv, ld_dly (L=1.10 um), ld_nand2, ld_tg, ld_dff_clr, ld_delay5n
#   - lock_det [192.0 x 66.0 um] with P-tap guard ring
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

# Rev-2 Long-channel delay inverter: Wp=0.50, Wn=0.50, L=1.45 um  [W = 4.60 x H = 11.40 um]
# Gives t_win ~ 7.85 ns (sch) / ~8.3 ns (PEX) TT -> zero MASH 1-1-1 false unlock!
proc build_ld_dly {} {
    cellname create ld_dly
    load ld_dly
    set W 4.60
    m2_draw_rails $W

    set m_p [sky_draw_fet pfet 0.90 8.40 0.50 1.45 1 bot]
    set m_n [sky_draw_fet nfet 0.90 2.10 0.50 1.45 1 top]
    sky_wire metal1 0.26 [list [list [dict get $m_p sx] [dict get $m_p sy]] [list [dict get $m_p sx] 11.16]]
    sky_wire metal1 0.26 [list [list [dict get $m_n sx] [dict get $m_n sy]] [list [dict get $m_n sx]  0.24]]

    set y_a 4.10
    set y_y 6.65
    set gx [dict get $m_p gx]
    sky_wire metal2 0.22 [list [list 0.15 $y_a] [list $gx $y_a]]
    sky_via_m1_m2 $gx [dict get $m_n gy]
    sky_wire metal2 0.22 [list [list $gx [dict get $m_n gy]] [list $gx $y_a]]
    m2_drop_m3_m2 $gx [dict get $m_p gy] $y_a

    set x_on 0.45
    set x_op 4.00
    sky_wire metal1 0.24 [list [list [dict get $m_n dx] [dict get $m_n dy]] [list $x_on [dict get $m_n dy]]]
    sky_wire metal1 0.24 [list [list [dict get $m_p dx] [dict get $m_p dy]] [list $x_op [dict get $m_p dy]]]
    m2_drop_m3_m2 $x_on [dict get $m_n dy] $y_y
    m2_drop_m3_m2 $x_op [dict get $m_p dy] $y_y
    sky_wire metal2 0.22 [list [list $x_on $y_y] [list [expr {$W - 0.15}] $y_y]]

    sky_label metal2 a   0.20 $y_a 1
    sky_label metal2 y   [expr {$W - 0.20}] $y_y 2
    sky_label metal2 vdd 0.30 11.16 3
    sky_label metal2 vss 0.30  0.24 4
    save ld_dly
    m2_check_drc ld_dly
}

# 8-stage ~8.3 ns PEX delay chain (a y vdd vss)  [W = 48.00 x H = 11.40 um]
proc build_ld_delay5n {} {
    cellname create ld_delay5n
    load ld_delay5n
    set W 48.00
    for {set i 0} {$i < 8} {incr i} {
        set xi [expr {0.60 + $i * 5.80}]
        m2_pc ld_dly xd[expr {$i+1}] $xi 0.00
        if {$i < 7} {
            set xout [expr {$xi + 4.40}]
            set xcol [expr {$xi + 5.20}]
            set xin  [expr {$xi + 6.00}]
            ld_rt $xout 6.65 $xcol 4.10
            sky_wire metal2 0.22 [list [list $xcol 4.10] [list $xin 4.10]]
        }
    }
    sky_rect metal2 0.00  0.04 $W  0.44
    sky_rect metal2 0.00 10.96 $W 11.36
    sky_rect nwell -0.25  8.15 [expr {$W + 0.25}] 11.60
    sky_wire metal2 0.22 [list [list 0.15 4.10] [list 0.80 4.10]]
    sky_wire metal2 0.22 [list [list 45.60 6.65] [list 47.85 6.65]]
    sky_label metal2 a    0.30  4.10 1
    sky_label metal2 y   47.60  6.65 2
    sky_label metal2 vdd  1.00 11.16 3
    sky_label metal2 vss  1.00  0.24 4
    save ld_delay5n
    m2_check_drc ld_delay5n
}

# Top-level lock_det (up dn ref rst_b gear_auto gear_hi gear_hib locked vdd vss)  [192.0 x 68.0 um]
proc build_lock_det {} {
    cellname create lock_det
    load lock_det
    set W 192.00
    set H  68.00
    set yT 52.00

    # Bottom tier [Y = 4.0..35.6]: 4-bit shift-register lock counter
    m2_pc ld_dff_clr xsr0   6.00 4.00
    m2_pc ld_dff_clr xsr1  52.00 4.00
    m2_pc ld_dff_clr xsr2  98.00 4.00
    m2_pc ld_dff_clr xsr3 144.00 4.00

    # Top logic row [Y = 52.0..63.4]: 2x delay5n + 6x NAND2/INV + gear gates
    m2_pc ld_delay5n xdu   6.00 $yT
    m2_pc ld_delay5n xdd  58.00 $yT
    m2_pc ld_nand2   xeu 110.00 $yT
    m2_pc ld_nand2   xed 120.50 $yT
    m2_pc ld_nand2   xer 129.50 $yT
    m2_pc ld_inv     xeb 138.50 $yT
    m2_pc ld_nand2   xcl1 145.50 $yT
    m2_pc ld_inv     xcl2 154.50 $yT
    m2_pc ld_nand2   xgh  163.50 $yT
    m2_pc ld_inv     xghb 174.50 $yT

    # Continuous power rails across bottom tier & top row
    foreach ry [list 4.00 24.20 $yT] {
        sky_rect metal2 1.20 [expr {$ry +  0.04}] 190.60 [expr {$ry +  0.44}]
        sky_rect metal2 1.20 [expr {$ry + 10.96}] 190.60 [expr {$ry + 11.36}]
        sky_via_m2_m3   1.50 [expr {$ry +  0.24}]
        sky_via_m2_m3 190.20 [expr {$ry + 11.16}]
    }
    sky_rect nwell 5.75 [expr {$yT + 8.15}] 178.00 [expr {$yT + 11.60}]

    # Outer P-Tap Guard Ring (VSS)
    sky_draw_tap ptap -0.80 -0.80 192.80 -0.30
    sky_draw_tap ptap -0.80 68.30 192.80 68.80
    sky_draw_tap ptap -0.80 -0.80  -0.30 68.80
    sky_draw_tap ptap 192.30 -0.80 192.80 68.80
    sky_rect metal2 -0.76 -0.76 192.76 -0.34
    sky_rect metal2 -0.76 68.34 192.76 68.76
    sky_via_m1_m2   1.50 -0.55; sky_via_m1_m2 190.20 -0.55
    sky_via_m1_m2   1.50 68.55; sky_via_m1_m2 190.20 68.55
    sky_via_m2_m3   1.50 -0.55; sky_via_m2_m3   1.50 68.55

    # Vertical M3 Power Trunks (VSS left X=1.50, VDD right X=190.20)
    sky_wire metal3 0.60 [list [list   1.50 -0.55] [list   1.50 68.55]]
    sky_wire metal3 0.60 [list [list 190.20 15.16] [list 190.20 [expr {$yT + 11.16}]]]

    # Tie xsr0.d(6.20, 17.80) to VDD(15.16)
    ld_rt 6.20 17.80 4.80 15.16

    # Shift-register serial links (s0, s1, s2) in empty 5.8 um gaps (pure M2/M3!)
    foreach {xq xd xcol} {46.00 52.20 47.40  92.00 98.20 93.40  138.00 144.20 139.40} {
        ld_rt $xq 21.20 $xcol 17.80
        sky_wire metal2 0.22 [list [list $xcol 17.80] [list $xd 17.80]]
    }

    # Local top-row combinational links (pure M2/M3 in 3.4-3.8 um gaps!)
    ld_rt 125.90 [expr {$yT+6.65}] 127.70 [expr {$yT+4.95}]
    sky_wire metal2 0.22 [list [list 127.70 [expr {$yT+4.95}]] [list 129.70 [expr {$yT+4.95}]]]
    ld_rt 134.90 [expr {$yT+6.65}] 136.70 [expr {$yT+4.10}]
    sky_wire metal2 0.22 [list [list 136.70 [expr {$yT+4.10}]] [list 138.70 [expr {$yT+4.10}]]]
    ld_rt 141.50 [expr {$yT+6.65}] 143.30 [expr {$yT+4.95}]
    sky_wire metal2 0.22 [list [list 143.30 [expr {$yT+4.95}]] [list 145.70 [expr {$yT+4.95}]]]
    ld_rt 150.90 [expr {$yT+6.65}] 152.70 [expr {$yT+4.10}]
    sky_wire metal2 0.22 [list [list 152.70 [expr {$yT+4.10}]] [list 154.70 [expr {$yT+4.10}]]]
    ld_rt 168.90 [expr {$yT+6.65}] 171.50 [expr {$yT+4.10}]
    sky_wire metal2 0.22 [list [list 171.50 [expr {$yT+4.10}]] [list 174.70 [expr {$yT+4.10}]]]

    # =========================================================================
    # CHANNEL [Y = 37.00 .. 50.80] (12 horizontal M4 tracks, pitch 1.15 um)
    # =========================================================================
    set t_ref    37.00
    set t_clrb   38.15
    set t_up     39.30
    set t_dn     40.45
    set t_upd    41.60
    set t_dnd    42.75
    set t_eub    43.90
    set t_rstb   45.05
    set t_lock   46.20
    set t_auto   47.35
    set t_ghi    48.50
    set t_ghib   49.65

    # ref -> xsr0..3.clk & left pin
    foreach {xff xcol} {6.00 3.00  52.00 49.00  98.00 95.00  144.00 141.00} {
        ld_hv [expr {$xff+0.20}] 8.10 $xcol $t_ref
    }
    sky_wire metal4 0.40 [list [list 0.60 $t_ref] [list 141.00 $t_ref]]

    # cnt_clrb: xcl2.y(157.50, yT+6.65) -> col 159.00 -> C -> xsr0..3.clr_b
    ld_hv 157.50 [expr {$yT+6.65}] 159.00 $t_clrb
    foreach {xff xcol} {6.00 4.00  52.00 50.20  98.00 96.20  144.00 142.20} {
        ld_hv [expr {$xff+0.20}] 22.90 $xcol $t_clrb
    }
    sky_wire metal4 0.40 [list [list 4.00 $t_clrb] [list 159.00 $t_clrb]]

    # up: left pin -> xdu.a(6.30) & xeu.a(110.20)
    ld_hv   6.30 [expr {$yT+4.10}]   3.50 $t_up
    ld_hv 110.20 [expr {$yT+4.10}] 107.00 $t_up
    sky_wire metal4 0.40 [list [list 0.60 $t_up] [list 107.00 $t_up]]

    # dn: left pin -> xdd.a(58.30) & xed.a(120.70)
    ld_hv  58.30 [expr {$yT+4.10}]  56.20 $t_dn
    ld_hv 120.70 [expr {$yT+4.10}] 117.80 $t_dn
    sky_wire metal4 0.40 [list [list 0.60 $t_dn] [list 117.80 $t_dn]]

    # up_d: xdu.y(53.60) -> xeu.b(110.20)
    ld_hv  53.60 [expr {$yT+6.65}]  55.00 $t_upd
    ld_hv 110.20 [expr {$yT+4.95}] 108.20 $t_upd
    sky_wire metal4 0.40 [list [list 55.00 $t_upd] [list 108.20 $t_upd]]

    # dn_d: xdd.y(105.60) -> xed.b(120.70)
    ld_hv 105.60 [expr {$yT+6.65}] 106.00 $t_dnd
    ld_hv 120.70 [expr {$yT+4.95}] 119.00 $t_dnd
    sky_wire metal4 0.40 [list [list 106.00 $t_dnd] [list 119.00 $t_dnd]]

    # eu_b: xeu.y(115.40 -> col 116.50, 1.45 um clear of xeu internal M3!) -> xer.a(129.70)
    ld_hv 115.40 [expr {$yT+6.65}] 116.50 $t_eub
    ld_hv 129.70 [expr {$yT+4.10}] 128.70 $t_eub
    sky_wire metal4 0.40 [list [list 116.50 $t_eub] [list 128.70 $t_eub]]

    # rst_b: left pin -> xcl1.a(145.70)
    ld_hv 145.70 [expr {$yT+4.10}] 144.30 $t_rstb
    sky_wire metal4 0.40 [list [list 0.60 $t_rstb] [list 144.30 $t_rstb]]

    # locked: xsr3.q(184.00, 21.20) -> col 185.50 -> xgh.b(163.70, yT+4.95) & right pin (191.40)
    ld_hv 184.00 21.20             185.50 $t_lock
    ld_hv 163.70 [expr {$yT+4.95}] 161.70 $t_lock
    sky_wire metal4 0.40 [list [list 161.70 $t_lock] [list 191.40 $t_lock]]

    # gear_auto: left pin -> xgh.a(163.70, yT+4.10)
    ld_hv 163.70 [expr {$yT+4.10}] 160.50 $t_auto
    sky_wire metal4 0.40 [list [list 0.60 $t_auto] [list 160.50 $t_auto]]

    # gear_hi & gear_hib right output pins
    ld_hv 171.50 [expr {$yT+4.10}] 171.50 $t_ghi
    sky_wire metal4 0.40 [list [list 171.50 $t_ghi] [list 191.40 $t_ghi]]
    ld_hv 177.50 [expr {$yT+6.65}] 179.50 $t_ghib
    sky_wire metal4 0.40 [list [list 179.50 $t_ghib] [list 191.40 $t_ghib]]

    # Pin Labels (.subckt lock_det up dn ref rst_b gear_auto gear_hi gear_hib locked vdd vss)
    sky_label metal4 up         0.60 $t_up   1
    sky_label metal4 dn         0.60 $t_dn   2
    sky_label metal4 ref        0.60 $t_ref  3
    sky_label metal4 rst_b      0.60 $t_rstb 4
    sky_label metal4 gear_auto  0.60 $t_auto 5
    sky_label metal4 gear_hi  191.20 $t_ghi  6
    sky_label metal4 gear_hib 191.20 $t_ghib 7
    sky_label metal4 locked   191.20 $t_lock 8
    sky_label metal3 vdd      190.20 60.00   9
    sky_label metal3 vss        1.50 60.00  10

    save lock_det
    m2_check_drc lock_det
}

file mkdir layout/lock_det
cd layout/lock_det

build_m2_inv     ld_inv     1.00 0.50 1 1
build_ld_dly
build_m2_nand2   ld_nand2   1.00 0.80
build_m2_tg      ld_tg      0.80 0.50
build_m2_dff_clr ld_dff_clr ld_inv ld_nand2 ld_tg
build_ld_delay5n
build_lock_det

writeall force
gds write lock_det.gds

load lock_det
extract all
ext2spice lvs
ext2spice subcircuits top on
ext2spice -o lock_det_lvs.spice

extract all
ext2spice lvs
ext2spice hierarchy off
ext2spice cthresh 0.01
ext2spice rthresh 100
ext2spice subcircuits top on
ext2spice -o lock_det_pex.spice

quit -noprompt
