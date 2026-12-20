// Card guide for the BA11-M chassis (contributed by Alex, ajacocks at VCForum).
// OpenSCAD reconstruction of guide.skp. The design is in millimetres
// (the .skp's inch values are round numbers of mm), so this file is in mm.
//
// Axes: X along the guide, Y across (the card enters from +Y), Z up.
// A bar with a slot for the card edge, a tall end plate at X < 0, and
// three sets of double barbs on the -Y side that snap into the chassis.

$fn = 48;

// ---- bar ----
bar_x    = [-5, 170];
bar_y    = [-0.75, 3.1];
bar_z    = [-4.676, 1.176];
slot_z   = [-2.75, -0.75];   // slot for the card edge, from Y = slot_y to the +Y face
slot_y   = 0;
mouth_r  = 1.5;              // the slot's edges are rounded over at the end plate

// ---- end plate ----
end_x    = [-5, -2.85];
end_z    = [-7.875, 4.375];
end_r    = 0.5;              // corner rounding
fillet_r = 1;                // fillets where the bar meets the end plate

// ---- barbs: [X start], 1.85 thick, each a pair of arrowheads pointing -Y ----
barb_t   = 1.849;
barb_xs  = [-1.125, 79.075, 157.65];
// outline in Y-Z: from the bar's bottom edge, out to the lower tip, back to
// the middle, out to the upper tip, and back to the bar's top edge
barb_outline = [[bar_y[0], bar_z[0]], [-2.6, bar_z[0]], [-2.6, -5.174],
                [-5.6, -4.125],                       // lower tip
                [-1.15, -1.75],                       // between the arrowheads
                [-5.6, 0.625],                        // upper tip
                [-2.6, 1.674], [-2.6, bar_z[1]], [bar_y[0], bar_z[1]]];

// a 2D shape in the X-Z plane, extruded across Y over the given range
module across_y(y) {
    translate([0, y[1], 0]) rotate([90, 0, 0]) linear_extrude(y[1] - y[0]) children();
}

module side_profile() {   // X-Z outline of bar + end plate, with fillets
    translate([bar_x[0], bar_z[0]]) square([bar_x[1] - bar_x[0], bar_z[1] - bar_z[0]]);
    translate([end_x[0], end_z[0]]) offset(end_r) offset(-end_r)
        square([end_x[1] - end_x[0], end_z[1] - end_z[0]]);
    for (s = [[bar_z[1], 1], [bar_z[0], -1]])
        difference() {
            translate([end_x[1] - 0.01, s[1] > 0 ? s[0] - 0.01 : s[0] - fillet_r]) square([fillet_r + 0.01, fillet_r + 0.01]);
            translate([end_x[1] + fillet_r, s[0] + s[1] * fillet_r]) circle(r = fillet_r);
        }
}

module slot_profile() {   // X-Z shape of the slot, with its rounded mouth
    translate([bar_x[0] - 1, slot_z[0]]) square([bar_x[1] - bar_x[0] + 2, slot_z[1] - slot_z[0]]);
    for (s = [[slot_z[1], 1], [slot_z[0], -1]])
        difference() {
            translate([bar_x[0] - 0.01, s[1] > 0 ? s[0] - 0.01 : s[0] - mouth_r]) square([mouth_r + 0.01, mouth_r + 0.01]);
            translate([bar_x[0] + mouth_r, s[0] + s[1] * mouth_r]) circle(r = mouth_r);
        }
}

module guide() {
    difference() {
        across_y(bar_y) side_profile();
        across_y([slot_y, bar_y[1] + 0.01]) slot_profile();
    }
    for (x = barb_xs) translate([x, 0, 0]) rotate([90, 0, 90]) linear_extrude(barb_t) polygon(barb_outline);
}

guide();
