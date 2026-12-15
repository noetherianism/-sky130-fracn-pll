cd layout/pll_fracn
foreach p {../vco ../cp ../lpf ../pfd ../lock_det ../mmd ../dsm} { addpath $p }
load pll_fracn_top
extract no coupling
extract all
ext2spice lvs
ext2spice hierarchy off
ext2spice cthresh 0.1
ext2spice rthresh 100
ext2spice subcircuits top on
ext2spice -o pll_fracn_top_pex_sim.spice
quit -noprompt
