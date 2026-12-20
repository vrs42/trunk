// Two-part casting molds and the 16-up print layout for the PDP-8 switch
// handle. Everything here is built from the handle in switch-vrs.scad, so a
// change to the handle carries into every mold. Output is in mm.
// Each mold*-vrs.scad and switch16-vrs.scad calls one module from here.
//
// Mold axes: X along the handles, Z up, Y across the parting line. The
// parting line runs down the middle of each handle's width. Like the
// SketchUp drawings, the two halves are shown pulled apart:
//   half B (y >= 0.275) holds one side of each handle,
//   half A (y <= -0.288) holds the other side, and carries the vents.

use <switch-vrs.scad>

in = 25.4;
$fn = 48;

// ---- blocks ----
half_t   = 0.375;          // thickness of each mold half
margin   = 0.1;            // block edge beyond the cavity unit
b_face   = 0.275;          // parting face of half B
a_face   = -0.288;         // parting face of half A (pulled apart from B)

// ---- a two-cavity unit: one handle upright, a second turned end for end ----
pivot1   = [0.3816, 0.3861];   // (x, z) of the first handle's pivot
pivot2   = [1.4654, 0.3899];   // (x, z) of the second, turned 180 degrees
unit_w   = 2.047;              // a unit's block size in X and Z
unit_h   = 0.976;

// ---- vents: 0.06" holes from the back of half A to the cavity ----
vent_d   = 0.06;
// (dx, dz) from a handle's pivot; turned with the handle
vents    = [[0.0846, 0.3285], [0.0916, -0.1198], [0.0887, -0.3333],
            [-0.2922, -0.1914], [-0.1523, 0.3133], [0.0846, 0.1175]];
// plus one at the pivot, down to the end of each stub pin

// ---- locating pins (0.12") and their holes (0.13") ----
loc_pin_d  = 0.12;
loc_hole_d = 0.13;
loc_len    = 0.125;
loc_xz_unit = [[0.025, 0.025], [1.822, 0.751]];  // in a two-cavity unit
loc_xz_one  = [[0.025, 0.025], [1.205, 0.751]];  // in the one-cavity mold

// ---- 16-up tray (mold16) ----
tray_rim    = 0.1;         // tray edge beyond the half-A blocks
tray_back   = 0.1;         // extra thickness behind half B
pocket_gap  = 0.005;       // clearance around the half-A blocks in the pocket

// ===================================================================

// the handle placed in a mold: pivot at (x, z), centred on the parting
// face y0, turned end for end if 'flip'
module handle_in_mold(p, y0, flip = false) {
    translate([p[0], y0, p[1]]) rotate([0, flip ? 180 : 0, 0]) switch_handle_at_pivot();
}

// vents for one handle, from the back face of half A (at y = a_face - half_t)
module vents_for(p, flip, pin_vent) {
    s = flip ? -1 : 1;
    back = a_face - half_t;
    for (v = vents)
        translate([p[0] + s * v[0], back - 0.01, p[1] + s * v[1]]) rotate([-90, 0, 0])
            cylinder(d = vent_d, h = half_t - handle_half_width() + 0.02);
    if (pin_vent)
        translate([p[0], back - 0.01, p[1]]) rotate([-90, 0, 0])
            cylinder(d = vent_d, h = half_t - handle_pin_end() + 0.03);  // into the pin end
}

// one half: a block from the parting face y0 going 'dir' (+1 for B, -1 for A)
module half_block(x0, z0, w, h, y0, dir) {
    translate([x0, dir > 0 ? y0 : y0 - half_t, z0]) cube([w, half_t, h]);
}

