# ============================================================================
# Sky130 Reusable Parametric Analog Layout Library for Magic 8.3
# ============================================================================
# All dimensions & coordinates are in MICRONS (um).
# Provides DRC-clean, LVS-accurate primitives:
#   - sky_box x1 y1 x2 y2
#   - sky_rect layer x1 y1 x2 y2
#   - sky_via_li_m1 cx cy
#   - sky_via_m1_m2 cx cy
#   - sky_via_m2_m3 cx cy
#   - sky_wire layer width pts_list   (Manhattan routing)
#   - sky_draw_fet type x0 y0 wf l nf gate_side
#       -> returns dict with exact anchor coords: {gx gy dx dy sx sy x1 y1 x2 y2}
#   - sky_draw_tap type x1 y1 x2 y2   (ptap / ntap well-tie bar with m1 strap)
# ============================================================================

proc sky_box {x1 y1 x2 y2} {
    set lx [expr {min($x1, $x2)}]
    set ux [expr {max($x1, $x2)}]
    set ly [expr {min($y1, $y2)}]
    set uy [expr {max($y1, $y2)}]
    box ${lx}um ${ly}um ${ux}um ${uy}um
}

proc sky_rect {layer x1 y1 x2 y2} {
    sky_box $x1 $y1 $x2 $y2
    paint $layer
}

proc sky_label {layer name cx cy {port_idx 0}} {
    sky_box [expr {$cx - 0.05}] [expr {$cy - 0.05}] [expr {$cx + 0.05}] [expr {$cy + 0.05}]
    label $name c $layer
    if {$port_idx > 0} {
        select area label
        port make $port_idx
    }
}

# DRC-clean li1 -> met1 via (satisfies mcon surround & met1 min area >= 0.083 um^2)
proc sky_via_li_m1 {cx cy} {
    sky_rect locali [expr {$cx - 0.165}] [expr {$cy - 0.165}] [expr {$cx + 0.165}] [expr {$cy + 0.165}]
    sky_rect viali  [expr {$cx - 0.085}] [expr {$cy - 0.085}] [expr {$cx + 0.085}] [expr {$cy + 0.085}]
    sky_rect metal1 [expr {$cx - 0.160}] [expr {$cy - 0.160}] [expr {$cx + 0.160}] [expr {$cy + 0.160}]
}

# DRC-clean met1 -> met2 via (Magic Sky130 via1 >= 0.26 um including metal1 surround!)
proc sky_via_m1_m2 {cx cy} {
    sky_rect metal1 [expr {$cx - 0.180}] [expr {$cy - 0.180}] [expr {$cx + 0.180}] [expr {$cy + 0.180}]
    sky_rect via1   [expr {$cx - 0.140}] [expr {$cy - 0.140}] [expr {$cx + 0.140}] [expr {$cy + 0.140}]
    sky_rect metal2 [expr {$cx - 0.180}] [expr {$cy - 0.180}] [expr {$cx + 0.180}] [expr {$cy + 0.180}]
}

# DRC-clean met2 -> met3 via (Magic Sky130 via2 >= 0.28 um including metal2 surround!)
proc sky_via_m2_m3 {cx cy} {
    sky_rect metal2 [expr {$cx - 0.200}] [expr {$cy - 0.200}] [expr {$cx + 0.200}] [expr {$cy + 0.200}]
    sky_rect via2   [expr {$cx - 0.150}] [expr {$cy - 0.150}] [expr {$cx + 0.150}] [expr {$cy + 0.150}]
    sky_rect metal3 [expr {$cx - 0.260}] [expr {$cy - 0.260}] [expr {$cx + 0.260}] [expr {$cy + 0.260}]
}

# Manhattan polyline wire on any metal layer
proc sky_wire {layer w pts} {
    set hw [expr {$w / 2.0}]
    set n [llength $pts]
    for {set i 0} {$i < $n - 1} {incr i} {
        lassign [lindex $pts $i] x1 y1
        lassign [lindex $pts [expr {$i + 1}]] x2 y2
        sky_rect $layer [expr {min($x1,$x2) - $hw}] [expr {min($y1,$y2) - $hw}] \
                        [expr {max($x1,$x2) + $hw}] [expr {max($y1,$y2) + $hw}]
    }
}

