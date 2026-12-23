// Parts for the Calcomp pen holder attempts (PenHolder, PenHolder+,
// HPPenHolder). Reconstructed from the .skp files (inches); the
// assembly files scale to mm.
//
// Most parts are turned: each module builds its part along +Z, centred
// on the Z axis, and place() stands it on the drawing's Y axis at the
// position it has in the .skp files. (place() turns model Z into Y and
// model Y into -Z.)

use <knurl.scad>      // knob(), thread_hole(), knurl_2d()
use <SpacePen.scad>   // pen()

$fn = 72;

module place(x, y) { translate([x, y, 0]) rotate([-90, 0, 0]) children(); }

// a turned part from its outline, as [radius, Z] points
module turned(outline) { rotate_extrude() polygon(outline); }

// ---------------------------------------------------------------------
// Threaded ring: the same 27 TPI thread as the knob's, as a ring that
// is all thread (between the thread's crest and root radii).
ring_h  = 0.2255;
ring_ph = 0.0248;     // a crest starts this far up on the +X side

module thread_ring() {
    difference() {
        cylinder(r = 0.406, h = ring_h);
        thread_hole(-0.01, ring_h + 0.01, ring_ph);
    }
}

// ---------------------------------------------------------------------
// Sleeve: a knurled cup with a tube standing up in the middle, on a
// stem with a cross hole for a pin.
sleeve_knurl  = [0.4375, 0.456];   // 72 teeth, like the knob
sleeve_top    = 1.75;
cup_floor     = 0.11;
cup_bore      = 0.369;
center_tube   = [0.2175, 0.235];   // the middle tube: bore, outside
stem          = [0.369, -1.05];    // radius, bottom
stem_cbore    = [0.235, -0.47];    // counterbore from the bottom, up to here
cross_hole    = [0.07, -0.64];     // radius, height

module sleeve() {
    difference() {
        union() {
            linear_extrude(sleeve_top) knurl_2d(sleeve_knurl, 72);
            translate([0, 0, stem[1]]) cylinder(r = stem[0], h = -stem[1] + 0.01, $fn = 24);
        }
        // the cup, leaving the middle tube
        difference() {
            translate([0, 0, cup_floor]) cylinder(r = cup_bore, h = 2, $fn = 24);
            cylinder(r = center_tube[1], h = 3, $fn = 24);
        }
        translate([0, 0, stem_cbore[1]]) cylinder(r = center_tube[0], h = 3, $fn = 24);
        translate([0, 0, stem[1] - 0.01]) cylinder(r = stem_cbore[0], h = stem_cbore[1] - stem[1] + 0.01, $fn = 24);
        translate([0, 0, cross_hole[1]]) rotate([0, 90, 0]) cylinder(r = cross_hole[0], h = 1, center = true, $fn = 24);
    }
}

// ---------------------------------------------------------------------
// Spool: a thin tube with two flanges; the tube tapers slightly.
module spool() {
    difference() {
        turned([[0.182, 0], [0.192, 0], [0.1903, 0.49], [0.34, 0.49], [0.34, 0.5],
                [0.19, 0.5], [0.187, 1.48], [0.34, 1.48], [0.34, 1.5], [0.182, 1.5]]);
        // two small square holes in the lower flange (as drawn)
        for (x = [-0.32, 0.212]) translate([x - 0.01, -0.01, 0.48]) cube([0.02, 0.02, 0.03]);
    }
}

// ---------------------------------------------------------------------
// Cap for the end of the space pen.
module pen_cap() {
    turned([[0, 0], [0.0899, 0], [0.0949, 0.01], [0.0949, 0.39], [0.0899, 0.4], [0, 0.4]]);
}

// ---------------------------------------------------------------------
// Box: end plates and side plates around a round core, with a bore
// through for the stem tube. Seen down its axis, the block runs
// box_x across and +/-box_y; the bore is off centre by bore_x.
box_x      = [-0.25, 0.31];
box_y      = 0.34;
box_l      = 1.16;
box_wall   = 0.06;          // end plates and side plates
core_r     = 0.28;          // the core, flattened at +/-core_flat
core_flat  = 0.2705;
box_bore   = [0.15, 0.03];  // radius, offset in X
lug_r      = 0.03;          // two small lugs on the -X edge of the first end plate
lugs       = [[-0.28, 0.04], [-0.28, 0.11]];

module box() {
    difference() {
        union() {
            for (z = [0, box_l - box_wall])
                translate([box_x[0], -box_y, z]) cube([box_x[1] - box_x[0], 2 * box_y, box_wall]);
            for (s = [-1, 1])
                translate([box_x[0], s > 0 ? box_y - box_wall : -box_y, 0])
                    cube([box_x[1] - box_x[0], box_wall, box_l]);
            linear_extrude(box_l) intersection() {
                translate([box_bore[1], 0]) circle(r = core_r);
                translate([box_x[0], -core_flat]) square([1, 2 * core_flat]);
            }
            for (l = lugs) translate([l[0], l[1], 0]) cylinder(r = lug_r, h = box_wall, $fn = 24);
        }
        translate([box_bore[1], 0, -0.01]) cylinder(r = box_bore[0], h = box_l + 0.02, $fn = 24);
    }
}

