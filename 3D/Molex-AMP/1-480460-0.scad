// AMP 1-480460-0: the terminal end of a DEC current loop cable
// (8 positions, male pins), with flexible latch arms on both sides.
// OpenSCAD reconstruction of 1-480460-0.skp, from its COLLADA export
// (inches). Output is in mm.
//
// Axes: X along the pins (pin tips at X = 0, cable out at +X),
// Y across the 8 positions, Z up. The part is symmetric about the line
// Y = centre_y, so everything is drawn for the -Y half (as distances
// from that line) and mirrored.

in = 25.4;
$fn = 48;

centre_y = -0.816;         // the drawing's centre line

// ---- front block holding the pins: X 0 .. block_l ----
block_l  = 0.475;
block_hw = 0.826;          // half width
block_h  = 0.232;

// ---- pin bores: 8 on a 0.204" pitch ----
pos      = 8;
pitch    = 0.204;
bore_z   = 0.116;
bore_d   = 0.162;          // straight from the face ...
bore_l   = 0.252;          // ... this far in, then a cone down to ...
neck_d   = 0.09;           // ... this, which goes on through the plate

// ---- half-round ribs under the block ----
rib_r    = 0.032;
rib_off  = 0.612;          // from the centre line

// ---- the plate behind the block and the shell beyond it ----
plate_x  = [0.475, 0.507];
shell_x1 = 0.916;          // back end of walls, top and bottom
bot_z    = [-0.032, -0.002];
top_z    = [0.231, 0.264];
plate_hw = 0.864;          // half width of the plate at mid height

// Walls on each side, Y as distances from the centre line.
inner_wall = [0.816, 0.848];   // inner wall ...
inner_win  = [0.587, 0.054, 0.178];   // ... window: from X, between Z
outer_wall = [0.864, 0.916];   // outer wall, separated by a 0.016" slit ...
outer_win  = [0.816, 0.054, 0.178];   // ... window: up to X, between Z
bot_strip  = [0.651, 0.848];   // bottom strip under the walls

// ---- strain relief tab in the middle of the bottom ----
tab_hw    = 0.535;
tab_x1    = 1.436;
tab_chamf = 0.014;         // its lower edges are chamfered

// ---- latch arms: outside the walls, joined only at the plate ----
arm_y    = [0.916, 0.976];
arm_x    = [0.185, 0.587];
knob_x   = [0.185, 0.265]; // a rounded knob on the arm's outer face
knob_r   = 0.04;
knob_cy  = 1.016;          // centre of the knob's rounded end

full_z   = [bot_z[0], top_z[1]];
full_h   = full_z[1] - full_z[0];

// a box given its X, Y and Z ranges
module span(x, y, z) {
    translate([x[0], y[0], z[0]]) cube([x[1] - x[0], y[1] - y[0], z[1] - z[0]]);
}

// one side's walls and latch arm (Y measured outward from the centre line)
module side() {
    // inner wall, with its window open to the back end
    difference() {
        span([plate_x[1], shell_x1], inner_wall, full_z);
        span([inner_win[0], shell_x1 + 0.01], [inner_wall[0] - 0.01, inner_wall[1] + 0.01], [inner_win[1], inner_win[2]]);
    }
    // outer wall, with its window open toward the plate
    difference() {
        span([plate_x[0], shell_x1], outer_wall, full_z);
        span([plate_x[0] - 0.01, outer_win[0]], [outer_wall[0] - 0.01, outer_wall[1] + 0.01], [outer_win[1], outer_win[2]]);
    }
    span([plate_x[1], shell_x1], bot_strip, bot_z);
    // latch arm and knob
    span(arm_x, arm_y, full_z);
    span(knob_x, [arm_y[1], knob_cy], full_z);
    translate([(knob_x[0] + knob_x[1]) / 2, knob_cy, full_z[0]]) cylinder(r = knob_r, h = full_h);
    // rib under the block
    translate([0, rib_off, 0]) rotate([0, 90, 0]) cylinder(r = rib_r, h = block_l);
}

module bore(y) {
    translate([0, y, bore_z]) rotate([0, 90, 0]) {
        translate([0, 0, -0.01]) cylinder(d = bore_d, h = bore_l + 0.01);
        translate([0, 0, bore_l]) cylinder(d1 = bore_d, d2 = neck_d, h = block_l - bore_l);
        translate([0, 0, block_l - 0.001]) cylinder(d = neck_d, h = plate_x[1] - block_l + 0.01);
    }
}

module tab() {
    w = 2 * tab_hw; t = bot_z[1] - bot_z[0]; c = tab_chamf;
    translate([plate_x[1], 0, 0]) rotate([90, 0, 90]) linear_extrude(tab_x1 - plate_x[1])
        polygon([[-tab_hw + c, bot_z[0]], [tab_hw - c, bot_z[0]], [tab_hw, bot_z[0] + c],
                 [tab_hw, bot_z[1]], [-tab_hw, bot_z[1]], [-tab_hw, bot_z[0] + c]]);
}

module housing() {
    difference() {
        union() {
            span([0, block_l], [-block_hw, block_hw], [0, block_h]);
            span(plate_x, [-plate_hw, plate_hw], full_z);
            span([plate_x[1], shell_x1], [-inner_wall[1], inner_wall[1]], top_z);
            tab();
            side();
            mirror([0, 1, 0]) side();
        }
        for (i = [0 : pos - 1]) bore((i - (pos - 1) / 2) * pitch);
    }
}

scale(in) translate([0, centre_y, 0]) housing();