// locating pin standing out of a parting face at y0, toward 'dir'
module loc_pin(xz, y0, dir) {
    translate([xz[0], y0, xz[1]]) rotate([dir > 0 ? -90 : 90, 0, 0])
        cylinder(d = loc_pin_d, h = loc_len);
}
// locating hole into a half from its parting face y0 ('dir' into the half)
module loc_hole(xz, y0, dir, depth) {
    translate([xz[0], y0 - dir * 0.01, xz[1]]) rotate([dir > 0 ? -90 : 90, 0, 0])
        cylinder(d = loc_hole_d, h = depth + 0.01);
}

// the cavities of a two-cavity unit, offset by (ox, oz), on parting face y0
module unit_handles(ox, oz, y0) {
    handle_in_mold(pivot1 + [ox, oz], y0);
    handle_in_mold(pivot2 + [ox, oz], y0, true);
}
module unit_vents(ox, oz) {
    vents_for(pivot1 + [ox, oz], false, true);
    vents_for(pivot2 + [ox, oz], true, true);
}

// ---- one handle (mold1): pins on half A, blind holes in half B ----
module mold1() {
    w = 1.43; h = 0.976;
    difference() {          // half B
        half_block(-margin, -margin, w, h, b_face, 1);
        handle_in_mold(pivot1, b_face);
        for (p = loc_xz_one) loc_hole(p, b_face, 1, loc_len);
    }
    difference() {          // half A
        half_block(-margin, -margin, w, h, a_face, -1);
        handle_in_mold(pivot1, a_face);
        vents_for(pivot1, false, true);
    }
    for (p = loc_xz_one) loc_pin(p, a_face, 1);
}

// ---- two handles (mold2): pins on half B, through holes in half A ----
module mold2() {
    difference() {          // half B
        half_block(-margin, -margin, unit_w, unit_h, b_face, 1);
        unit_handles(0, 0, b_face);
    }
    for (p = loc_xz_unit) loc_pin(p, b_face, -1);
    a_block(0, 0);
}

// one half-A block of a two-cavity unit, offset by (ox, oz)
module a_block(ox, oz) {
    difference() {
        half_block(-margin + ox, -margin + oz, unit_w, unit_h, a_face, -1);
        unit_handles(ox, oz, a_face);
        unit_vents(ox, oz);
        for (p = loc_xz_unit) loc_hole(p + [ox, oz], a_face, -1, half_t);
    }
}

// ---- sixteen handles (mold16): one tray holding eight half-B units, with a
// pocket that the eight separate half-A blocks drop into ----
module mold16() {
    nx = 2; nz = 4;
    W = nx * unit_w; H = nz * unit_h;
    difference() {
        // tray: half B plus a rim, with the pocket below the parting face
        translate([-margin - tray_rim, b_face - half_t, -margin - tray_rim])
            cube([W + 2 * tray_rim, 2 * half_t + tray_back, H + 2 * tray_rim]);
        translate([-margin - pocket_gap, b_face - half_t - 0.01, -margin - pocket_gap])
            cube([W + 2 * pocket_gap, half_t + 0.01, H + 2 * pocket_gap]);
        for (i = [0 : nx - 1], j = [0 : nz - 1]) unit_handles(i * unit_w, j * unit_h, b_face);
    }
    for (i = [0 : nx - 1], j = [0 : nz - 1]) {
        for (p = loc_xz_unit) loc_pin(p + [i * unit_w, j * unit_h], b_face, -1);
        a_block(i * unit_w, j * unit_h);
    }
}

// ---- 16 handles laid on their sides, ready to print (switch16) ----
// pairs nest end to end, as in the molds; (x, y) of each pivot on the plate
plate_cols = [[0.381, false], [1.4781, true], [2.24, false], [3.3371, true]];
plate_rows = [-0.386, -1.172, -1.968, -2.754];
flip_dy    = -0.0057;      // the turned handles sit this much lower
module switch16() {
    for (c = plate_cols, r = plate_rows)
        translate([c[0], r + (c[1] ? flip_dy : 0), handle_half_width()])
            rotate([90, 0, c[1] ? 180 : 0]) switch_handle_at_pivot();
}