# Substrate / Well tap bar (type = "ptap" or "ntap") with continuous met1 strap
proc sky_draw_tap {type x1 y1 x2 y2} {
    if {$type eq "ntap"} {
        set diff_l nsubdiff
        set cont_l nsubdiffcont
        # nwell enclosure >= 0.18 um around ntap
        sky_rect nwell [expr {$x1 - 0.20}] [expr {$y1 - 0.20}] [expr {$x2 + 0.20}] [expr {$y2 + 0.20}]
    } else {
        set diff_l psubdiff
        set cont_l psubdiffcont
    }
    sky_rect $diff_l $x1 $y1 $x2 $y2
    set cy [expr {($y1 + $y2) / 2.0}]
    set cx [expr {($x1 + $x2) / 2.0}]
    set dx [expr {$x2 - $x1}]
    set dy [expr {$y2 - $y1}]
    if {$dx >= $dy} {
        # Horizontal tap bar (height should be >= 0.44 um for >= 0.12 um licon.7 overlap)
        sky_rect $cont_l [expr {$x1 + 0.14}] [expr {$cy - 0.085}] [expr {$x2 - 0.14}] [expr {$cy + 0.085}]
        sky_rect locali  [expr {$x1 + 0.06}] [expr {$cy - 0.165}] [expr {$x2 - 0.06}] [expr {$cy + 0.165}]
        sky_rect viali   [expr {$x1 + 0.14}] [expr {$cy - 0.085}] [expr {$x2 - 0.14}] [expr {$cy + 0.085}]
        sky_rect metal1  [expr {$x1 + 0.04}] [expr {$cy - 0.170}] [expr {$x2 - 0.04}] [expr {$cy + 0.170}]
    } else {
        # Vertical tap bar (width should be >= 0.44 um for >= 0.12 um licon.7 overlap)
        sky_rect $cont_l [expr {$cx - 0.085}] [expr {$y1 + 0.14}] [expr {$cx + 0.085}] [expr {$y2 - 0.14}]
        sky_rect locali  [expr {$cx - 0.165}] [expr {$y1 + 0.06}] [expr {$cx + 0.165}] [expr {$y2 - 0.06}]
        sky_rect viali   [expr {$cx - 0.085}] [expr {$y1 + 0.14}] [expr {$cx + 0.085}] [expr {$y2 - 0.14}]
        sky_rect metal1  [expr {$cx - 0.170}] [expr {$y1 + 0.04}] [expr {$cx + 0.170}] [expr {$y2 - 0.04}]
    }
}

