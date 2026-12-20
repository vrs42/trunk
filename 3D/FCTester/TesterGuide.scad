// Guide frame to centre a Flip-Chip module in the tester's (slightly
// over-wide) socket. TesterGuideFlipped.scad is the same part upside down.
// OpenSCAD reconstruction of TesterGuide.skp (inches). Output is in mm.
//
// A thin base plate with two screw holes carries a rail that fits down
// over the socket. The module's contact edge goes through two slots in
// the top of the rail; two tabs stand up between and beside the slots.
// Two small keyed pins are drawn alongside (printed with it).

in = 25.4;
$fn = 48;

// ---- base plate ----
plate    = [6, 0.65, 0.07];
plate_r  = 0.065;            // corner rounding
plate_hole_d = 0.14;
plate_holes  = [[0.15, 0.15], [5.86, 0.15]];

// ---- rail ----
rail_x   = [0.29, 5.71];
rail_y   = [0.113, 0.587];
rail_top = 0.65;
// pocket underneath for the socket
pocket_x = [0.34, 5.66];
pocket_y = [0.163, 0.537];
pocket_top = 0.6;
// slots through the top of the rail for the module's edge
slot_y   = [0.31, 0.39];
slots_x  = [[0.5, 2.75], [3.25, 5.5]];
// tabs standing up from the rail
tabs_x   = [[2.75, 2.875], [5.5, 5.625]];
tab_top  = 0.97;

// ---- the two loose pins: a block with a square peg ----
pin_blocks = [[[0, 0.4], [-0.4, -0.05]], [[0.1, 0.4], [-0.8, -0.45]]];   // [x range, y range]
pin_block_h = 0.12;
peg      = 0.06;             // square
peg_l    = 0.33;
peg_y_in = 0.145;            // peg centre, in from the block's -Y side (as drawn)

module span(x, y, z) {
    translate([x[0], y[0], z[0]]) cube([x[1] - x[0], y[1] - y[0], z[1] - z[0]]);
}

module guide() {
    difference() {
        union() {
            linear_extrude(plate[2]) offset(plate_r) offset(-plate_r) square([plate[0], plate[1]]);
            span(rail_x, rail_y, [0, rail_top]);
            for (t = tabs_x) span(t, rail_y, [0, tab_top]);
        }
        for (h = plate_holes) translate([h[0], h[1], -0.01]) cylinder(d = plate_hole_d, h = plate[2] + 0.02);
        span(pocket_x, pocket_y, [-0.01, pocket_top]);
        for (s = slots_x) span(s, slot_y, [pocket_top - 0.01, rail_top + 0.01]);
    }
}

module pins() {
    for (b = pin_blocks) {
        span(b[0], b[1], [0, pin_block_h]);
        span([b[0][1], b[0][1] + peg_l], [b[1][0] + peg_y_in, b[1][0] + peg_y_in + peg], [0, peg]);
    }
}

scale(in) {
    guide();
    pins();
}
