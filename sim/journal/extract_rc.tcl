# Extract Full R+C PEX (cthresh 0.01, rthresh 1) for all Rev-3 critical blocks
proc ext_rc {dir cell outpath} {
    cd $dir
    load $cell
    extract all
    ext2spice lvs
    ext2spice hierarchy off
    ext2spice cthresh 0.01
    ext2spice rthresh 1
    ext2spice subcircuits top on
    ext2spice -o $outpath
    puts "=== Extracted Full R+C PEX: $outpath ==="
}

set root [pwd]
file mkdir $root/sim/journal/rc_pex

ext_rc $root/layout/vco      vco_diff4       $root/sim/journal/rc_pex/vco_diff4_rc.spice
ext_rc $root/layout/cp       cp_dem_array    $root/sim/journal/rc_pex/cp_dem_array_rc.spice
ext_rc $root/layout/cp       cp_dem_ctrl     $root/sim/journal/rc_pex/cp_dem_ctrl_rc.spice
ext_rc $root/layout/lock_det lock_det_vco    $root/sim/journal/rc_pex/lock_det_vco_rc.spice
ext_rc $root/layout/lpf      lpf_gear_3rd    $root/sim/journal/rc_pex/lpf_gear_rc.spice
ext_rc $root/layout/mmd      mmd_8to31       $root/sim/journal/rc_pex/mmd_8to31_rc.spice

quit -noprompt
