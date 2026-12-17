# ============================================================================
# Parametric Symmetric Magic Layout Generator: Rev-4 vco_delay_cell (DRC & LVS Clean)
# ============================================================================
# Matches sim/vco/vco_diff4.spice (.subckt vco_delay_cell):
#   Cell Footprint: X in [0.0 .. 42.0 um], Y in [0.0 .. 17.6 um]
#   - High-efficiency low-1/f sizing:
#       hdr: pfet w=48.0 (wf=4.0, nf=12, l=0.50)
#       tl : nfet w=24.0 (wf=4.0, nf=6,  l=0.50)
#       inv: pfet w=16.0 (wf=4.0, nf=4,  l=0.22), nfet w=8.0 (wf=2.0, nf=4, l=0.22)
#       xcp: pfet w=3.2  (wf=1.6, nf=2,  l=0.22), nfet w=1.8 (wf=0.9, nf=2, l=0.22)
# ============================================================================

source layout/lib/sky130_layout_lib.tcl

proc build_vco_delay_cell {} {
    cellname create vco_delay_cell
    load vco_delay_cell

    set W 42.00
    set H 17.60

    # --- Power Rails & Well/Substrate Taps ---
    sky_draw_tap ptap 0.0 0.00 $W 0.48
    sky_rect metal1 0.0 0.04 $W 0.44
    foreach xv {0.30 10.50 21.00 31.50 41.70} { sky_via_m1_m2 $xv 0.24 }
    sky_rect metal2 0.0 0.04 $W 0.44

    sky_draw_tap ntap 0.0 17.12 $W 17.60
    sky_rect metal1 0.0 17.16 $W 17.56
    foreach xv {0.30 10.50 21.00 31.50 41.70} { sky_via_m1_m2 $xv 17.36 }
    sky_rect metal2 0.0 17.16 $W 17.56

    # Continuous shared NWELL for entire PMOS row + top ntap
    sky_rect nwell -0.25 11.75 [expr {$W + 0.25}] 17.80

    # --- Place PMOS Row (Y_bot = 12.00, gate_side = bot -> gy = 11.44) ---
    # Exact left-right mirror symmetry about X = 21.00!
    set m_hdr1 [sky_draw_fet pfet  0.40 12.00 4.00 0.50 12 bot]
    set m_p1   [sky_draw_fet pfet 14.00 12.00 4.00 0.22  4 bot]
    set m_xp1  [sky_draw_fet pfet 18.60 12.00 1.60 0.22  2 bot]
    set m_xp2  [sky_draw_fet pfet 21.60 12.00 1.60 0.22  2 bot]
    set m_p2   [sky_draw_fet pfet 24.80 12.00 4.00 0.22  4 bot]
    set m_hdr2 [sky_draw_fet pfet 29.44 12.00 4.00 0.50 12 bot]

    # --- Place NMOS Row (Y_top = 5.60 -> gy = 6.16) ---
    set m_tl1  [sky_draw_fet nfet  0.40 1.60 4.00 0.50  6 top]
    set m_n1   [sky_draw_fet nfet 14.00 3.60 2.00 0.22  4 top]
    set m_xn1  [sky_draw_fet nfet 18.60 4.70 0.90 0.22  2 top]
    set m_xn2  [sky_draw_fet nfet 21.60 4.70 0.90 0.22  2 top]
    set m_n2   [sky_draw_fet nfet 24.80 3.60 2.00 0.22  4 top]
    set m_tl2  [sky_draw_fet nfet 35.32 1.60 4.00 0.50  6 top]

    # --- 1. Power Connections (hdr1/hdr2.S -> VDD, tl1/tl2.S -> VSS) ---
    foreach dev [list $m_hdr1 $m_hdr2] {
        set sx [dict get $dev sx]; set sy [dict get $dev sy]
        sky_wire metal1 0.34 [list [list $sx $sy] [list $sx 17.36]]
    }
    foreach dev [list $m_tl1 $m_tl2] {
        set sx [dict get $dev sx]; set sy [dict get $dev sy]
        sky_wire metal1 0.34 [list [list $sx $sy] [list $sx 0.24]]
    }

    # --- 2. Internal Starved Rails: vt1, vt2 (y = 16.45) & vb1, vb2 (y = 1.15) ---
    set y_vt 16.45
    foreach dev [list $m_hdr1 $m_p1 $m_xp1] term {d s s} {
        set px [dict get $dev ${term}x]; set py [dict get $dev ${term}y]
        sky_via_m1_m2 $px $py
        sky_wire metal2 0.28 [list [list $px $py] [list $px $y_vt]]
    }
    sky_wire metal2 0.32 [list [list [dict get $m_hdr1 dx] $y_vt] [list [dict get $m_xp1 sx] $y_vt]]

    foreach dev [list $m_xp2 $m_p2 $m_hdr2] term {s s d} {
        set px [dict get $dev ${term}x]; set py [dict get $dev ${term}y]
        sky_via_m1_m2 $px $py
        sky_wire metal2 0.28 [list [list $px $py] [list $px $y_vt]]
    }
    sky_wire metal2 0.32 [list [list [dict get $m_xp2 sx] $y_vt] [list [dict get $m_hdr2 dx] $y_vt]]

    set y_vb 1.15
    foreach dev [list $m_tl1 $m_n1 $m_xn1] term {d s s} {
        set px [dict get $dev ${term}x]; set py [dict get $dev ${term}y]
        sky_via_m1_m2 $px $py
        sky_wire metal2 0.28 [list [list $px $py] [list $px $y_vb]]
    }
    sky_wire metal2 0.32 [list [list [dict get $m_tl1 dx] $y_vb] [list [dict get $m_xn1 sx] $y_vb]]

    foreach dev [list $m_xn2 $m_n2 $m_tl2] term {s s d} {
        set px [dict get $dev ${term}x]; set py [dict get $dev ${term}y]
        sky_via_m1_m2 $px $py
        sky_wire metal2 0.28 [list [list $px $py] [list $px $y_vb]]
    }
    sky_wire metal2 0.32 [list [list [dict get $m_xn2 sx] $y_vb] [list [dict get $m_tl2 dx] $y_vb]]

    # --- 3. Horizontal Channel Tracks on met2 (Double-DC-Shielded Low-Miller Ordering!) ---
    set y_inp  6.95
    set y_outp 7.67
    set y_vbn  8.39
    set y_vbp  9.11
    set y_outn 9.83
    set y_inn  10.55

    proc drop_to_m2_track {px py y_trk} {
        sky_via_m1_m2 $px $py
        sky_via_m2_m3 $px $py
        sky_wire metal3 0.32 [list [list $px $py] [list $px $y_trk]]
        sky_via_m2_m3 $px $y_trk
    }

    # --- VBN bus (met2 full width, y = 8.39) ---
    sky_wire metal2 0.28 [list [list 0.15 $y_vbn] [list [expr {$W - 0.15}] $y_vbn]]
    foreach dev [list $m_tl1 $m_tl2] {
        set gx [dict get $dev gx]; set gy [dict get $dev gy]
        drop_to_m2_track $gx $gy $y_vbn
    }

    # --- VBP bus (met2 full width, y = 9.11) ---
    sky_wire metal2 0.28 [list [list 0.15 $y_vbp] [list [expr {$W - 0.15}] $y_vbp]]
    foreach dev [list $m_hdr1 $m_hdr2] {
        set gx [dict get $dev gx]; set gy [dict get $dev gy]
        drop_to_m2_track $gx $gy $y_vbp
    }

    # --- INP net (y = 6.95, left pin -> m_p1.G via met3 & m_n1.G directly on met2) ---
    set x_inp [dict get $m_p1 gx]
    set y_n1g [dict get $m_n1 gy]
    sky_wire metal2 0.22 [list [list 0.15 $y_inp] [list $x_inp $y_inp] [list $x_inp $y_n1g]]
    sky_via_m1_m2 $x_inp $y_n1g
    drop_to_m2_track $x_inp [dict get $m_p1 gy] $y_inp

    # --- INN net (y = 10.55, left pin -> m_n2.G via met3 & m_p2.G directly on met2) ---
    set x_inn [dict get $m_p2 gx]
    set y_p2g [dict get $m_p2 gy]
    sky_wire metal2 0.22 [list [list 0.15 $y_inn] [list $x_inn $y_inn] [list $x_inn $y_p2g]]
    sky_via_m1_m2 $x_inn $y_p2g
    drop_to_m2_track $x_inn [dict get $m_n2 gy] $y_inn

    # --- OUTN net (y = 9.83 -> right pin) ---
    set x_d1     13.30
    set x_xd1    17.90
    set x_outn_3 [dict get $m_xp2 gx]
    sky_wire metal2 0.22 [list [list $x_d1 $y_outn] [list [expr {$W - 0.15}] $y_outn]]
    sky_wire metal1 0.26 [list [list [dict get $m_p1 dx] [dict get $m_p1 dy]] [list $x_d1 [dict get $m_p1 dy]]]
    sky_wire metal1 0.26 [list [list [dict get $m_n1 dx] [dict get $m_n1 dy]] [list $x_d1 [dict get $m_n1 dy]]]
    drop_to_m2_track $x_d1 [dict get $m_p1 dy] $y_outn
    drop_to_m2_track $x_d1 [dict get $m_n1 dy] $y_outn

    sky_wire metal1 0.26 [list [list [dict get $m_xp1 dx] [dict get $m_xp1 dy]] [list $x_xd1 [dict get $m_xp1 dy]]]
    sky_wire metal1 0.26 [list [list [dict get $m_xn1 dx] [dict get $m_xn1 dy]] [list $x_xd1 [dict get $m_xn1 dy]]]
    drop_to_m2_track $x_xd1 [dict get $m_xp1 dy] $y_outn
    drop_to_m2_track $x_xd1 [dict get $m_xn1 dy] $y_outn

    drop_to_m2_track $x_outn_3 [dict get $m_xp2 gy] $y_outn
    drop_to_m2_track $x_outn_3 [dict get $m_xn2 gy] $y_outn

    # --- OUTP net (y = 7.67 -> right pin) ---
    set x_outp_1 [dict get $m_xp1 gx]
    set x_xd2    24.10
    set x_d2     28.70
    sky_wire metal2 0.22 [list [list $x_outp_1 $y_outp] [list [expr {$W - 0.15}] $y_outp]]
    drop_to_m2_track $x_outp_1 [dict get $m_xp1 gy] $y_outp
    drop_to_m2_track $x_outp_1 [dict get $m_xn1 gy] $y_outp

    sky_wire metal1 0.26 [list [list [dict get $m_xp2 dx] [dict get $m_xp2 dy]] [list $x_xd2 [dict get $m_xp2 dy]]]
    sky_wire metal1 0.26 [list [list [dict get $m_xn2 dx] [dict get $m_xn2 dy]] [list $x_xd2 [dict get $m_xn2 dy]]]
    drop_to_m2_track $x_xd2 [dict get $m_xp2 dy] $y_outp
    drop_to_m2_track $x_xd2 [dict get $m_xn2 dy] $y_outp

    sky_wire metal1 0.26 [list [list [dict get $m_p2 dx] [dict get $m_p2 dy]] [list $x_d2 [dict get $m_p2 dy]]]
    sky_wire metal1 0.26 [list [list [dict get $m_n2 dx] [dict get $m_n2 dy]] [list $x_d2 [dict get $m_n2 dy]]]
    drop_to_m2_track $x_d2 [dict get $m_p2 dy] $y_outp
    drop_to_m2_track $x_d2 [dict get $m_n2 dy] $y_outp

    # --- Pin Labels (.subckt vco_delay_cell inp inn outp outn vbp vbn vdd vss) ---
    sky_label metal2 inp  0.20  $y_inp  1
    sky_label metal2 inn  0.20  $y_inn  2
    sky_label metal2 outp [expr {$W - 0.20}] $y_outp 3
    sky_label metal2 outn [expr {$W - 0.20}] $y_outn 4
    sky_label metal2 vbp  0.20  $y_vbp  5
    sky_label metal2 vbn  0.20  $y_vbn  6
    sky_label metal2 vdd  0.30  17.36   7
    sky_label metal2 vss  0.30  0.24    8
}

build_vco_delay_cell
cd layout/vco
save vco_delay_cell
drc catchup
select top cell
set drc_cnt [drc list count total]
puts "=== vco_delay_cell DRC_COUNT = $drc_cnt ==="
if {$drc_cnt > 0} {
    foreach item [drc listall why] { puts "  DRC: $item" }
}
extract all
ext2spice lvs
ext2spice subcircuits top on
ext2spice -o vco_delay_cell_lvs.spice
quit -noprompt
