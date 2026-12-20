// LED guide block for the Life board from Spare Time Gizmos.
// OpenSCAD reconstruction of LedGuide.skp (inches). Output is in mm.
// A base plate with a block on it; each LED sits in a round pocket that
// goes down to the plate.

in = 25.4;
$fn = 48;

base    = [2.9, 1.7, 0.125];
block_inset = 0.1;       // the block is inset this much all round ...
block_top   = 0.75;      // ... and stands this high
led_d   = 0.25;
pitch   = 0.3;
first   = 0.25;          // first pocket centre, from the corner (X and Y)
cols    = 9;
rows    = 5;

module led_guide() {
    cube(base);
    difference() {
        translate([block_inset, block_inset, 0])
            cube([base[0] - 2 * block_inset, base[1] - 2 * block_inset, block_top]);
        for (i = [0 : cols - 1], j = [0 : rows - 1])
            translate([first + i * pitch, first + j * pitch, base[2]]) cylinder(d = led_d, h = block_top);
    }
}

scale(in) led_guide();
