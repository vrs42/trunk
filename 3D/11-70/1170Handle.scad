// PDP-11/70 style switch lever ("1170Handle")
// OpenSCAD reconstruction of 1170Handle.skp, measured from a COLLADA
// export of the SketchUp model (inches). Output is in mm.
//
// Axes match the original: X = across the lever (pivot axis),
// Y = along the arms, Z = toward the tip (tip at the top, Z ~ 0).
// The pivot pins sit on the X axis at (Y=0, Z=pivot_z).
//
// Where the SketchUp model was slightly asymmetric (a few thousandths
// of an inch) the values are kept as drawn.

in = 25.4;
$fn = 48;

// ---- overall ----
half_w   = 0.2757;     // half width in X (body is 0.551" wide)
pivot_z  = -1.5316;    // pivot axis height; outer arm faces are an
                       // r = 0.75" arc about this axis

// ---- side draft above the wedge base (sides lean in toward the tip) ----
wedge_z  = -0.8598;    // where the vertical sides end and the draft starts
draft    = 0.1230;     // inward X per unit Z (about 7 deg)

// points along an arc in the Y-Z plane: centre c, radius r, from angle a0
// to a1 (degrees, measured from +Y toward +Z)
function arc(c, r, a0, a1, n = 16) =
    [for (i = [0 : n]) c + r * [cos(a0 + (a1 - a0) * i / n), sin(a0 + (a1 - a0) * i / n)]];

// ---- side profile (Y,Z), outer zone |x| > 0.146 ----
pivot    = [0, pivot_z];
arm_r    = 0.75;               // outer faces of both arms: arc about the pivot
saddle_r = 0.25;               // the saddle over the pivot: arc about the pivot
tip_c    = [0, -0.1792];       // rounded tip
tip_r    = 0.139;
end_r    = 0.0325;             // rounded ends of the arms
end_m    = [-0.6582, -1.8006]; // centre of the -Y arm end
end_p    = [ 0.6591, -1.7991]; // centre of the +Y arm end

// Walked counter-clockwise from the +Y arm. Straight edges join the points.
profile = concat(
    arc(pivot, arm_r, -15, 20.1),    // +Y arm, outer face
    [[0.4963, -0.8598]],             // +Y wedge face runs straight on to the tip
    arc(tip_c, tip_r, 26.5, 149),    // rounded tip
    [[-0.4884, -0.8598]],            // -Y wedge face (drawn a little off symmetric)
    arc(pivot, arm_r, 160.3, 195),   // -Y arm, outer face
    arc(end_m, end_r, 197, 377),     // -Y arm, rounded end
    [[-0.6531, -1.6003], [-0.6308, -1.4313], [-0.5656, -1.2738],  // -Y arm, inner
     [-0.4740, -1.1483]],                                          //   face (3 flats)
    [[-0.1850, -1.1483]],            // -Y inner flat (z = -1.1483)
    arc(pivot, saddle_r, 137.7, 42.3),  // saddle over the pivot
    [[0.1850, -1.2623], [0.5568, -1.2623]],  // +Y inner flat (z = -1.2623)
    [[0.5656, -1.2738], [0.6309, -1.4313], [0.6531, -1.6003]],  // +Y arm, inner face
    arc(end_p, end_r, 163.2, 343.3)  // +Y arm, rounded end
);

// ---- pockets either side of the centre, |x| < pocket_hw ----
pocket_hw = 0.1406;
pocket_m  = [[-0.4740,-1.1483],[-0.1850,-0.5396],[-0.1850,-1.1600],[-0.4740,-1.1600]];
pocket_p  = [[ 0.5350,-1.2623],[ 0.1850,-0.5257],[ 0.1850,-1.2800],[ 0.5350,-1.2800]];

// ---- centre tongue below the saddle, |y| < 0.185 ----
tongue_hw  = 0.146;    // tongue half width (pins stick out of its sides)
inner_hw   = 0.110;    // half width of the flat, 10 deg bottom face
// flat bottom tilted 10 deg: z=-1.4087 at y=-0.185, z=-1.4739 at y=+0.185
tongue_mid = [[-0.185,-1.20],[-0.185,-1.4087],[0.185,-1.4739],[0.185,-1.20]];
// outer strips come down to a V at the pivot plane
tongue_out = [[-0.185,-1.20],[-0.185,-1.5341],[0.0,-1.6003],[0.185,-1.5141],[0.185,-1.20]];

// ---- blind hole up into the tongue, square to the 10 deg bottom ----
hole_d     = 0.110;
hole_tilt  = 10;                  // degrees, leaning toward +Y going up
hole_base  = [0, 0.0154, -1.4440]; // centre where it meets the bottom face
hole_depth = 0.300;

// ---- pivot pins ----
pin_d   = 0.086;
pin_end = 0.182;                  // pins run from x=tongue_hw to x=pin_end

// ---- detent tab on the -X side, under the +Y flat ----
tab_x  = [-0.2456, -0.1406];
tab_y  = [ 0.2850,  0.4100];
tab_z  = [-1.5222, -1.2623];
tab_r  = 0.036;                   // bottom corner radius (in Y-Z)

// extrude a Y-Z polygon along X from x0 to x1
module yz(pts, x0, x1) {
    translate([x0, 0, 0]) rotate([90, 0, 90])
        linear_extrude(x1 - x0) polygon(pts);
}

// vertical sides below wedge_z, leaning in by 'draft' above it
module side_envelope() {
    hull() {
        translate([-half_w, -1, -2]) cube([2*half_w, 2, 2 + wedge_z]);
        tw = half_w - draft*(0 - wedge_z);
        translate([-tw, -1, -0.001]) cube([2*tw, 2, 0.001]);
    }
}

module tab() {
    w = tab_y[1] - tab_y[0];
    translate([tab_x[0], 0, 0]) rotate([90, 0, 90])
        linear_extrude(tab_x[1] - tab_x[0]) hull() {
            translate([tab_y[0], tab_z[1] - 0.01]) square([w, 0.02]);
            for (y = [tab_y[0] + tab_r, tab_y[1] - tab_r])
                translate([y, tab_z[0] + tab_r]) circle(r = tab_r);
        }
}

module lever() {
    difference() {
        union() {
            intersection() {
                yz(profile, -half_w, half_w);
                side_envelope();
            }
            yz(tongue_mid, -inner_hw, inner_hw);
            for (s = [-1, 1])
                yz(tongue_out, s > 0 ? inner_hw - 0.001 : -tongue_hw,
                               s > 0 ? tongue_hw : -inner_hw + 0.001);
            for (s = [-1, 1])
                translate([s > 0 ? tongue_hw - 0.001 : -pin_end, 0, pivot_z])
                    rotate([0, 90, 0])
                        cylinder(d = pin_d, h = pin_end - tongue_hw + 0.001);
            tab();
        }
        yz(pocket_m, -pocket_hw, pocket_hw);
        yz(pocket_p, -pocket_hw, pocket_hw);
        translate(hole_base) rotate([-hole_tilt, 0, 0])
            translate([0, 0, -0.05]) cylinder(d = hole_d, h = hole_depth + 0.05);
    }
}

scale(in) lever();
