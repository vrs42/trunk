// Full-size PDP-8/I front panel bezel.
// OpenSCAD reconstruction of Bezel.skp (inches). Output is in mm.
//
// Axes: X across the panel (0 .. 19), Y from the front edge (0) to the
// back (9.1375), Z up; the top (Z = 1.125) is the visible face.
// The bezel is a box frame:
//   - a top frame with two windows: the lamp/register window (back) and
//     the switch window (front), separated by a bar;
//   - under it, a plate holding the window glass on a ledge, and a
//     raised frame around the switch window;
//   - a lip along the front, a skirt hanging below the back wall, a rib
//     under the bar, two tabs and eight standoffs for mounting.

in = 25.4;
$fn = 48;

// ---- overall ----
width   = 19;
depth   = 9.1375;
height  = 1.125;
wall    = 0.2;      // left, right and front walls
back_y  = 8.95;     // inside face of the back wall
// The front face leans back slightly: Y at the bottom and at the top.
front_y = [-0.05, 0.0125];

// ---- top frame, Z top_z .. height ----
top_z      = 1.0;
bar_y      = [2.7, 2.8875];   // bar between the two windows
top_back_y = 8.8625;          // the top frame overhangs the back wall

// ---- plate under the top frame, Z plate_z .. top_z ----
plate_z    = 0.8;
glass_x    = [0.3875, 18.6125];  // opening under the lamp window ...
glass_y    = [3.075, 8.7625];
glass_r    = 0.125;              // ... with rounded corners
switch_x   = [3.45, 18.2];       // switch window opening (front);
switch_edge_r = 0.03125;         // its two ends are rounded over at the top
// two round holes in the plate, left of the switch window
knob_d     = 0.75;
knobs      = [[1.075, 0.95], [1.075, 1.95]];

// ---- raised frame around the switch window, Z ledge_z .. ledge_top ----
ledge_z    = 0.5625;
ledge_top  = 0.8125;
ledge_x    = [3.225, 18.8];
ledge_open_y = [0.7, 2.2];       // the opening below the ledge is narrower

// ---- rib under the bar ----
rib_y      = [2.7625, 2.95];
rib_left_x = [wall, 1.575];      // full height at the left end
rib_z      = 0.3;                // elsewhere it starts this high

// ---- open bay at the left (nothing below the plate) ----
bay_x      = [1.575, 3.225];

// ---- front lip ----
lip_y      = -0.425;
lip_top    = 0.975;
// its ends slope: X at the bottom and at the top, each end
lip_left_x  = [0.375, 0.5];
lip_right_x = [18.75, 18.625];

// ---- skirt below the back wall ----
skirt_x    = [0.75, 18.25];
skirt_z    = -1.3125;
skirt_holes  = [[3.75, -0.8125, 0.25], [14.625, -0.8125, 0.25],      // [x, z, d]
                [4.8125, -0.5625, 0.0625], [17.125, -0.5625, 0.0625]];

// ---- slot through the right end, Z slot_z ----
slot_z     = [0.625, 0.8];
slot_back_x = 18.5625;           // it also cuts the back wall from here
slot_end   = [[18.8, 2.8875], [19, 2.3875]];   // slanted front end

// ---- mounting tabs, hanging below the rib ----
tab_xs     = [[6.1875, 6.8125], [14.125, 14.75]];
tab_y      = [2.2, 3.95];
tab_z      = [0.1437, 0.3];
tab_hole_d = 0.2;
tab_hole_y = 3.7;

// ---- standoffs under the switch ledge ----
post_d     = 0.375;
post_z     = -0.375;
post_xs    = [4.25, 10.25, 11.25, 17.25];
post_ys    = [0.5125, 2.5762];
post_hole_d = 0.0625;   // tap drill, this deep:
post_hole_l = 0.375;

// ---- small pins and holes at the left end ----
pin_d      = 0.125;
pin_x      = 0.75;
pin_z      = 0.25;
pin_l      = [0.25, 0.1875];     // front pin, back pin
lip_hole_d = 0.0625;             // into the front lip, at pin_x/pin_z ...
lip_hole_l = 0.375;
lip_hole2  = [18, 0.6];          // ... and one near the right end [x, z]
lip_hole2_d = 0.125;
lip_hole2_l = 0.425;

// a box given its X, Y and Z ranges
module span(x, y, z) {
    translate([x[0], y[0], z[0]]) cube([x[1] - x[0], y[1] - y[0], z[1] - z[0]]);
}

// material to remove to round a convex edge along +Y, of radius r, where
// the edge runs along the Y axis with the solid at -X and -Z
module round_over(r, l) {
    translate([0, -0.01, 0]) rotate([-90, 0, 0]) linear_extrude(l + 0.02)
        difference() {
            translate([-r, -0.01]) square([r + 0.01, r + 0.01]);
            translate([-r, r]) circle(r = r);
        }
}

module rounded_rect(x, y, r) {
    hull() for (px = [x[0] + r, x[1] - r], py = [y[0] + r, y[1] - r])
        translate([px, py]) circle(r = r);
}

