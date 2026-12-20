// Rack trim-panel bracket (clip), in all its versions
// OpenSCAD reconstruction of the bracket-*.skp drawings, from their COLLADA
// exports (inches). Output is in mm. Each bracket-*.scad calls one module
// from here.
//
// Axes match the original: X = along the bracket, Z = up, and the trim
// panel sits on the front face (Y = 0, or Y = 0.125 for the thick version).
// The pins that go into the rack point back, toward -Y.
// If printed in ABS, treat with acetone for strength.

in = 25.4;
$fn = 48;

// ---- the bar ----
bar_len   = 4.5;
bar_h     = 0.625;
strip_back = -0.125;        // back face of the strip; the front is at y = 0
thick_extra = 0.125;        // the thick version adds this much to the front
block_len = 0.915;          // end blocks, at each end, behind the strip
block_back = -0.3125;       // back face of the end blocks (where the pins are)
block_h   = 0.375;          // end blocks are this tall, from the bottom

// ---- holes ----
small_hole_d = 0.14;        // through each end block
small_hole_x = [0.258, 4.242];
small_hole_z = 0.195;
big_hole_d   = 0.438;       // through the middle of the strip
big_hole_x   = 2.425;
mid_z        = 0.2825;      // height of the big hole, barbs and screw holes
screw_x      = [1.109, 3.391];  // barbs or screw holes
screw_d      = 0.218;       // screw clearance at the front face
sink_d       = 0.384;       // countersink at the back of the strip

// ---- pins that go into the rack ----
pin_x = [0.6365, 3.844];
pin_z = 0.195;
// ball pin (barbs, thick and screws versions)
ball_shank_d = 0.188;
ball_d       = 0.25;
ball_reach   = 0.3258;      // from the back of the end block to the ball's centre
// slotted pin (new and oriented versions): rounded end, split down the middle
spin_d       = 0.25;
spin_reach   = 0.327;       // straight part beyond the end block; then a domed end
slot_w       = 0.0328;
slot_len     = 0.286;       // measured back from the tip

// ---- barbs on the front (they grip the trim panel) ----
// half of a round barb: a short stem, a shoulder, then a taper
barb_stem_r = 0.11;
barb_stem_l = 0.1;
barb_r      = 0.13;
barb_tip_r  = 0.033;
barb_l      = 0.34;         // taper length

// ---- loose pins for the print-oriented version ----
socket_d     = 0.26;        // hole through the end block for the pin
head_sq      = 0.3076;      // square pocket for the pin head, in the front face
head_depth   = 0.0625;
head_size    = 0.2995;      // the pin's square head (fits the pocket)
loose_pin_x  = [0.1497, 3.357];  // where the loose pins lie on the plate
pin_gap      = 0.1331;      // between the bracket and the pin heads

// ===================================================================

// round hole along Y through everything at (x, z)
module y_hole(x, z, d) {
    translate([x, 1, z]) rotate([90, 0, 0]) cylinder(d = d, h = 2);
}

module bar(front) {
    // strip, full height
    translate([0, strip_back, 0]) cube([bar_len, front - strip_back, bar_h]);
    // end blocks
    for (x = [0, bar_len - block_len])
        translate([x, block_back, 0]) cube([block_len, front - block_back, block_h]);
}

// ball pin pointing along -Y from the origin
module ball_pin() {
    rotate([90, 0, 0]) cylinder(d = ball_shank_d, h = ball_reach);
    translate([0, -ball_reach, 0]) sphere(d = ball_d);
}

// slotted pin pointing along -Y from the origin, 'reach' long before the dome
module slotted_pin(reach) {
    difference() {
        union() {
            rotate([90, 0, 0]) cylinder(d = spin_d, h = reach);
            translate([0, -reach, 0]) sphere(d = spin_d);
        }
        tip = reach + spin_d/2;
        translate([-slot_w/2, -tip - 0.01, -1]) cube([slot_w, slot_len + 0.01, 2]);
    }
}

// half a barb, keeping the side toward 'side' (-1 = -X, +1 = +X)
module barb(side) {
    intersection() {
        rotate([-90, 0, 0]) {
            cylinder(r = barb_stem_r, h = barb_stem_l + 0.001);
            translate([0, 0, barb_stem_l])
                cylinder(r1 = barb_r, r2 = barb_tip_r, h = barb_l);
        }
        translate([side < 0 ? -1 : 0, -0.01, -1]) cube([1, 1, 2]);
    }
}

// screw hole: clearance hole with a countersink at the back of the strip
module screw_hole(x, front) {
    y_hole(x, mid_z, screw_d);
    translate([x, front, mid_z]) rotate([90, 0, 0])
        cylinder(d1 = screw_d, d2 = sink_d, h = front - strip_back + 0.001);
}

// pin = "ball", "slotted" or "socket"; front = "barbs" or "screws"
module bracket(thick = false, front = "barbs", pin = "ball") {
    f = thick ? thick_extra : 0;
    difference() {
        union() {
            bar(f);
            if (pin != "socket")
                for (x = pin_x) translate([x, block_back + 0.001, pin_z])
                    if (pin == "ball") ball_pin(); else slotted_pin(spin_reach + 0.001);
            if (front == "barbs")
                for (i = [0, 1]) translate([screw_x[i], f - 0.001, mid_z]) barb(i == 0 ? -1 : 1);
        }
        for (x = small_hole_x) y_hole(x, small_hole_z, small_hole_d);
        y_hole(big_hole_x, mid_z, big_hole_d);
        if (front == "screws") for (x = screw_x) screw_hole(x, f);
        if (pin == "socket") for (x = pin_x) {
            y_hole(x, pin_z, socket_d);
            translate([x - head_sq/2, f - head_depth, pin_z - head_sq/2])
                cube([head_sq, head_depth + 0.01, head_sq]);
        }
    }
}

// a loose pin lying on its side: square head at y = 0, pin running along -Y
module loose_pin() {
    translate([-head_size/2, -head_depth, -head_size/2]) cube([head_size, head_depth, head_size]);
    translate([0, -head_depth + 0.001, 0])
        slotted_pin(block_back * -1 - head_depth + spin_reach + 0.001);
}

// the slotted-pin bracket laid flat (front face down) with its two pins
// beside it, all ready to print
module oriented_set() {
    rotate([-90, 0, 0]) bracket(front = "screws", pin = "socket");
    for (x = loose_pin_x)
        translate([x, -pin_gap, head_size/2]) loose_pin();
}
