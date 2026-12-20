// DEC XX2247 key.
// OpenSCAD reconstruction of xx2247.skp (inches). Output is in mm.
// (Probably too thin to print, as the ReadMe says.)
//
// Axes: X along the key (tip at X = 0), the barrel's axis is parallel
// to X at Y = axis_y, Z = 0. A hollow barrel with code notches at the
// tip, a ridge along the top, then a flat bow lettered XX2247.

in = 25.4;
$fn = 64;

axis_y   = -0.399;

// ---- barrel ----
barrel_r = 0.187;
barrel_l = 0.5;
bore_r   = 0.156;
bore_l   = 0.4;
neck_r   = [0.1553, 0.1252];   // then a neck: straight ...
neck_x   = [0.5, 0.58, 0.75];   // ... from here to here, then tapering to here

// ---- code notches at the tip ----
// Each is a scallop cut by the same round cutter (radius notch_r, its
// axis notch_off from the barrel's axis): [angle in the Y-Z plane, length].
// Angle 0 is +Y, 90 is +Z (the ridge side).
notch_r   = 0.11;
notch_off = 0.28;
notches   = [[0, 0.08], [45, 0.112], [135, 0.08], [180, 0.016],
             [-135, 0.112], [-90, 0.048], [-45, 0.112]];

// ---- ridge along the top and the bow, one plate 0.064 thick ----
plate_y  = [-0.431, -0.367];
tooth_x  = [0.04, 0.13];        // a short tooth on the ridge near the tip
tooth_top = 0.227;
// side outline of ridge + bow (X-Z): the ridge rises from (0.25, 0.263)
// to the bow's top corner; the bow has 0.125 chamfered corners
bow_outline = [[0.25, 0.183], [0.25, 0.263], [0.75, 0.375], [1.125, 0.375],
               [1.25, 0.25], [1.25, -0.249], [1.125, -0.374], [0.625, -0.374],
               [0.5, -0.249], [0.5, 0.183]];
hole_x   = [0.875, 1.125];      // rounded-square hole in the bow
hole_z   = [-0.124, 0.125];
hole_r   = 0.0625;
// lettering, engraved into the -Y face
label    = "XX2247";
label_x  = [0.649, 1.081];
label_z  = [-0.324, -0.228];
label_deep = 0.01;

// a 2D shape in the X-Z plane, extruded across Y over the given range
module across_y(y) {
    translate([0, y[1], 0]) rotate([90, 0, 0]) linear_extrude(y[1] - y[0]) children();
}

// the key's own axis, pointing along +X
module on_axis() { translate([0, axis_y, 0]) rotate([0, 90, 0]) children(); }

module barrel() {
    on_axis() {
        cylinder(r = barrel_r, h = barrel_l);
        translate([0, 0, neck_x[0] - 0.01]) cylinder(r = neck_r[0], h = neck_x[1] - neck_x[0] + 0.01);
        translate([0, 0, neck_x[1]]) cylinder(r1 = neck_r[0], r2 = neck_r[1], h = neck_x[2] - neck_x[1]);
    }
}

// in the Y-Z plane, angle 0 is +Y and 90 is +Z
module tip_cuts() {
    for (n = notches)
        translate([-0.01, axis_y + notch_off * cos(n[0]), notch_off * sin(n[0])])
            rotate([0, 90, 0]) cylinder(r = notch_r, h = n[1] + 0.01);
}

module key() {
    difference() {
        union() {
            barrel();
            across_y(plate_y) {
                polygon(bow_outline);
                translate([tooth_x[0], 0]) square([tooth_x[1] - tooth_x[0], tooth_top]);
            }
        }
        on_axis() translate([0, 0, -0.01]) cylinder(r = bore_r, h = bore_l + 0.01);
        tip_cuts();
        across_y([plate_y[0] - 0.01, plate_y[1] + 0.01])
            translate([hole_x[0], hole_z[0]]) offset(hole_r) offset(-hole_r)
                square([hole_x[1] - hole_x[0], hole_z[1] - hole_z[0]]);
        translate([0, plate_y[0] + label_deep, 0]) rotate([90, 0, 0]) linear_extrude(label_deep + 0.01)
            translate([label_x[0], label_z[0]])
                resize([label_x[1] - label_x[0], label_z[1] - label_z[0]]) text(label);
    }
}

scale(in) key();
