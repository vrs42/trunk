// Box for the Raspberry Pi Zero W and the Flip-Chip tester.
// OpenSCAD reconstruction of TesterBox0w.skp (inches). Output is in mm.

in = 25.4;
$fn = 48;

box_w    = 6;        // square, X and Y
box_h    = 1;
corner_r = 0.1;      // outside corners
wall     = 0.09;
floor_t  = 0.125;

// screw posts in the four inside corners: a square, rounded on its
// inner corner, with a hole down to the floor
corner_post   = 0.25;    // reaches this far in from the outside
corner_post_r = 0.1;     // rounding of the inner corner
corner_hole   = [0.15, 0.12];   // [centre in from the outside, diameter]

// two square posts for the lid, full height
lid_post   = 0.25;
lid_posts  = [[3, 1], [3, 5]];
lid_hole_d = 0.12;

// Raspberry Pi Zero W mounting: two square posts and two bosses on the
// +X wall, 0.5" tall, at the Pi's hole pattern
pi_h       = 0.5;
pi_hole_d  = 0.1;
pi_post    = 0.25;
pi_posts   = [[4.882, 1.8585], [4.882, 4.1415]];
pi_bosses  = [[5.785, 1.8585], [5.785, 4.1415]];   // round toward the inside

// opening in the +X wall, between the two bosses
slot_y = [1.9835, 4.0165];
slot_z = [0.251, 0.61];

module rounded_square(w, r) {
    offset(r) offset(-r) square(w);
}

module at_corners() {
    for (x = [0, 1], y = [0, 1])
        translate([x * box_w, y * box_w]) scale([1 - 2 * x, 1 - 2 * y]) children();
}

module corner_post_2d() {
    c = corner_hole[0];
    difference() {
        union() {
            square([corner_post, c]);
            square([c, corner_post]);
            translate([c, c]) circle(r = corner_post_r);
        }
        translate([c, c]) circle(d = corner_hole[1]);
    }
}

module square_post(c, s, h, hole_d) {
    translate([0, 0, floor_t - 0.01]) linear_extrude(h - floor_t + 0.01)
        translate(c) difference() {
            square(s, center = true);
            circle(d = hole_d);
        }
}

module tester_box() {
    difference() {
        linear_extrude(box_h) rounded_square(box_w, corner_r);
        translate([wall, wall, floor_t]) cube([box_w - 2 * wall, box_w - 2 * wall, box_h]);
        translate([box_w - wall - 0.01, slot_y[0], slot_z[0]])
            cube([wall + 0.02, slot_y[1] - slot_y[0], slot_z[1] - slot_z[0]]);
    }
    translate([0, 0, floor_t - 0.01]) linear_extrude(box_h - floor_t + 0.01) at_corners() corner_post_2d();
    for (p = lid_posts) square_post(p, lid_post, box_h, lid_hole_d);
    for (p = pi_posts) square_post(p, pi_post, pi_h, pi_hole_d);
    for (p = pi_bosses)
        translate([0, 0, floor_t - 0.01]) linear_extrude(pi_h - floor_t + 0.01)
            difference() {
                hull() {
                    translate(p) circle(d = pi_post);
                    translate([box_w - wall, p[1] - pi_post / 2]) square([0.01, pi_post]);
                }
                translate(p) circle(d = pi_hole_d);
            }
}

scale(in) tester_box();
