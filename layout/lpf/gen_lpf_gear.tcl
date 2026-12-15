# ============================================================================
# Parametric Magic Layout Generator: Reconfigurable 2nd/3rd-Order LPF
# (lpf_gear_3rd) — EXACT SAME 120 x 144 um footprint as Milestone-1 lpf_sky130!
#   - C1 = 37.63 pF (4x4 dual-stack MIM 24.1x24.1 um)
#   - C2 = 1.45  pF (1x dual-stack MIM 18.9x18.9 um @ 74.0, 14.0)
#   - C3 = 1.45  pF (1x dual-stack MIM 18.9x18.9 um @ 96.0, 14.0)
#   - R1a (2x), R1b (3x), R3 (2x) res_xhigh_po_1p41 (l=5.42 um)
#   - Xsw_r1 & Xsw_r3 low-glitch CMOS TG bypass switches (NFET 4/0.18 nf=2, PFET 8/0.18 nf=4)
# ============================================================================

source layout/lib/sky130_layout_lib.tcl

proc sky_via_m4_m5 {cx cy} {
    sky_rect metal4 [expr {$cx - 0.95}] [expr {$cy - 0.95}] [expr {$cx + 0.95}] [expr {$cy + 0.95}]
    sky_rect via4   [expr {$cx - 0.62}] [expr {$cy - 0.62}] [expr {$cx + 0.62}] [expr {$cy + 0.62}]
    sky_rect metal5 [expr {$cx - 0.95}] [expr {$cy - 0.95}] [expr {$cx + 0.95}] [expr {$cy + 0.95}]
}

proc draw_dual_mim_tile {cx cy w l} {
    set hw [expr {$w / 2.0}]
    set hl [expr {$l / 2.0}]
    sky_rect metal3         [expr {$cx - $hw - 0.50}] [expr {$cy - $hl - 0.50}] [expr {$cx + $hw + 0.50}] [expr {$cy + $hl + 0.50}]
    sky_rect mimcap         [expr {$cx - $hw}]        [expr {$cy - $hl}]        [expr {$cx + $hw}]        [expr {$cy + $hl}]
    sky_rect mimcapcontact  [expr {$cx - $hw + 0.20}] [expr {$cy - $hl + 0.20}] [expr {$cx + $hw - 0.20}] [expr {$cy + $hl - 0.20}]
    sky_rect metal4         [expr {$cx - $hw - 0.40}] [expr {$cy - $hl - 0.40}] [expr {$cx + $hw + 0.40}] [expr {$cy + $hl + 0.40}]
    sky_rect mimcap2        [expr {$cx - $hw}]        [expr {$cy - $hl}]        [expr {$cx + $hw}]        [expr {$cy + $hl}]
    sky_rect mimcap2contact [expr {$cx - $hw + 0.20}] [expr {$cy - $hl + 0.20}] [expr {$cx + $hw - 0.20}] [expr {$cy + $hl - 0.20}]
    sky_rect metal5         [expr {$cx - $hw - 0.50}] [expr {$cy - $hl - 0.50}] [expr {$cx + $hw + 0.50}] [expr {$cy + $hl + 0.50}]
}

