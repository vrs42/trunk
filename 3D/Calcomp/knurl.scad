// Knurled knob for the Calcomp plotter.
// OpenSCAD reconstruction of knurl.skp (inches). Output is in mm.
//
// A short collar with an internal thread (27 per inch, right hand),
// then a knurled grip with a through bore. Modelled along Z (collar at
// the bottom) and turned at the end so the axis is Y, as drawn.

in = 25.4;

// ---- collar ----
collar_r = 0.4376;
collar_h = 0.225;
// internal thread: the bore's radius goes between these as you go along it
pitch      = 1 / 27;
thread_r   = [0.3865, 0.406];    // crest (inner), root (outer)
// one turn of the thread profile, along the axis, starting at a crest:
// crest flat, flank out, root flat, flank in (these add up to the pitch)
thread_seg = [0.0099, 0.0115, 0.0040, 0.0116];
thread_z   = [0.044, 0.2012];    // threaded length
thread_ph  = 0.0688;             // a crest starts here on the +X side
lead_in    = [0.428, 0.044];     // the mouth is coned out: radius at the end, length

// ---- grip ----
grip_h   = 0.935 - collar_h;
teeth    = 72;
knurl_r  = [0.4375, 0.456];      // root, tip
top_bevel = [0.447, 0.01];       // tips bevelled to this radius over this length at the top
relief   = [thread_r[1], 0.269]; // plain bore above the thread, up to here
bore_r   = 0.369;                // through bore in the grip

// thread profile: bore radius at axial position u (one period)
function tp(u) =
    let (v = u - pitch * floor(u / pitch),
         a = thread_seg[0], b = a + thread_seg[1], c = b + thread_seg[2])
    v < a ? thread_r[0] :
    v < b ? thread_r[0] + (v - a) / thread_seg[1] * (thread_r[1] - thread_r[0]) :
    v < c ? thread_r[1] :
            thread_r[1] - (v - c) / thread_seg[3] * (thread_r[1] - thread_r[0]);

// The bore's cross-section at height z: going round by angle a, the
// thread has risen a/360 of a pitch, so the radius there is the profile
// that far back down the axis.
function thread_section(z, ph = thread_ph, n = 360) =
    [for (i = [0 : n - 1]) let (a = 360 * i / n, r = tp(z - pitch * a / 360 - ph))
        r * [cos(a), sin(a)]];

// A threaded hole from z0 to z1, the profile phase set so that a crest
// starts at height ph on the +X side: that section, twisted one turn per
// pitch (right hand).
module thread_hole(z0 = thread_z[0], z1 = thread_z[1], ph = thread_ph) {
    h = z1 - z0;
    translate([0, 0, z0])
        linear_extrude(h, twist = -360 * h / pitch, slices = ceil(h / pitch * 72))
            polygon(thread_section(z0, ph));
}

// a knurled outline: n teeth between radii r[0] (root) and r[1] (tip)
module knurl_2d(r = knurl_r, n = teeth) {
    polygon([for (i = [0 : 2 * n - 1]) let (a = 45 + 180 * i / n)
        (i % 2 == 0 ? r[1] : r[0]) * [cos(a), sin(a)]]);
}

module knob() {
    difference() {
        union() {
            cylinder(r = collar_r, h = collar_h, $fn = 72);
            translate([0, 0, collar_h]) intersection() {
                linear_extrude(grip_h) knurl_2d();
                // bevel the tips at the top
                cylinder(r1 = knurl_r[1] + (knurl_r[1] - top_bevel[0]) / top_bevel[1] * (grip_h - top_bevel[1]),
                         r2 = top_bevel[0], h = grip_h, $fn = 144);
            }
        }
        translate([0, 0, -0.01]) cylinder(r1 = lead_in[0] + 0.01 * (lead_in[0] - thread_r[1]) / lead_in[1],
                                          r2 = thread_r[1], h = lead_in[1] + 0.01, $fn = 144);
        thread_hole();
        translate([0, 0, thread_z[1] - 0.001]) cylinder(r = relief[0], h = relief[1] - thread_z[1] + 0.001, $fn = 144);
        translate([0, 0, relief[1] - 0.01]) cylinder(r = bore_r, h = 1, $fn = 96);
    }
}

// turn the Z axis into Y, as drawn
scale(in) rotate([-90, 0, 0]) knob();
