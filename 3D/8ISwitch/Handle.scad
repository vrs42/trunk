// PDP-8/I style switch lever (also used on TU56, TU10 and other
// peripherals).
// OpenSCAD reconstruction of Handle.skp (inches). Output is in mm.
//
// Axes: the pivot is the Y axis through the origin; the lever's two
// wings run along +X and -X; Z up (the finger side).
// Each wing is a hollow "roof" shape, open underneath: vertical sides,
// sloping roof faces and a flat top strip that rises toward the tip.
// The tips are arcs about the pivot. A hollow square stem hangs below
// the middle; short pins on the stem's sides are the pivot, and the
// side walls are cut away around them.

in = 25.4;
$fn = 64;

// ---- outside of the wings ----
half_w     = 0.281;              // sides at Y = +/-half_w
eave_z0    = 0.137;              // top of the sides at the middle ...
eave_slope = -0.1718;            // ... falling this much per inch outward
top_z0     = 0.188;              // flat top strip at the middle ...
top_slope  = 0.3202;             // ... rising this much per inch outward
roof_rise  = 2.208;              // roof faces: rise per inch inward from the sides
bottom_slope = -0.155;           // underside: Z = bottom_slope * |X|
tip_x      = 0.708;              // the tip: flat up to here ...
tip_r      = 0.7082;             // ... then an arc about the pivot

// ---- hollow inside the wings ----
in_half_w  = 0.218;              // 0.063" walls
in_eave_z0 = 0.1374;
in_eave_slope = -0.1739;
in_top_z0  = 0.126;              // (this line is also the top of the stem's hollow)
in_top_slope = 0.3143;
in_x0      = 0.24;               // hollow runs from here ...
in_tip_x   = 0.6457;             // ... to here, then an arc about the pivot:
in_tip_r   = 0.646;

// ---- stem below the middle ----
stem_x     = 0.24;               // outside: +/-stem_x by +/-stem_y
stem_y     = 0.173;
stem_corner = [0.072, 0.056];    // its corners are rounded (elliptical, as drawn)
stem_in    = [0.168, 0.117];     // hollow inside
stem_z     = -0.35;              // bottom

// ---- pivot ----
pin_d      = 0.0678;
pin_y      = 0.243;              // pins stick out from the stem sides to here
hub_r      = 0.0866;             // the sides are cut away around the pivot

function eave(x)    = eave_z0 + eave_slope * x;
function top(x)     = top_z0 + top_slope * x;
function in_eave(x) = in_eave_z0 + in_eave_slope * x;
function in_top(x)  = in_top_z0 + in_top_slope * x;

// A thin Y-Z slice at X = x of the roof shape: sides at +/-w up to
// eave height e, roof faces rising at roof_rise, flat top at height t.
module roof_slice(x, w, e, t) {
    ridge = w - (t - e) / roof_rise;   // half width of the flat top
    translate([x, 0, 0]) rotate([90, 0, 90]) linear_extrude(0.001)
        polygon([[-w, -1], [w, -1], [w, e], [ridge, t], [-ridge, t], [-w, e]]);
}

// a 2D shape in the X-Z plane, extruded along Y over +/-w
module across_y(w) {
    translate([0, w, 0]) rotate([90, 0, 0]) linear_extrude(2 * w) children();
}

// one wing's outside (X >= 0), including the middle up to X = 0
module wing_outside() {
    intersection() {
        // roof, sides and top: everything here varies linearly with X
        hull() {
            roof_slice(0, half_w, eave(0), top(0));
            roof_slice(tip_x + 0.1, half_w, eave(tip_x + 0.1), top(tip_x + 0.1));
        }
        // underside and tip, seen from the side
        across_y(half_w + 0.01) intersection() {
            polygon([[0, 0], [tip_x, bottom_slope * tip_x], [tip_x, 1], [0, 1]]);
            union() {
                circle(r = tip_r);
                translate([0, -1]) square([tip_x, 1 + sqrt(tip_r * tip_r - tip_x * tip_x)]);
            }
        }
    }
}

module wing_hollow() {
    intersection() {
        hull() {
            roof_slice(in_x0, in_half_w, in_eave(in_x0), in_top(in_x0));
            roof_slice(in_tip_x + 0.1, in_half_w, in_eave(in_tip_x + 0.1), in_top(in_tip_x + 0.1));
        }
        across_y(in_half_w) intersection() {
            translate([in_x0, -1]) square([in_tip_x - in_x0, 2]);
            union() {
                circle(r = in_tip_r);
                translate([0, -1]) square([in_tip_x, 1 + sqrt(in_tip_r * in_tip_r - in_tip_x * in_tip_x)]);
            }
        }
    }
}

module stem() {
    translate([0, 0, stem_z]) linear_extrude(-stem_z)
        hull() for (sx = [-1, 1], sy = [-1, 1])
            translate([sx * (stem_x - stem_corner[0]), sy * (stem_y - stem_corner[1])])
                scale(stem_corner) circle(r = 1);
}

module stem_hollow() {
    // up to the inner top line (it slopes up both ways from the middle)
    intersection() {
        translate([-stem_in[0], -stem_in[1], stem_z - 0.01]) cube([2 * stem_in[0], 2 * stem_in[1], 1]);
        across_y(stem_in[1] + 0.01)
            polygon([[-stem_in[0], stem_z - 0.01], [stem_in[0], stem_z - 0.01],
                     [stem_in[0], in_top(stem_in[0])], [0, in_top(0)],
                     [-stem_in[0], in_top(stem_in[0])]]);
    }
}

// the cut-away around the pivot in each side wall (|Y| > stem_y)
module hub_cut() {
    l = half_w + 0.05 - stem_y;
    for (s = [-1, 1]) translate([0, s * (stem_y + l / 2), 0])
        rotate([90, 0, 0]) linear_extrude(l, center = true)
            hull() {
                circle(r = hub_r);
                translate([0, -1]) circle(r = hub_r);
            }
}

module handle() {
    difference() {
        union() {
            wing_outside();
            mirror([1, 0, 0]) wing_outside();
            stem();
        }
        wing_hollow();
        mirror([1, 0, 0]) wing_hollow();
        stem_hollow();
        hub_cut();
    }
    // pivot pins, on each side of the stem
    for (s = [-1, 1]) translate([0, s * (stem_y + pin_y) / 2, 0])
        rotate([90, 0, 0]) cylinder(d = pin_d, h = pin_y - stem_y + 0.01, center = true);
}

scale(in) handle();
