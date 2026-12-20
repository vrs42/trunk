// phooky's PDP-8 switch handle mold, left half: the mirror image of the
// right half. Millimetres, real size (see switch_mold.scad).
use <switch_mold.scad>
translate([0, 25, 0]) mirror([0, 1, 0]) mold_half();