// a 2D shape in the Y-Z plane, extruded along X
module along_x(x) {
    translate([x[0], 0, 0]) rotate([90, 0, 90]) linear_extrude(x[1] - x[0]) children();
}

module front_wall() {
    along_x([0, width])
        polygon([[front_y[0], 0], [front_y[1], height], [wall, height], [wall, 0]]);
}

module lip() {
    // drawn in X-Z (sloped ends), extruded along Y into the front wall
    translate([0, lip_y, 0]) rotate([90, 0, 0]) mirror([0, 0, 1])
        linear_extrude(-lip_y + 0.1)
            polygon([[lip_left_x[0], 0], [lip_right_x[0], 0],
                     [lip_right_x[1], lip_top], [lip_left_x[1], lip_top]]);
}

module top_frame() {
    difference() {
        span([0, width], [wall, depth], [top_z, height]);   // front edge is the front wall
        span([wall, width - wall], [wall, bar_y[0]], [top_z - 1, height + 1]);
        span([wall, width - wall], [bar_y[1], top_back_y], [top_z - 1, height + 1]);
    }
}

module plate() {
    translate([0, 0, plate_z]) linear_extrude(top_z - plate_z) difference() {
        translate([wall, wall]) square([width - 2 * wall, back_y - wall]);
        rounded_rect(glass_x, glass_y, glass_r);
        translate([switch_x[0], wall - 1]) square([switch_x[1] - switch_x[0], bar_y[0] - wall + 1]);
        for (k = knobs) translate(k) circle(d = knob_d);
    }
}

module switch_ledge() {
    difference() {
        span(ledge_x, [0, rib_y[0]], [ledge_z, ledge_top]);
        span(switch_x, ledge_open_y, [ledge_z - 1, ledge_top + 1]);
    }
}

module tabs() {
    for (tx = tab_xs) {
        span(tx, tab_y, tab_z);                      // the tab itself
        span(tx, [tab_y[0], rib_y[1]], [tab_z[1], ledge_top]);   // web up to the ledge
    }
}

module posts() {
    for (x = post_xs, y = post_ys)
        translate([x, y, post_z]) cylinder(d = post_d, h = ledge_z - post_z);
}

module pins() {
    translate([pin_x, wall, pin_z]) rotate([-90, 0, 0]) cylinder(d = pin_d, h = pin_l[0]);
    translate([pin_x, back_y, pin_z]) rotate([90, 0, 0]) cylinder(d = pin_d, h = pin_l[1]);
}

module solid() {
    front_wall();
    lip();
    span([0, wall], [0, depth], [0, height]);                 // left wall
    span([width - wall, width], [0, depth], [0, height]);     // right wall
    span([0, width], [back_y, depth], [0, height]);           // back wall
    span(skirt_x, [back_y, depth], [skirt_z, 0]);             // skirt
    top_frame();
    plate();
    switch_ledge();
    span(rib_left_x, rib_y, [0, plate_z]);
    span([ledge_x[0], width - wall], rib_y, [rib_z, plate_z]);
    // the bar's front edge, from the ledge up to the top frame
    span(switch_x, [bar_y[0], rib_y[0]], [ledge_top, top_z]);
    tabs();
    posts();
    pins();
}

module cuts() {
    // open bay at the left: front wall, lip and rib cut away below the plate
    span(bay_x, [lip_y - 1, rib_y[1]], [-1, plate_z]);
    // slot through the right end
    translate([0, 0, slot_z[0]]) linear_extrude(slot_z[1] - slot_z[0])
        polygon([slot_end[0], slot_end[1], [width + 1, slot_end[1][1]], [width + 1, depth + 1],
                 [slot_back_x, depth + 1], [slot_back_x, back_y], [slot_end[0][0], back_y]]);
    // holes
    for (h = skirt_holes) translate([h[0], back_y - 0.1, h[1]]) rotate([-90, 0, 0])
        cylinder(d = h[2], h = depth - back_y + 0.2, $fn = h[2] > 0.1 ? 48 : 16);
    // round over the top edges at the ends of the switch window
    translate([switch_x[0], wall, top_z]) round_over(switch_edge_r, bar_y[0] - wall);
    translate([switch_x[1], wall, top_z]) mirror([1, 0, 0]) round_over(switch_edge_r, bar_y[0] - wall);
    for (tx = tab_xs) translate([(tx[0] + tx[1]) / 2, tab_hole_y, tab_z[0] - 0.01])
        cylinder(d = tab_hole_d, h = tab_z[1] - tab_z[0] + 0.02);
    for (x = post_xs, y = post_ys) translate([x, y, post_z - 0.01])
        cylinder(d = post_hole_d, h = post_hole_l + 0.01, $fn = 16);
    translate([pin_x, lip_y - 0.01, pin_z]) rotate([-90, 0, 0])
        cylinder(d = lip_hole_d, h = lip_hole_l + 0.01, $fn = 16);
    translate([lip_hole2[0], lip_y - 0.01, lip_hole2[1]]) rotate([-90, 0, 0])
        cylinder(d = lip_hole2_d, h = lip_hole2_l + 0.01, $fn = 24);
}

module bezel() {
    difference() {
        solid();
        cuts();
    }
}

scale(in) bezel();
