// 6U rack filler panel frame -- first-pass OpenSCAD reconstruction
// Measured from FillerPanel/6u-mm.stl (SketchUp export, mm).
// The original was clearly drawn in inches; inch fractions are noted
// where the measurements match one.
//
// Axes match the STL: X = width, Z = height, Y = depth (Y=0 is the face
// with the boss/notch side; Y=D is the back flange).
//
// The outside faces have a draft: the outline shrinks by 1/16" per side
// from the front (Y=0) to the back (Y=D), about 2.7 deg.
// Inner corners of the web and back-flange openings are filleted.

in = 25.4;
$fn = 48;

// ---- what to output ----
// "frame"    : one-piece frame (too big for a P1S)
// "exploded" : the four kit quarters, pulled apart to show the laps
// "BL","BR","TL","TR" : one quarter, laid back-face-down for printing
part = "exploded";

// ---- kit split (for 256 mm beds) ----
lap      = 3/4;        // half-lap overlap length (19 mm)
gap      = 0.15/in;    // total clearance in each lap (0.15 mm)
explode  = 1/2;        // spacing for "exploded" view

// ---- overall ----
W  = 18 + 15/16;   // 481.01 mm
H  = 10 + 7/16;    // 265.11 mm
D  = 1 + 5/16;     // 33.35 mm   overall depth
draft = 1/16;      // outer inset per side at Y=D (0 at Y=0)

// ---- depth stations (Y) ----
y_front_lip = 12.5/in;    // top/bottom rails start here (sides go to Y=0)
y_web0      = 9/16;       // 14.29 mm  web front face
y_web1      = 1 + 1/8;    // 28.58 mm  web back face
y_recess    = 25.3/in;    // side notches run from Y=0 to here

// ---- insets of the inner opening, per depth band ----
lip_inset    = 3/16;      // 4.78 mm   Y 12.5..14.29 (and side wall)
web_inset_x  = 5/8;       // 15.89 mm  web, sides
web_inset_z  = 5/16;      // 7.95 mm   web, top/bottom
back_inset   = 1/4;       // 6.32 mm   back flange

// ---- front zone (Y 0..12.5): side walls + corner feet ----
foot_len   = 1;           // 25.4 mm corner feet along X
foot_r     = 1/4;         // fillet where each foot's end meets the rail lip
notch_depth = 1/8;        // ~3.2 mm side notches around the bosses
notch_z    = [[20.74/in, 111.03/in], [154.08/in, 244.37/in]];

// ---- bosses and holes in the side rails ----
rail_x   = 13/32;         // 10.33 mm hole centre line from each side
boss_d   = 9.45/in;       // ~3/8
boss_y0  = 5/in;          // boss front face
// boss bores taper for a press fit on the rack posts (wide end at the
// boss face, Y=boss_y0). Measured: 6.35 mm at the front, 6.00 mm at the
// web back face. Bump bore_fit up if FDM holes come out tight.
bore_d_front = 1/4;       // 6.35 mm
bore_d_back  = 6.00/in;
bore_fit     = 0;         // added to both diameters (inches)
boss_z   = [1, 4 + 3/16, 6 + 1/4, 9 + 7/16];             // 25.40 106.38 158.74 239.71
hole_a_d = 11/64;         // 4.37 mm
hole_a_z = [1 + 5/8, 3 + 9/16, H - (3 + 9/16), H - (1 + 5/8)]; // 41.27 90.5 174.6 223.8
hole_b_d = 1/8;           // 3.20 mm
hole_b_z = [5/8, 4 + 9/16, H - (4 + 9/16), H - 5/8];   // 15.88 115.9 149.2 249.2

// inner-corner fillet radii of the opening
web_r  = 1/8;      // web opening corners
back_r = 5/16;     // back flange opening corners

// ring: outer W x H rectangle minus inset opening (corner radius r), y0..y1
module ring(y0, y1, ix, iz, r = 0) {
    translate([0, y0, 0]) difference() {
        cube([W, y1 - y0, H]);
        if (r > 0)
            hull() for (x = [ix + r, W - ix - r], z = [iz + r, H - iz - r])
                translate([x, -0.01, z]) rotate([-90, 0, 0])
                    cylinder(r = r, h = y1 - y0 + 0.02);
        else
            translate([ix, -0.01, iz]) cube([W - 2*ix, y1 - y0 + 0.02, H - 2*iz]);
    }
}

// one side's front-zone wall + corner feet (left side; mirrored for right)
module front_side() {
    cube([lip_inset, y_front_lip, H]);                 // side wall
    cube([foot_len, y_front_lip, lip_inset]);          // bottom foot
    translate([0, 0, H - lip_inset]) cube([foot_len, y_front_lip, lip_inset]); // top foot
    for (z0 = [0, H - lip_inset])                      // foot-to-lip fillets
        translate([foot_len, y_front_lip - foot_r, z0]) difference() {
            cube([foot_r, foot_r + 0.01, lip_inset]);
            translate([foot_r, 0, -0.01]) cylinder(r = foot_r, h = lip_inset + 0.02);
        }
}

