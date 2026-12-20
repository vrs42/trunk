// Clip to mount the later revision PDP-8/A Programmer's panel.
// OpenSCAD reconstruction of 8aClip.skp (inches). Output is in mm.
//
// A base plate with a screw hole at each end, and a solid triangular
// fin standing on it. Each sloping face of the fin has a shallow divot
// (to be drilled and tapped; you need one clip using each side).

in = 25.4;
$fn = 48;

// ---- base plate ----
base_l    = 2.75;
base_w    = 0.625;
base_t    = 0.0625;
// the plate is narrower (Y 0 .. fin_w) between its two end tabs
tab_l     = 0.4375;
base_hole_d = 0.25;
base_holes  = [[0.25, 0.375], [2.5, 0.375]];

// ---- triangular fin, in the X-Z plane, Y 0 .. fin_w ----
fin_w     = 0.5;
fin_mid   = base_l / 2;  // fin is centred on the plate
fin_half  = 0.9;         // half its width where it meets the plate
slope     = 62;          // angle of the sides from horizontal
tip_r     = 0.12;        // rounding of the top
foot_r    = 0.0625;      // fillets where it meets the plate
// above this height the fin is only top_w deep
step_z    = 1.1157;
top_w     = 0.425;

// ---- divots in the sloping faces ----
divot_d   = 0.25;
divot_deep = 0.0625;
divot_y   = 0.25;
divot_z   = [0.8256, 0.7963];  // centre heights on the left and right faces (as drawn)

tip_z = base_t + fin_half * tan(slope);   // where the sides would meet

// X on the left (side = -1) or right (side = +1) face at height z
function face_x(side, z) = fin_mid + side * (fin_half - (z - base_t) / tan(slope));

module profile() {
    // closing (grow, then shrink) fills the inside corners: the foot fillets
    offset(r = -foot_r) offset(delta = foot_r) union() {
        square([base_l, base_t]);
        // the fin, its tip rounded; it starts below the plate so only the
        // tip is affected by the rounding
        intersection() {
            offset(r = tip_r) offset(delta = -tip_r)
                polygon([[fin_mid - fin_half - 1 / tan(slope), base_t - 1],
                         [fin_mid + fin_half + 1 / tan(slope), base_t - 1],
                         [fin_mid, tip_z]]);
            translate([0, 0]) square([base_l, tip_z]);
        }
    }
}

module divot(side, z) {
    translate([face_x(side, z), divot_y, z]) rotate([0, side * slope, 0])
        translate([0, 0, -divot_deep]) cylinder(d = divot_d, h = divot_deep + 0.01);
}

module clip() {
    difference() {
        intersection() {
            // the profile, extruded along +Y the full plate width
            rotate([90, 0, 0]) mirror([0, 0, 1]) linear_extrude(base_w) profile();
            // trim to the plate's plan shape (narrow between the tabs) ...
            union() {
                cube([tab_l, base_w, 10]);
                translate([base_l - tab_l, 0, 0]) cube([tab_l, base_w, 10]);
                cube([base_l, fin_w, step_z]);
                // ... and the shallower top of the fin
                cube([base_l, top_w, 10]);
            }
        }
        for (h = base_holes) translate([h[0], h[1], -0.01]) cylinder(d = base_hole_d, h = base_t + 0.02);
        divot(-1, divot_z[0]);
        divot(+1, divot_z[1]);
    }
}

scale(in) clip();
