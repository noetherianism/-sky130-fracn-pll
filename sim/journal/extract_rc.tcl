# ============================================================================
# True Full-R+C Post-Layout Extraction (Magic extresist + cthresh 0.01 fF)
# Extracts explicit parasitic resistors (R) + ground & coupling capacitors (C+CC)
# for all 7 Rev-4 critical sub-macros into sim/journal/rc_pex/*_rc.spice.
# Uses flattened in-memory copies so original hierarchical .mag files stay clean!
# ============================================================================
proc ext_true_rc {dir cell outpath} {
    set tmpdir "/tmp/magic_extres_$cell"
    file delete -force $tmpdir
    file mkdir $tmpdir
    foreach f [glob -nocomplain [file join $dir *.mag]] {
        file copy -force $f $tmpdir/
    }
    cd $tmpdir
    load $cell
    set flatcell "${cell}_flat_rc"
    flatten $flatcell
    load $flatcell
    cellname delete $cell
    cellname rename $flatcell $cell
    select top cell
    extract do local
    extract all
    ext2sim labels on
    ext2sim
    extresist tolerance 10
    extresist
    ext2spice lvs
    ext2spice cthresh 0.01
    ext2spice extresist on
    ext2spice subcircuits top on
    ext2spice -o $outpath
    puts "=== Extracted TRUE extresist R+C PEX: $outpath ==="
}

set root [pwd]
file mkdir $root/sim/journal/rc_pex

ext_true_rc $root/layout/vco      vco_diff4       $root/sim/journal/rc_pex/vco_diff4_rc.spice
ext_true_rc $root/layout/cp       cp_dem_array    $root/sim/journal/rc_pex/cp_dem_array_rc.spice
ext_true_rc $root/layout/cp       cp_dem_ctrl     $root/sim/journal/rc_pex/cp_dem_ctrl_rc.spice
ext_true_rc $root/layout/lock_det lock_det_vco    $root/sim/journal/rc_pex/lock_det_vco_rc.spice
ext_true_rc $root/layout/lpf      lpf_gear_3rd    $root/sim/journal/rc_pex/lpf_gear_rc.spice
ext_true_rc $root/layout/mmd      mmd_8to31       $root/sim/journal/rc_pex/mmd_8to31_rc.spice
ext_true_rc $root/layout/dsm      dsm_mash111_8b  $root/sim/journal/rc_pex/dsm_mash111_8b_rc.spice

quit -noprompt
