// DEC 12-12177: the tubing coupler inside an RK05 (originally a
// rubbery part, so print it in something flexible).
// OpenSCAD reconstruction of 12-12177.skp (inches). Output is in mm.
//
// A flat mounting flange with a tube through it. The tube runs
// straight down from the flange (-Y), turns 90 degrees, and runs
// straight again (-Z).

in = 25.4;

// ---- flange: in the X-Z plane, from Y = 0 up to Y = flange_t ----
flange_t = 0.063;
// The outline is the convex hull of these rounded corners [x, z, radius]
// and one sharp corner.
flange_corners = [
    [ 0.4003,  2.2362, 0.6189],
    [-0.0803,  2.2945, 0.6092],
    [-2.2734, -0.3048, 0.5635],
    [-1.9771, -0.5949, 0.7368],
    [ 0.5768, -2.1602, 0.3870],
    [ 2.1717, -0.1626, 0.4148]];
flange_point = [-1.7623, 1.3993];
// mounting holes [x, z]
hole_d = 0.25;
holes  = [[-0.31, 2.54], [0.6369, -2.2373], [2.29, -0.25], [-2.54, -0.125]];

// ---- tube: centred on X = 0, Z = 0 where it meets the flange ----
tube_od  = 2.25;
tube_id  = 2.12;           // 0.065" wall
run1     = 1.25;           // straight, from the flange face (Y = 0) down
bend_r   = 1.0867;         // centre-line radius of the bend; less than
                           // the tube's outer radius, so the inside of the
                           // bend closes right up (as drawn)
run2     = 1.5;            // straight, after the bend

$fn = 96;

module flange_outline() {
    hull() {
        for (c = flange_corners) translate([c[0], c[1]]) circle(r = c[2]);
        translate(flange_point) square(0.0001, center = true);
    }
}

// The 2D cross-section of the tube for the bend: a circle of radius r
// centred bend_r from the bend's axis, trimmed where it crosses the axis.
module bend_section(r) {
    intersection() {
        translate([bend_r, 0]) circle(r = r);
        translate([0, -r]) square([bend_r + r, 2 * r]);
    }
}

// A solid rod of radius r along the tube's path; extra lengthens the
// straight ends (used for the bore so it cuts cleanly through).
module tube_path(r, extra = 0) {
    // first straight run: down -Y from the flange
    translate([0, extra, 0]) rotate([90, 0, 0]) cylinder(r = r, h = run1 + extra);
    // the bend, about an axis parallel to X at Y = -run1, Z = -bend_r.
    // rotate_extrude sweeps from its +X toward its +Y; the two rotates
    // turn that into a sweep from +Z (up) toward -Y.
    translate([0, -run1, -bend_r])
        rotate([0, 0, 180]) rotate([0, -90, 0])
            rotate_extrude(angle = 90) bend_section(r);
    // second straight run: down -Z
    translate([0, -run1 - bend_r, -bend_r - run2 - extra]) cylinder(r = r, h = run2 + extra);
}

module coupler() {
    difference() {
        union() {
            // flange: drawn in 2D as (X, Z), extruded, then stood up so the
            // extrusion runs along +Y (the mirror keeps drawing Z as world Z)
            rotate([-90, 0, 0]) mirror([0, 1, 0]) linear_extrude(flange_t)
                difference() {
                    flange_outline();
                    for (h = holes) translate(h) circle(d = hole_d, $fn = 24);
                }
            tube_path(tube_od / 2);
        }
        tube_path(tube_id / 2, extra = 0.1);
    }
}

scale(in) coupler();