# ----------------------------------------------------------------------------
# Multi-Finger Sky130 MOSFET Generator (Fully Strapped D, S, G on met1)
#   type      : "nfet" or "pfet"
#   x0, y0    : Bottom-left of active diffusion
#   wf        : Width PER FINGER [um] (>= 0.42)
#   l         : Gate length [um] (>= 0.15)
#   nf        : Number of fingers (>= 1)
#   gate_side : "bot" (gate strap at bottom, source strap at top - ideal for PMOS)
#               "top" (gate strap at top, source strap at bottom - ideal for NMOS)
# Returns dict with exact terminal anchor coordinates (on met1) & bbox:
#   gx gy dx dy sx sy x1 y1 x2 y2
# ----------------------------------------------------------------------------
proc sky_draw_fet {type x0 y0 wf l nf {gate_side "top"}} {
    if {$type eq "pfet"} {
        set diff_l pdiff
        set cont_l pdiffc
    } else {
        set diff_l ndiff
        set cont_l ndiffc
    }

    set diff_end 0.44
    set diff_mid 0.48
    set poly_ext 0.16

    set tot_w [expr {2.0 * $diff_end + $nf * $l + ($nf - 1) * $diff_mid}]
    set x_end [expr {$x0 + $tot_w}]
    set y_top [expr {$y0 + $wf}]

    # Active diffusion rectangle
    sky_rect $diff_l $x0 $y0 $x_end $y_top
    if {$type eq "pfet"} {
        # Generous nwell enclosure (>= 0.18 um; use 0.25 um)
        sky_rect nwell [expr {$x0 - 0.25}] [expr {$y0 - 0.25}] [expr {$x_end + 0.25}] [expr {$y_top + 0.25}]
    }

    # Poly gates & gate strap bar
    set g_xs {}
    for {set k 0} {$k < $nf} {incr k} {
        set gx0 [expr {$x0 + $diff_end + $k * ($l + $diff_mid)}]
        set gx1 [expr {$gx0 + $l}]
        lappend g_xs [expr {($gx0 + $gx1) / 2.0}]
        if {$gate_side eq "top"} {
            sky_rect poly $gx0 [expr {$y0 - $poly_ext}] $gx1 [expr {$y_top + 0.40}]
        } else {
            sky_rect poly $gx0 [expr {$y0 - 0.40}] $gx1 [expr {$y_top + $poly_ext}]
        }
    }

    set gx_first [expr {$x0 + $diff_end}]
    set gx_last  [expr {$x0 + $diff_end + ($nf - 1) * ($l + $diff_mid) + $l}]
    set gx_mid   [expr {($gx_first + $gx_last) / 2.0}]
    # Ensure poly contact pad is at least 0.36 um wide
    set gpad_x1  [expr {min($gx_first, $gx_mid - 0.18)}]
    set gpad_x2  [expr {max($gx_last,  $gx_mid + 0.18)}]

    if {$gate_side eq "top"} {
        set gy [expr {$y_top + 0.56}]
        sky_rect poly $gpad_x1 [expr {$gy - 0.18}] $gpad_x2 [expr {$gy + 0.18}]
    } else {
        set gy [expr {$y0 - 0.56}]
        sky_rect poly $gpad_x1 [expr {$gy - 0.18}] $gpad_x2 [expr {$gy + 0.18}]
    }
    # Poly contact -> li1 -> met1 pad (DRC-clean)
    sky_rect polycont [expr {$gx_mid - 0.085}] [expr {$gy - 0.085}] [expr {$gx_mid + 0.085}] [expr {$gy + 0.085}]
    sky_via_li_m1 $gx_mid $gy

    # Diffusion contacts & source/drain strapping
    # Even index (0, 2, 4...) = Drain (D), Odd index (1, 3, 5...) = Source (S)
    set d_xs {}
    set s_xs {}
    set cont_y1 [expr {$y0 + 0.08}]
    set cont_y2 [expr {$y_top - 0.08}]
    if {($cont_y2 - $cont_y1) < 0.17} {
        set yc_mid [expr {($y0 + $y_top) / 2.0}]
        set cont_y1 [expr {$yc_mid - 0.085}]
        set cont_y2 [expr {$yc_mid + 0.085}]
    }

    # Drain met1 bar sits near center (offset away from source bar)
    # Source met1 bar sits outside diffusion on opposite side from gate_side
    if {$gate_side eq "top"} {
        set sy [expr {$y0 - 0.42}]
        set dy [expr {($y0 + $y_top) / 2.0}]
        if {($dy - $sy) < 0.54} { set sy [expr {$dy - 0.54}] }
    } else {
        set sy [expr {$y_top + 0.42}]
        set dy [expr {($y0 + $y_top) / 2.0}]
        if {($sy - $dy) < 0.54} { set sy [expr {$dy + 0.54}] }
    }

    for {set j 0} {$j <= $nf} {incr j} {
        if {$j == 0} {
            set xc [expr {$x0 + 0.20}]
        } elseif {$j == $nf} {
            set xc [expr {$x_end - 0.20}]
        } else {
            set g_prev_r [expr {$x0 + $diff_end + ($j - 1) * ($l + $diff_mid) + $l}]
            set xc [expr {$g_prev_r + $diff_mid / 2.0}]
        }

        sky_rect $cont_l [expr {$xc - 0.085}] $cont_y1 [expr {$xc + 0.085}] $cont_y2
        if {$j % 2 == 0} {
            lappend d_xs $xc
            # li1 vertical strip + via at dy
            set ly1 [expr {min($cont_y1 - 0.08, $dy - 0.165)}]
            set ly2 [expr {max($cont_y2 + 0.08, $dy + 0.165)}]
            sky_rect locali [expr {$xc - 0.10}] $ly1 [expr {$xc + 0.10}] $ly2
            sky_via_li_m1 $xc $dy
        } else {
            lappend s_xs $xc
            # Extend li1 outward to source bus at sy (avoids crossing drain met1!)
            set ly1 [expr {min($cont_y1 - 0.08, $sy - 0.165)}]
            set ly2 [expr {max($cont_y2 + 0.08, $sy + 0.165)}]
            sky_rect locali [expr {$xc - 0.10}] $ly1 [expr {$xc + 0.10}] $ly2
            sky_via_li_m1 $xc $sy
        }
    }

    # Horizontal met1 strap connecting all Drain vias (if >= 2 drain strips)
    set dx_min [lindex $d_xs 0]
    set dx_max [lindex $d_xs end]
    set dx_mid [expr {($dx_min + $dx_max) / 2.0}]
    if {[llength $d_xs] >= 2} {
        sky_rect metal1 [expr {$dx_min - 0.14}] [expr {$dy - 0.12}] [expr {$dx_max + 0.14}] [expr {$dy + 0.12}]
    }

    # Horizontal met1 strap connecting all Source vias
    set sx_min [lindex $s_xs 0]
    set sx_max [lindex $s_xs end]
    set sx_mid [expr {($sx_min + $sx_max) / 2.0}]
    if {[llength $s_xs] >= 2} {
        sky_rect metal1 [expr {$sx_min - 0.14}] [expr {$sy - 0.12}] [expr {$sx_max + 0.14}] [expr {$sy + 0.12}]
    }

    set y1_all [expr {min($y0, min($gy - 0.25, $sy - 0.25))}]
    set y2_all [expr {max($y_top, max($gy + 0.25, $sy + 0.25))}]

    return [dict create \
        gx $gx_mid gy $gy \
        dx $dx_mid dy $dy \
        sx $sx_mid sy $sy \
        x1 $x0 y1 $y1_all x2 $x_end y2 $y2_all]
}

