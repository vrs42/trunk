// AMP 1-480459-0: the computer end of a DEC current loop cable
// (8 positions, female sockets inside).
// OpenSCAD reconstruction of 1-480459-0.skp, from its COLLADA export
// (inches). Output is in mm.
//
// Axes: X across the 8 positions, Y along the contacts (mating face at
// Y = 0, wires out at +Y), Z up.

in = 25.4;
$fn = 48;

// ---- body ----
body_x = [-0.01, 1.61];
body_l = 0.852;            // along Y
body_h = 0.23;

// ---- contact cavities: 8 on a 0.2" pitch ----
pos      = 8;
pitch    = 0.2;
first_x  = 0.1;
cav_z    = 0.115;          // centre height of the front part
front_d  = 0.116;          // round part of the front cavity...
front_l  = 0.4;            // ... which runs this far back
key_w    = 0.08;           // a slot below it, for the contact's tab ...
key_z0   = 0.033;          // ... from this height up to the round part
key_l    = 0.325;          // ... and this far back
rear_d   = 0.16;           // wire end: a larger bore to the back ...
rear_z   = 0.116;          // ... centred a hair higher (as drawn)

// ---- latch ramps on top, one near each end ----
// profile in X-Z (left one; the right one is its mirror about the middle)
ramp_xz  = [[0.163, 0.23 - 0.001], [0.163, 0.301], [0.313, 0.301], [0.313, 0.298], [0.244, 0.23 - 0.001]];
ramp_front_r = 0.076;      // the ramps' front ends are rounded in plan

// ---- mounting ears ----
ear_x    = [[-0.335, -0.01], [1.61, 1.935]];
ear_y    = [0.552, 0.852];
ear_t    = 0.06;
ear_hole_d = 0.17;
ear_hole = [[-0.2, 0.702], [1.8, 0.702]];

// ---- polarising blocks at the front corners ----
pol_left = [[-0.1, 0], [-0.135, 0.185], [-0.01, 0.1526], [-0.01, 0]];
pol_z    = [0.065, 0.165];

mid_x = (body_x[0] + body_x[1]) / 2;

module ramp() {
    intersection() {
        translate([0, body_l, 0]) rotate([90, 0, 0])
            linear_extrude(body_l + ramp_front_r) polygon(ramp_xz);
        // rounded front end in plan
        union() {
            translate([ramp_xz[0][0] + ramp_front_r, 0, 0]) cylinder(r = ramp_front_r, h = 1);
            translate([0, 0, 0]) cube([1, body_l, 1]);
        }
    }
}

module cavity(x) {
    translate([x, 0, cav_z]) {
        // front: round with a slot below
        translate([0, -0.01, 0]) rotate([-90, 0, 0]) cylinder(d = front_d, h = front_l + 0.01);
        translate([-key_w/2, -0.01, key_z0 - cav_z]) cube([key_w, key_l + 0.01, cav_z - key_z0]);
        // back: wire bore
        translate([0, front_l - 0.001, rear_z - cav_z]) rotate([-90, 0, 0]) cylinder(d = rear_d, h = body_l - front_l + 0.01);
    }
}

module housing() {
    difference() {
        union() {
            translate([body_x[0], 0, 0]) cube([body_x[1] - body_x[0], body_l, body_h]);
            ramp();
            translate([2 * mid_x, 0, 0]) mirror([1, 0, 0]) ramp();
            for (e = ear_x) translate([e[0], ear_y[0], 0]) cube([e[1] - e[0], ear_y[1] - ear_y[0], ear_t]);
            translate([0, 0, pol_z[0]]) linear_extrude(pol_z[1] - pol_z[0]) {
                polygon(pol_left);
                translate([2 * mid_x, 0]) mirror([1, 0]) polygon(pol_left);
            }
        }
        for (i = [0 : pos - 1]) cavity(first_x + i * pitch);
        for (h = ear_hole) translate([h[0], h[1], -0.01]) cylinder(d = ear_hole_d, h = ear_t + 0.02);
    }
}

scale(in) housing();
