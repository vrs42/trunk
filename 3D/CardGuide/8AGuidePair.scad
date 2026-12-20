// Pair of PDP-8/A card guides laid out for printing ("8AGuidePair")
// OpenSCAD version of 8AGuidePair.skp: two copies of the guide in
// 8AGuide.scad, both flipped clips-up, the second turned end for end and
// nested beside the first. Output is in mm.

use <8AGuide.scad>

in = 25.4;

// guide bounds in 8AGuide.scad (inches): X 0..6.875, Y -0.275..0.138, Z -0.197..0.151
pair_gap = 0.0;          // extra Y spacing between the two guides

scale(in) {
    // first guide: upside down (clips up), sitting on Z=0
    translate([0.1659, -0.1378, 0.151]) mirror([0, 0, 1]) card_guide();
    // second guide: also clips up, turned end for end, nested alongside
    translate([6.8749, -0.4278 - pair_gap, 0.151]) rotate([0, 180, 0]) card_guide();
}
