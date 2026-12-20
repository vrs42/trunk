// PDP-8/A multi-slot card guide ("8AGuide2")
// OpenSCAD reconstruction of 8AGuide2.skp, from its COLLADA export (inches).
// Output is in mm. Uses the snap clip from 8AGuide.scad.
//
// Axes match the original: X = through the backplate (fins toward +X,
// clips toward -X), Y = along the guide, Z = up the backplate.
// A 1.919" x 0.5" backplate with fins forming four card slots on a
// 0.5" pitch.

use <8AGuide.scad>

in = 25.4;
$fn = 96;

// ---- backplate ----
plate_t = 0.04;        // thickness (X 0..plate_t)
plate_l = 1.919;       // along Y
seg_h   = 0.5;         // height of one segment along Z

// ---- fins (card slots are the gaps between them) ----
fin_depth  = 0.125;    // beyond the backplate, so fins reach X = 0.165
slot_pitch = 0.5;
fin_w      = 0.417;    // fin width; slots are 0.083" (0.5 - 0.417)
fin_y0     = -0.0405;  // centre of the first fin (cut off by the end of the plate)
fin_rise   = 0.25;     // fins are square to this height, then a half-round top
fin_count  = 5;

// ---- snap clips on the back (same clip as 8AGuide) ----
clip_y0    = 0.2095;   // centre of the first clip
clip_count = 4;        // on the slot pitch
clip_zc    = 0.25;     // clips are centred halfway up the backplate

module fins() {
    intersection() {
        for (k = [0 : fin_count - 1])
            translate([plate_t, fin_y0 + k*slot_pitch, 0]) rotate([90, 0, 90])
                linear_extrude(fin_depth) hull() {
                    translate([-fin_w/2, 0]) square([fin_w, fin_rise]);
                    translate([0, fin_rise]) circle(d = fin_w);
                }
        translate([plate_t - 0.01, 0, 0]) cube([fin_depth + 0.02, plate_l, seg_h]);
    }
}

// The clip from 8AGuide.scad hangs down in -Z; turn it to point back (-X).
module back_clip(yc) {
    translate([0, yc, clip_zc]) rotate([0, 90, 0]) snap_clip();
}

module segment() {
    cube([plate_t, plate_l, seg_h]);
    fins();
    for (k = [0 : clip_count - 1]) back_clip(clip_y0 + k*slot_pitch);
}

scale(in) segment();
