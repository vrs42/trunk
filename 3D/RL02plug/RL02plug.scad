// RL01/RL02 (and RK06/RK07) unit select plug, drives 0-7
// OpenSCAD reconstruction of 0.skp ... 7.skp, from their COLLADA exports
// (inches). Output is in mm. Each n.scad just calls plug(n).
//
// The eight plugs are identical apart from the number engraved on the
// front and the keying on the two fingers at the back.
//
// Axes match the original: X = across the face, Z = up the face,
// Y = from the front face (Y=0) back toward the drive.
// Print in something translucent (nylon): a lamp shines through it.

in = 25.4;
$fn = 48;

// ---- body: a rounded square tube, closed at the front ----
w      = 39/64;    // 0.6094 square
edge_r = 1/16;     // rounding of the four long edges
wall   = 5/64;     // 0.0781 walls; the cavity is wall..w-wall (0.5292 / 0.5312
x_in   = [wall, 0.5292];   //  as drawn, so the walls differ by a few
z_in   = [wall, 0.5312];   //  thousandths)
y_long  = 0.8741;  // end of the longer wall sections
y_short = 0.796;   // end of the shorter wall sections

// The walls stop at two depths. These parts run on to y_long:
//   the left wall above z = 0.1562, the right wall below z = 0.4531,
//   and the top wall left of x = 0.4531.
left_cut  = 0.1562;
right_cut = 0.4531;
top_cut   = 0.4531;

// ---- latch: a tongue in the bottom wall with a bump underneath ----
y_bottom_end = 0.6866;         // the bottom wall stops here, between the side walls
slot_x  = [[0.1875, 0.25], [0.3594, 0.4219]];  // the two slots either side of the tongue
slot_y0 = 0.421;               // slots start here and run out the back of the wall
bump_x  = [0.2812, 0.3281];
bump_h  = 0.0223;              // how far the bump stands below the bottom
bump_y  = [0.4366, 0.4991, 0.6085, 0.671];  // ramp up, flat, ramp down

// ---- tab on the top, at the back ----
tab_x = [0.2314, 0.3936];
tab_y_end = 1.2178;

// ---- keying fingers, one each side ----
// Each finger is a centre bar with a contact pad above and below it; each
// pad is short or long. A thin rib runs along the outside of each finger.
finger_end = 1.2491;           // the centre bar reaches here
bar_z   = [0.2679, 0.3402];
pad_z   = [0.2257, 0.382];     // outer edges of the lower and upper pads
rib_z   = [0.2891, 0.3194];
rib_t   = 1/32;                // the rib is the outer 1/32" of the finger
pad_short = 1.0303;            // where a short pad ends
pad_long  = 1.2178;            // where a long pad ends
pad_fixed = 1.1397;            // the right finger's lower pad is the same on all plugs
chamfer   = 1/32;              // pad ends slope in toward the bar over this length

// ---- lettering, engraved into the front ----
engrave    = 0.0101;           // depth
font       = "Liberation Serif";
digit_h    = 0.30;             // height of the drive number
digit_z    = 0.2079;           // its bottom edge
label      = "READY";
label_box  = [0.4246, 0.104];  // size of the READY lettering
label_z    = 0.047;            // its bottom edge
text_x     = 0.302;            // the lettering is centred on this line

module rounded_square() {
    offset(r = edge_r) offset(delta = -edge_r) square([w, w]);
}

// a shape in the X-Z plane, extruded from y0 back to y1
module xz(y0, y1) {
    translate([0, y1, 0]) rotate([90, 0, 0]) linear_extrude(y1 - y0) children();
}

module body() {
    intersection() {
        xz(0, y_long) rounded_square();
        difference() {
            union() {
                xz(0, y_short) square([w, w]);
                // the parts that run on to y_long
                xz(y_short - 0.001, y_long) {
                    translate([0, left_cut]) square([wall, w - left_cut]);
                    translate([x_in[1], 0]) square([w - x_in[1], right_cut]);
                    translate([0, z_in[1]]) square([top_cut, w - z_in[1]]);
                }
            }
            // the cavity, open at the back
            xz(wall, y_long + 1) translate([x_in[0], z_in[0]])
                square([x_in[1] - x_in[0], z_in[1] - z_in[0]]);
            // the bottom wall stops short between the side walls
            xz(y_bottom_end, y_long + 1) translate([x_in[0], -1])
                square([x_in[1] - x_in[0], 1 + wall]);
            // slots either side of the latch tongue
            for (s = slot_x)
                xz(slot_y0, y_long + 1) translate([s[0], -1]) square([s[1] - s[0], 1 + wall]);
        }
    }
}

module latch_bump() {
    translate([bump_x[0], 0, 0]) rotate([90, 0, 90])
        linear_extrude(bump_x[1] - bump_x[0])
            polygon([[bump_y[0], 0], [bump_y[1], -bump_h], [bump_y[2], -bump_h], [bump_y[3], 0]]);
}

module top_tab() {
    translate([tab_x[0], y_long - 0.001, z_in[1]])
        cube([tab_x[1] - tab_x[0], tab_y_end - y_long + 0.001, w - z_in[1]]);
}

// one finger's profile in Y-Z, with the lower and upper pads ending at the
// given depths; extruded along X between x0 and x1
module finger(x0, x1, lower_end, upper_end) {
    translate([x0, 0, 0]) rotate([90, 0, 90]) linear_extrude(x1 - x0) {
        translate([y_long - 0.001, bar_z[0]])
            square([finger_end - y_long + 0.001, bar_z[1] - bar_z[0]]);
        polygon([[y_long - 0.001, pad_z[0]], [lower_end, pad_z[0]],
                 [lower_end + chamfer, bar_z[0]], [y_long - 0.001, bar_z[0]]]);
        polygon([[y_long - 0.001, pad_z[1]], [upper_end, pad_z[1]],
                 [upper_end + chamfer, bar_z[1]], [y_long - 0.001, bar_z[1]]]);
    }
}

module ribs() {
    for (x = [0, w - rib_t])
        translate([x, y_long - 0.001, rib_z[0]])
            cube([rib_t, finger_end - y_long + 0.001, rib_z[1] - rib_z[0]]);
}

// keying: bit 0 = right finger upper pad, bit 1 = left lower, bit 2 = left upper
function pad(n, bit) = (floor(n / pow(2, bit)) % 2 == 1) ? pad_long : pad_short;

module fingers(n) {
    finger(rib_t, wall, pad(n, 1), pad(n, 2));                // left
    finger(x_in[1], w - rib_t, pad_fixed, pad(n, 0));         // right
    ribs();
}

module lettering(n) {
    xz(-0.01, engrave) {
        translate([text_x, digit_z])
            resize([0, digit_h], auto = true)
                text(str(n), font = font, halign = "center", valign = "bottom");
        translate([text_x, label_z])
            resize(label_box)
                text(label, font = font, halign = "center", valign = "bottom");
    }
}

module plug(n) {
    scale(in) difference() {
        union() {
            body();
            latch_bump();
            top_tab();
            fingers(n);
        }
        lettering(n);
    }
}