// The tube that goes through the box.
module stem_tube() {
    difference() {
        cylinder(r = 0.145, h = 1.35, $fn = 24);
        translate([0, 0, -0.01]) cylinder(r = 0.125, h = 1.37, $fn = 24);
    }
}

// ---------------------------------------------------------------------
// A plain tube, closed down to a small hole at the bottom.
module small_tube() {
    turned([[0.06, 0], [0.12, 0], [0.12, 1.742], [0.1, 1.742], [0.1, 0.05], [0.06, 0.05]]);
}

// ---------------------------------------------------------------------
// PenHolder's felt-pen dummy: a pointed tip, a body and a flange.
module felt_pen() {
    turned([[0, 0], [0.018, 0], [0.04, 0.045], [0.04, 0.09], [0.07, 0.09], [0.07, 0.17],
            [0.088, 0.205], [0.128, 0.39], [0.128, 0.47], [0.17, 0.47], [0.226, 0.65],
            [0.226, 1.09], [0.326, 1.09], [0.326, 1.17], [0.226, 1.17], [0.226, 1.73], [0, 1.73]]);
}

// PenHolder+'s version: the body and flange only (it starts at Z = 0.65,
// as drawn), and a collar that fits over the flange.
module felt_pen_body() {
    turned([[0, 0.65], [0.226, 0.65], [0.226, 1.09], [0.326, 1.09], [0.326, 1.17],
            [0.226, 1.17], [0.226, 1.73], [0, 1.73]]);
}
module felt_pen_collar() {
    turned([[0.236, 1.05], [0.356, 1.05], [0.356, 1.17], [0.336, 1.17], [0.336, 1.08], [0.236, 1.08]]);
}

// ---------------------------------------------------------------------
// HP pen tube: a tube with a flange at the bottom (with an internal
// groove) and an end at the top. top: "wall" closes it down to a small
// hole, "flange" adds an outer flange too, "open" leaves it open.
// half: 0 = whole, -1 / +1 = only the half on that side of model Y = 0
// (a top flange stays whole, as drawn).
module hp_tube(top_z, top = "wall", half = 0) {
    outline = concat(
        [[0.231, 1.06], [0.361, 1.06], [0.361, 1.21], [0.261, 1.21]],
        top == "open"   ? [[0.261, top_z - 0.03], [0.361, top_z - 0.03], [0.361, top_z], [0.231, top_z]] :
        top == "flange" ? [[0.261, top_z - 0.03], [0.361, top_z - 0.03], [0.361, top_z],
                           [0.061, top_z], [0.061, top_z - 0.03], [0.231, top_z - 0.03]] :
                          [[0.261, top_z], [0.061, top_z], [0.061, top_z - 0.03], [0.231, top_z - 0.03]],
        [[0.231, 1.18], [0.331, 1.18], [0.331, 1.09], [0.231, 1.09]]);
    intersection() {
        turned(outline);
        if (half != 0) union() {
            translate([-1, half > 0 ? 0 : -1, 0]) cube([2, 1, 10]);
            if (top == "flange") translate([-1, -1, top_z - 0.03]) cube([2, 2, 1]);
        }
    }
}

// Knurled sleeve for the HP holder.
module hp_knurl_sleeve() {
    difference() {
        linear_extrude(6.37 - 4.4434) knurl_2d([0.4816, 0.502], 72);
        translate([0, 0, -0.01]) cylinder(r = 0.45, h = 2);
    }
}

// Adapter for the HP holder (the drawing is incomplete here: the bore
// is only drawn part way): a tube with a cross pin.
module hp_adapter() {
    difference() {
        cylinder(r = 0.406, h = 1.156, $fn = 24);
        translate([0, 0, -0.01]) cylinder(r = 0.2587, h = 1.2, $fn = 24);
        translate([0, 0, 0.4513]) rotate([0, 90, 0]) cylinder(r = 0.077, h = 1, center = true, $fn = 24);
    }
    translate([0, 0, 0.4513]) rotate([0, 90, 0]) cylinder(r = 0.077, h = 0.8808, center = true, $fn = 24);
}

// ---------------------------------------------------------------------
// The parts the three sets share, where the .skp files put them.
module common_parts() {
    place(-1, -0.225) knob();
    place(-1, -1.4745) thread_ring();
    place(0, 0) sleeve();
    place(1, 0) spool();
    place(1.905, 0) pen();
    place(1.905, 3.5326) pen_cap();
    place(2.875, 0) box();
    place(2.905, -0.5) stem_tube();
    place(3.068, 2.0) small_tube();
}