proc build_lpf_gear_3rd {} {
    cellname create lpf_gear_3rd
    load lpf_gear_3rd

    # --- 1. Outer P-Tap Substrate Guard Ring (VSS): [-1.0..119.0, -1.0..143.0] ---
    sky_draw_tap ptap  -1.00  -1.00 119.00  -0.52
    sky_draw_tap ptap  -1.00 142.52 119.00 143.00
    sky_draw_tap ptap  -1.00  -1.00  -0.52 143.00
    sky_draw_tap ptap 118.52  -1.00 119.00 143.00
    sky_rect metal2 -0.96 -0.96 118.96 -0.56
    sky_rect metal2 118.56 -0.96 118.96 142.96
    foreach xv {0.0 20.0 40.0 60.0 80.0 100.0 118.0} { sky_via_m1_m2 $xv -0.76 }
    foreach yv {10.0 40.0 70.0 100.0 130.0 142.0}    { sky_via_m1_m2 118.76 $yv }

    # --- 2. 7x Matched Series Resistors (l=5.42 um) in Bottom-Left [X = 5..37, Y = 11.5] ---
    set r1_1 [sky_place_xhigh_res xr1_1  5.20 11.50 5.42]
    set r1_2 [sky_place_xhigh_res xr1_2 10.40 11.50 5.42]
    set r1_3 [sky_place_xhigh_res xr1_3 15.60 11.50 5.42]
    set r1_4 [sky_place_xhigh_res xr1_4 20.80 11.50 5.42]
    set r1_5 [sky_place_xhigh_res xr1_5 26.00 11.50 5.42]
    set r3_1 [sky_place_xhigh_res xr3_1 32.00 11.50 5.42]
    set r3_2 [sky_place_xhigh_res xr3_2 37.20 11.50 5.42]

    foreach r [list $r1_1 $r1_2 $r1_3 $r1_4 $r1_5 $r3_1 $r3_2] {
        set bx [dict get $r bx]; set by [dict get $r by]
        sky_wire metal1 0.34 [list [list $bx $by] [list $bx -0.76]]
    }

    # Series resistor links on M2:
    #   n_r1a: r1_1.R2 <-> r1_2.R2 (bot)
    #   n_r1m: r1_2.R1 <-> r1_3.R1 (top)
    #   n_r1b: r1_3.R2 <-> r1_4.R2 (bot)
    #   n_r1c: r1_4.R1 <-> r1_5.R1 (top)
    #   n_r3m: r3_1.R2 <-> r3_2.R2 (bot)
    foreach pair [list \
        [list $r1_1 r2 $r1_2 r2] \
        [list $r1_2 r1 $r1_3 r1] \
        [list $r1_3 r2 $r1_4 r2] \
        [list $r1_4 r1 $r1_5 r1] \
        [list $r3_1 r2 $r3_2 r2]] {
        lassign $pair da ta db tb
        set xa [dict get $da ${ta}x]; set ya [dict get $da ${ta}y]
        set xb [dict get $db ${tb}x]; set yb [dict get $db ${tb}y]
        sky_via_m1_m2 $xa $ya
        sky_via_m1_m2 $xb $yb
        sky_wire metal2 0.34 [list [list $xa $ya] [list $xb $yb]]
    }

    # --- 3. Two Low-Glitch CMOS TG Bypass Switches [X = 43..59, Y = 2..24] ---
    # Local ptap (Y=1.50) tied down to guard ring & ntap+nwell (Y=22.00, VDD!)
    sky_draw_tap ptap 42.50  1.20 59.50  1.68
    sky_rect metal1   42.50  1.24 59.50  1.64
    sky_wire metal1 0.40 [list [list 43.20 1.44] [list 43.20 -0.76]]
    sky_wire metal1 0.40 [list [list 58.80 1.44] [list 58.80 -0.76]]

    sky_draw_tap ntap 42.50 22.00 59.50 22.48
    sky_rect metal1   42.50 22.04 59.50 22.44
    sky_rect metal2   42.50 22.04 59.50 22.44
    sky_via_m1_m2 43.20 22.24; sky_via_m1_m2 58.80 22.24
    sky_rect nwell    42.20 17.50 59.80 22.75

    # Xsw_r1 @ X=43.80 (NFET w=4 nf=2 wf=2.0 @ y=3.0; PFET w=8 nf=4 wf=2.0 @ y=18.2)
    # Xsw_r3 @ X=51.80 (NFET w=4 nf=2 wf=2.0 @ y=3.0; PFET w=8 nf=4 wf=2.0 @ y=18.2)
    set n_r1 [sky_draw_fet nfet 43.80  3.00 2.00 0.18 2 top]
    set p_r1 [sky_draw_fet pfet 43.80 18.20 2.00 0.18 4 bot]
    set n_r3 [sky_draw_fet nfet 51.80  3.00 2.00 0.18 2 top]
    set p_r3 [sky_draw_fet pfet 51.80 18.20 2.00 0.18 4 bot]

    # Gate tracks: gear_hi (Y=9.00 M2) -> n_r1.G & n_r3.G; gear_hib (Y=15.00 M2) -> p_r1.G & p_r3.G
    foreach {dv yt} [list $n_r1 9.00 $n_r3 9.00 $p_r1 15.00 $p_r3 15.00] {
        set gx [dict get $dv gx]; set gy [dict get $dv gy]
        sky_via_m1_m2 $gx $gy
        sky_wire metal2 0.26 [list [list $gx $gy] [list $gx $yt]]
    }
    sky_wire metal2 0.30 [list [list 42.50  9.00] [list [dict get $n_r3 gx]  9.00]]
    sky_wire metal2 0.30 [list [list 42.50 15.00] [list [dict get $p_r3 gx] 15.00]]

    # Short TG drain-to-drain (side A) and source-to-source (side B) on M3!
    #   Xsw_r1: A = n_r1m (col 43.10), B = n_c1 (col 48.20)
    #   Xsw_r3: A = vcp   (col 51.10), B = vctrl_vco (col 56.20)
    foreach {dn dp xa xb} [list $n_r1 $p_r1 43.10 48.20  $n_r3 $p_r3 51.10 56.20] {
        sky_wire metal1 0.28 [list [list [dict get $dn dx] [dict get $dn dy]] [list $xa [dict get $dn dy]]]
        sky_wire metal1 0.28 [list [list [dict get $dp dx] [dict get $dp dy]] [list $xa [dict get $dp dy]]]
        sky_via_m1_m2 $xa [dict get $dn dy]; sky_via_m2_m3 $xa [dict get $dn dy]
        sky_via_m1_m2 $xa [dict get $dp dy]; sky_via_m2_m3 $xa [dict get $dp dy]
        sky_wire metal3 0.36 [list [list $xa [dict get $dn dy]] [list $xa [dict get $dp dy]]]

        sky_wire metal1 0.28 [list [list [dict get $dn sx] [dict get $dn sy]] [list $xb [dict get $dn sy]]]
        sky_wire metal1 0.28 [list [list [dict get $dp sx] [dict get $dp sy]] [list $xb [dict get $dp sy]]]
        sky_via_m1_m2 $xb [dict get $dn sy]; sky_via_m2_m3 $xb [dict get $dn sy]
        sky_via_m1_m2 $xb [dict get $dp sy]; sky_via_m2_m3 $xb [dict get $dp sy]
        sky_wire metal3 0.36 [list [list $xb [dict get $dn sy]] [list $xb [dict get $dp sy]]]
    }

    # --- 4. C2 (1.45 pF) @ (74.0, 14.0) & C3 (1.45 pF) @ (96.0, 14.0) ---
    draw_dual_mim_tile 74.0 14.0 18.9 18.9
    draw_dual_mim_tile 96.0 14.0 18.9 18.9
    # Common VSS M3/M5 bottom+top shields for C2 & C3 (separate M4 signal plates!)
    sky_rect metal3 64.05  4.05 116.80 23.95
    sky_rect metal5 64.05  4.05 116.80 23.95

    # --- 5. C1 (37.63 pF, 4x4 array) — IDENTICAL to lpf_sky130! ---
    set c1_xs {18.0 45.2 72.4 99.6}
    set c1_ys {43.0 70.2 97.4 124.6}
    foreach cx $c1_xs {
        foreach cy $c1_ys {
            draw_dual_mim_tile $cx $cy 24.1 24.1
        }
    }
    sky_rect metal3 5.45 30.45 112.15 137.15
    sky_rect metal5 5.45 30.45 112.15 137.15
    foreach cy $c1_ys { sky_rect metal4 18.0 [expr {$cy - 2.0}] 99.6 [expr {$cy + 2.0}] }
    foreach cx $c1_xs { sky_rect metal4 [expr {$cx - 2.0}] 43.0 [expr {$cx + 2.0}] 124.6 }

    # --- 6. Interconnect all 4 Main Analog Nodes Cleanly (Zero Crossings!) ---
    # (a) n_c1: r1_5.R2(26.0, bot) -> M2 along Y=2.50 (below R3!) -> (48.20, 2.50) -> M3 up to 26.50 -> M4 up to C1(32.0)!
    set r15x [dict get $r1_5 r2x]; set r15y [dict get $r1_5 r2y]
    sky_via_m1_m2 $r15x $r15y
    sky_wire metal2 0.40 [list [list $r15x $r15y] [list $r15x 2.50] [list 48.20 2.50]]
    sky_via_m2_m3 48.20 2.50
    sky_wire metal3 0.36 [list [list 48.20 2.50] [list 48.20 26.50]]
    sky_via_m3_m4 48.20 26.50
    sky_wire metal4 1.00 [list [list 48.20 26.50] [list 48.20 32.00]]

    # (b) n_r1m: r1_2.R1/r1_3.R1 (15.60, top) -> M2 UP to 24.50 -> right to Xsw_r1.A (43.10, 24.50)!
    set r13x [dict get $r1_3 r1x]; set r13y [dict get $r1_3 r1y]
    sky_wire metal2 0.34 [list [list $r13x $r13y] [list $r13x 24.50] [list 43.10 24.50]]
    sky_via_m2_m3 43.10 24.50
    sky_wire metal3 0.36 [list [list 43.10 19.20] [list 43.10 24.50]]

    # (c) vcp: r1_1.R1(5.20, top) -> M3 UP to 28.00 -> right to r3_1.R1(32.00), Xsw_r3.A(51.10) & M4 right to C2(74.0, 23.0)!
    set r11x [dict get $r1_1 r1x]; set r11y [dict get $r1_1 r1y]
    set r31x [dict get $r3_1 r1x]; set r31y [dict get $r3_1 r1y]
    sky_via_m1_m2 $r11x $r11y; sky_via_m2_m3 $r11x $r11y
    sky_via_m1_m2 $r31x $r31y; sky_via_m2_m3 $r31x $r31y
    sky_wire metal3 0.50 [list [list 1.20 28.00] [list $r11x 28.00] [list $r11x $r11y]]
    sky_wire metal3 0.50 [list [list $r11x 28.00] [list $r31x 28.00] [list $r31x $r31y]]
    sky_wire metal3 0.50 [list [list $r31x 28.00] [list 51.10 28.00] [list 51.10 19.20]]
    sky_via_m3_m4 51.10 28.00
    sky_wire metal4 0.80 [list [list 51.10 28.00] [list 74.00 28.00] [list 74.00 22.00]]

    # (d) vctrl_vco: r3_2.R1(37.20, top) -> M2 to (37.20, 21.0) -> M3 to (56.20, 21.0) [Xsw_r3.B] -> M4 to C3(96.0, 26.5 -> 22.0) & left/top pin!
    set r32x [dict get $r3_2 r1x]; set r32y [dict get $r3_2 r1y]
    sky_via_m1_m2 $r32x $r32y; sky_via_m2_m3 $r32x $r32y
    sky_wire metal3 0.50 [list [list $r32x $r32y] [list $r32x 20.50]]
    sky_via_m3_m4 $r32x 20.50
    sky_via_m3_m4 56.20 12.00
    sky_wire metal4 0.60 [list [list $r32x 20.50] [list 41.00 20.50] [list 41.00 12.00] [list 56.20 12.00]]
    # From Xsw_r3.B (56.20, 12.00) -> DOWN to Y=1.80 -> right under C2 on M4 to C3 (96.0, 5.0)!
    sky_wire metal4 0.80 [list [list 56.20 12.00] [list 61.50 12.00] [list 61.50 2.00] [list 96.00 2.00] [list 96.00 6.00]]
    # Also bring vctrl_vco pin cleanly out to LEFT edge (1.20, 20.50 on M4 — right next to vcp@28.00!)
    sky_wire metal4 0.60 [list [list 1.20 20.50] [list $r32x 20.50]]

    # --- 7. Stitch VSS M3/M5 & Guard Ring on Right Bus X=115.60 ---
    sky_rect metal3 111.50  4.05 116.80 137.15
    sky_rect metal5 111.50  4.05 116.80 137.15
    foreach yv {14.0 43.0 70.2 97.4 124.6} {
        sky_via_m4_m5 115.60 $yv
        sky_via_m3_m4 115.60 $yv
        sky_via_m2_m3 115.60 $yv
        sky_wire metal2 0.80 [list [list 115.60 $yv] [list 118.76 $yv]]
        sky_via_m1_m2 118.76 $yv
    }

    # Pin Labels (.subckt lpf_gear_3rd vcp vctrl_vco gear_hi gear_hib vdd vss)
    sky_label metal3 vcp       1.50 28.00 1
    sky_label metal4 vctrl_vco 1.50 20.50 2
    sky_label metal2 gear_hi  43.00  9.00 3
    sky_label metal2 gear_hib 43.00 15.00 4
    sky_label metal2 vdd      45.00 22.24 5
    sky_label metal3 vss     113.50 14.00 6

    save lpf_gear_3rd
    drc catchup
    select top cell
    set cnt [drc list count total]
    puts "=== lpf_gear_3rd DRC_COUNT = $cnt ==="
    if {$cnt > 0} {
        foreach item [drc listall why] { puts "  DRC(lpf_gear_3rd): $item" }
    }
    select clear
}

file mkdir layout/lpf
cd layout/lpf
build_lpf_gear_3rd
writeall force
gds write lpf_gear_3rd.gds

load lpf_gear_3rd
extract all
ext2spice lvs
ext2spice subcircuits top on
ext2spice -o lpf_gear_3rd_lvs.spice

extract all
ext2spice lvs
ext2spice hierarchy off
ext2spice cthresh 0.01
ext2spice rthresh 100
ext2spice subcircuits top on
ext2spice -o lpf_gear_3rd_pex.spice

quit -noprompt
