// PDP-8/A card guide ("8AGuide")
// OpenSCAD reconstruction of 8AGuide.skp, from its COLLADA export (inches).
// Output is in mm. Also used by 8AGuidePair.scad.
//
// Axes match the original: X = along the guide, Y = across, Z = up,
// with the card slot opening upward and the snap clips hanging below.

in = 25.4;
$fn = 48;

// ---- channel ----
guide_len = 6.709;     // straight part; the flared lead-in runs on to 6.875
y_out = [-0.150, 0.013];   // outside faces of the channel
y_slot = [-0.110, -0.027]; // card slot (0.083" wide)
z_bot = -0.013;            // underside
z_floor = 0.027;           // slot floor
z_top = 0.151;             // top of the walls

// ---- snap clips under the channel ----
clip_x = [0, 5.25, 6.625]; // start of each clip along X
clip_y = -0.0685;          // clips are centred under the slot (y_mid)
clip_w = 0.084;            // clip length along X at the root
clip_tip_inset = 0.012;    // the barbs narrow by this much each end at the tip
clip_len = 0.184;          // how far a clip hangs below the underside
clip_root_hw = 0.117;      // half width across both prongs at the root
clip_barb_hw = 0.140;      // half width across the barbs
clip_barb_z  = 0.0703;     // depth below the underside where the barbs start
clip_tip_y   = 0.092;      // each prong ends in a point this far off centre

// ---- flared lead-in at the +X end ----
// Each wall bends outward and ends in a rounded tip, opening the slot
// into a funnel. Drawn for the -Y wall; the +Y wall is its mirror image
// about the middle of the slot.
y_mid   = -0.0685;     // middle of the slot; the guide is symmetric about it
bend_r  = 0.084;       // outer face bends out on this radius
tip_r   = 0.041;       // rounded tip of each wall
inner_r = 0.1464;      // inside face of the flare
inner_c = [6.7301, -0.2549];  // its centre

bend_c = [guide_len, y_out[0] - bend_r];             // [6.709, -0.234]
tip_c  = [guide_len + bend_r + tip_r, bend_c[1]];    // [6.834, -0.234]
end_x  = tip_c[0] + tip_r;                           // 6.875, end of the guide

// points along an arc in the X-Y plane, angles in degrees from +X
function arc(c, r, a0, a1, n = 12) =
    [for (i = [0 : n]) c + r * [cos(a0 + (a1 - a0) * i / n), sin(a0 + (a1 - a0) * i / n)]];

// -Y wall, seen from above
wall_xy = concat(
    [[0, y_slot[0]]],                  // inside face of the straight wall
    arc(inner_c, inner_r, 98.3, 8.2),  // inside of the flare
    arc(tip_c, tip_r, 0, -180),        // rounded tip
    arc(bend_c, bend_r, 0, 90),        // outside of the bend
    [[0, y_out[0]]]);                  // outside face of the straight wall

// -Y half of the base (from the middle of the slot outward)
base_half_xy = concat(
    [[0, y_mid], [0, y_out[0]]],
    arc(bend_c, bend_r, 90, 0),
    arc(tip_c, tip_r, -180, 0),
    [[end_x, y_mid]]);

// draw the children and their mirror image about the middle of the slot
module both_sides() {
    children();
    translate([0, y_mid]) mirror([0, 1]) translate([0, -y_mid]) children();
}

// One snap clip, built around its own origin: centred in X and Y, root at
// Z=0, hanging down in -Z. Two barbed prongs split by a V notch.
module snap_clip() {
    prong = [[-clip_root_hw, 0], [-clip_root_hw, -clip_barb_z],
             [-clip_barb_hw, -clip_barb_z], [-clip_tip_y, -clip_len], [0, 0]];
    intersection() {
        rotate([90, 0, 90]) linear_extrude(clip_w, center = true) {
            polygon(prong);
            mirror([1, 0]) polygon(prong);
        }
        // straight at the root, narrowing over the barbs
        hull() {
            translate([-clip_w/2, -1, -clip_barb_z]) cube([clip_w, 2, clip_barb_z]);
            translate([-clip_w/2 + clip_tip_inset, -1, -clip_len])
                cube([clip_w - 2*clip_tip_inset, 2, 0.001]);
        }
    }
}

module card_guide() {
    // base: full footprint, from the underside up to the slot floor
    translate([0, 0, z_bot]) linear_extrude(z_floor - z_bot)
        both_sides() polygon(base_half_xy);
    // walls, from the slot floor to the top
    translate([0, 0, z_floor - 0.001]) linear_extrude(z_top - z_floor + 0.001)
        both_sides() polygon(wall_xy);
    for (x = clip_x) translate([x + clip_w/2, clip_y, z_bot]) snap_clip();
}

scale(in) card_guide();
