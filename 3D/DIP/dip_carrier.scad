// Carrier for a DIP IC: the chip drops into a well, its legs into slots.
// OpenSCAD reconstruction of carrier14.skp and carrier16.skp (inches),
// which differ only in the number of leg slots. Output is in mm.
// Use carrier14.scad or carrier16.scad.
//
// Drawn upside down as in the .skp: the well opens toward +Z (Z = 0).

in = 25.4;
$fn = 48;

// ---- mounting plate ----
plate_x  = 0.375;            // +/-
plate_y  = [-0.974, 0.026];
plate_z  = [-0.355, -0.23];
// U notches in the edges: [side (+1/-1 X), centre Y, width]
notches  = [[-1, -0.774, 0.124], [-1, -0.174, 0.124], [1, -0.174, 0.113]];
notch_in = [0.062, 0.056];   // notch centre, in from the edge: [-X side, +X side]
hole_d   = 0.05;
holes    = [[0.284, -0.774], [0.284, -0.474], [-0.284, -0.474]];
// groove across the top of the plate, along Y
groove_x = [-0.306, -0.262];
groove_deep = 0.0447;

// ---- well and its base ----
well_x   = 0.214;            // +/-, outside
well_y   = [-0.948, 0];
rim_top  = 0;                // the long sides stand up to here ...
well_top = -0.025;           // ... the ends to here
rim_in   = 0.187;            // open between the long sides above well_top
base_x   = 0.186;            // block under the plate
base_z   = -0.42;

// ---- opening for the chip and its legs ----
body_x   = 0.15;             // +/-
body_y   = [-0.914, -0.034];
leg_z    = -0.12;            // leg slots run from the bottom up to here
leg_slot = [0.01, 0.07];     // deep into each side, long
pitch    = 0.1;

module carrier(pins) {
    n = pins / 2;
    mid = (body_y[0] + body_y[1]) / 2;
    difference() {
        union() {
            translate([-plate_x, plate_y[0], plate_z[0]])
                cube([2 * plate_x, plate_y[1] - plate_y[0], plate_z[1] - plate_z[0]]);
            translate([-well_x, well_y[0], plate_z[0]])
                cube([2 * well_x, well_y[1] - well_y[0], rim_top - plate_z[0]]);
            translate([-base_x, well_y[0], base_z])
                cube([2 * base_x, well_y[1] - well_y[0], plate_z[0] - base_z + 0.01]);
        }
        // notches
        for (nt = notches) {
            e = nt[0] * plate_x;
            c = e - nt[0] * notch_in[nt[0] < 0 ? 0 : 1];
            translate([0, 0, plate_z[0] - 0.01]) linear_extrude(plate_z[1] - plate_z[0] + 0.02)
                hull() {
                    translate([c, nt[1]]) circle(d = nt[2]);
                    translate([e + nt[0] * 0.05, nt[1]]) square([0.1, nt[2]], center = true);
                }
        }
        for (h = holes) translate([h[0], h[1], plate_z[0] - 0.01]) cylinder(d = hole_d, h = 1, $fn = 24);
        translate([groove_x[0], plate_y[0] - 0.01, plate_z[1] - groove_deep])
            cube([groove_x[1] - groove_x[0], plate_y[1] - plate_y[0] + 0.02, 1]);
        // open top between the long sides
        translate([-rim_in, well_y[0] - 0.01, well_top]) cube([2 * rim_in, well_y[1] - well_y[0] + 0.02, 1]);
        // chip body, right through
        translate([-body_x, body_y[0], base_z - 0.01]) cube([2 * body_x, body_y[1] - body_y[0], 1]);
        // leg slots, n each side, centred on the opening
        for (i = [0 : n - 1], s = [-1, 1])
            translate([s * (body_x + leg_slot[0] / 2), mid + (i - (n - 1) / 2) * pitch, (base_z + leg_z) / 2 - 0.005])
                cube([leg_slot[0] + 0.001, leg_slot[1], leg_z - base_z + 0.01], center = true);
    }
}