# ----------------------------------------------------------------------------
# Place Sky130 sky130_fd_pr__res_xhigh_po_1p41 pcell centered at (cx, cy)
# Returns dict of exact met1 pad anchors: {r1x r1y r2x r2y bx by x1 y1 x2 y2}
# ----------------------------------------------------------------------------
proc sky_place_xhigh_res {inst cx cy l_um} {
    # Place pcell with origin at (cx, cy) — Magic shifts it so bottom-left is at box;
    # we then measure exact bbox and move to center at (cx, cy).
    sky_box $cx $cy $cx $cy
    magic::gencell sky130::sky130_fd_pr__res_xhigh_po_1p41 $inst \
        w 1.41 l $l_um m 1 nx 1 guard 1 full_metal 1 vias 1 \
        viagb 100 viagt 0 viagl 0 viagr 0 doports 1
    select cell $inst
    lassign [box values] bx1 by1 bx2 by2
    # Convert internal units (0.005 um) to microns
    set ux1 [expr {$bx1 * 0.005}]
    set uy1 [expr {$by1 * 0.005}]
    set ux2 [expr {$bx2 * 0.005}]
    set uy2 [expr {$by2 * 0.005}]
    set cur_cx [expr {($ux1 + $ux2) / 2.0}]
    set cur_cy [expr {($uy1 + $uy2) / 2.0}]
    set dx_mv [expr {$cx - $cur_cx}]
    set dy_mv [expr {$cy - $cur_cy}]
    move ${dx_mv}um ${dy_mv}um
    lassign [box values] bx1 by1 bx2 by2
    set ux1 [expr {$bx1 * 0.005}]
    set uy1 [expr {$by1 * 0.005}]
    set ux2 [expr {$bx2 * 0.005}]
    set uy2 [expr {$by2 * 0.005}]
    select clear

    # Top met1 terminal R1 is centered ~1.45 um below uy2; bottom R2 is ~1.45 um above uy1
    # Guard ring bottom met1 bar (viagb=100) is ~0.27 um above uy1
    set r1y [expr {$uy2 - 1.55}]
    set r2y [expr {$uy1 + 1.55}]
    set by  [expr {$uy1 + 0.27}]
    return [dict create r1x $cx r1y $r1y r2x $cx r2y $r2y bx $cx by $by x1 $ux1 y1 $uy1 x2 $ux2 y2 $uy2]
}

# DRC-clean met3 -> met4 via (Magic Sky130 via3 >= 0.32 um including surround!)
proc sky_via_m3_m4 {cx cy} {
    sky_rect metal3 [expr {$cx - 0.280}] [expr {$cy - 0.280}] [expr {$cx + 0.280}] [expr {$cy + 0.280}]
    sky_rect via3   [expr {$cx - 0.170}] [expr {$cy - 0.170}] [expr {$cx + 0.170}] [expr {$cy + 0.170}]
    sky_rect metal4 [expr {$cx - 0.280}] [expr {$cy - 0.280}] [expr {$cx + 0.280}] [expr {$cy + 0.280}]
}

# ----------------------------------------------------------------------------
# Place Sky130 sky130_fd_pr__cap_mim_m3_1 pcell with origin centered at (cx, cy)
# Returns dict of exact terminal coordinates:
#   c1x c1y (top plate on metal4)
#   c2x c2y (bottom plate on metal3 & metal4 right contact strip)
#   x1 y1 x2 y2 (metal3 bottom plate extents)
# ----------------------------------------------------------------------------
proc sky_place_mim_cap {inst cx cy w_um l_um} {
    set x1 [expr {$cx - $w_um / 2.0 - 1.08}]
    set x2 [expr {$cx + $w_um / 2.0 + 1.08}]
    set y1 [expr {$cy - $l_um / 2.0 - 0.20}]
    set y2 [expr {$cy + $l_um / 2.0 + 0.20}]
    # magic::gencell aligns metal3 bottom-left (x1, y1) to box -> center lands at (cx, cy)!
    sky_box $x1 $y1 $x1 $y1
    magic::gencell sky130::sky130_fd_pr__cap_mim_m3_1 $inst w $w_um l $l_um
    select clear
    set c1x [expr {$cx - $w_um / 2.0 - 0.40}]
    set c2x [expr {$cx + $w_um / 2.0 + 0.82}]
    return [dict create c1x $c1x c1y $cy c2x $c2x c2y $cy x1 $x1 y1 $y1 x2 $x2 y2 $y2]
}