module side_features_add() {
    for (z = boss_z)
        translate([rail_x, boss_y0, z]) rotate([-90, 0, 0])
            cylinder(d = boss_d, h = y_web0 - boss_y0 + 0.01);
}

module side_features_cut() {
    for (z = boss_z)
        translate([rail_x, boss_y0 - 0.01, z]) rotate([-90, 0, 0])
            cylinder(d1 = bore_d_front + bore_fit, d2 = bore_d_back + bore_fit,
                     h = y_web1 - boss_y0 + 0.02);
    for (z = hole_a_z)
        translate([rail_x, y_web0 - 0.01, z]) rotate([-90, 0, 0])
            cylinder(d = hole_a_d, h = y_web1 - y_web0 + 0.02);
    for (z = hole_b_z)
        translate([rail_x, y_web0 - 0.01, z]) rotate([-90, 0, 0])
            cylinder(d = hole_b_d, h = y_web1 - y_web0 + 0.02);
    for (r = notch_z)                                   // side notches (drafted)
        hull() {
            translate([-0.01, -0.01, r[0]]) cube([notch_depth + 0.01, 0.001, r[1] - r[0]]);
            translate([-0.01, y_recess, r[0]])
                cube([notch_depth + draft*y_recess/D + 0.01, 0.001, r[1] - r[0]]);
        }
}

module both_sides() {
    children();
    translate([W, 0, 0]) mirror([1, 0, 0]) children();
}

// tapered outer envelope: full W x H at Y=0, inset by 'draft' at Y=D
module envelope() {
    hull() {
        cube([W, 0.001, H]);
        translate([draft, D - 0.001, draft]) cube([W - 2*draft, 0.001, H - 2*draft]);
    }
}

module frame() {
    intersection() {
    envelope();
    difference() {
        union() {
            ring(y_front_lip, y_web0, lip_inset,   lip_inset);
            ring(y_web0,      y_web1, web_inset_x, web_inset_z, web_r);
            ring(y_web1,      D,      back_inset,  back_inset,  back_r);
            both_sides() { front_side(); side_features_add(); }
        }
        both_sides() side_features_cut();
    }
    }
}


// ======================= kit split =======================
// The frame is cut at mid-width and mid-height. Each cut goes through
// two rails and is a half lap: the left/bottom pieces keep the OUTER
// half of the rail for 'lap' past the cut line, the right/top pieces
// keep the INNER half. The lap faces run parallel to Y, so they print
// without support when the piece lies on its back face.

cx = W/2;                 // vertical cut line (through top/bottom rails)
cz = H/2;                 // horizontal cut line (through side rails)
m  = web_inset_z/2;       // splits top/bottom rails into outer/inner halves
n  = web_inset_x/2;       // splits side rails into outer/inner halves
BIG = 100;

// region kept by the LEFT pieces, grown by e (e<0 shrinks)
module left_region(e) {
    translate([-BIG, -BIG, -BIG]) cube([BIG + cx - lap/2 + e, 3*BIG, 3*BIG]);
    // tongue: outer half of bottom and top rails
    translate([-BIG, -BIG, -BIG]) cube([BIG + cx + lap/2 + e, 3*BIG, BIG + m + e]);
    translate([-BIG, -BIG, H - m - e]) cube([BIG + cx + lap/2 + e, 3*BIG, BIG]);
}
// region kept by the BOTTOM pieces, grown by e
module bottom_region(e) {
    translate([-BIG, -BIG, -BIG]) cube([3*BIG + W, 3*BIG, BIG + cz - lap/2 + e]);
    // tongue: outer half of left and right rails
    translate([-BIG, -BIG, -BIG]) cube([BIG + n + e, 3*BIG, BIG + cz + lap/2 + e]);
    translate([W - n - e, -BIG, -BIG]) cube([BIG, 3*BIG, BIG + cz + lap/2 + e]);
}
module everything() { translate([-2*BIG, -2*BIG, -2*BIG]) cube([W + 4*BIG, 5*BIG, H + 4*BIG]); }

module xside(right) {
    if (right) difference() { everything(); left_region(gap/2); }
    else left_region(-gap/2);
}
module zside(top) {
    if (top) difference() { everything(); bottom_region(gap/2); }
    else bottom_region(-gap/2);
}

module quarter(right, top) {
    intersection() { frame(); xside(right); zside(top); }
}

// lay a piece back-face-down (Y=D on the bed), moved to the origin
module print_pose(right, top) {
    x0 = right ? cx - lap/2 - 0.01 : 0;
    z0 = top   ? cz - lap/2 - 0.01 : 0;
    translate([0, 0, D]) rotate([-90, 0, 0]) translate([-x0, 0, -z0])
        quarter(right, top);
}

scale(in) {
    if (part == "frame") frame();
    else if (part == "exploded")
        for (r = [0, 1], t = [0, 1])
            translate([(r ? 1 : -1)*explode, 0, (t ? 1 : -1)*explode])
                quarter(r == 1, t == 1);
    else if (part == "BL") print_pose(false, false);
    else if (part == "BR") print_pose(true,  false);
    else if (part == "TL") print_pose(false, true);
    else if (part == "TR") print_pose(true,  true);
}
