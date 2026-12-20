// DEC 12-10798: bulb cover for the RK05 disk drive.
// OpenSCAD reconstruction of 12-10798.skp (inches). Output is in mm.
//
// A square base with a rounded-square sleeve standing on it; the base
// closes the bottom of the sleeve.

in = 25.4;
$fn = 48;

base_w      = 0.525;   // square base
base_sq_h   = 0.042;   // full square up to here ...
base_h      = 0.0825;  // ... then corners cut off at 45 degrees up to here
base_corner = 0.0875;  // size of those corner cuts (along each edge)

sleeve_w    = 0.425;   // sleeve outside, centred on the base
sleeve_wall = 0.045;
sleeve_r    = 0.045;   // corner radius, inside and out
top         = 0.9;

module rounded_square(w, r) {
    offset(r) offset(-r) square(w, center = true);
}

// a square of side w, centred, with each corner cut off c along both edges
module cut_corner_square(w, c) {
    h = w / 2;
    polygon([[-h + c, -h], [h - c, -h], [h, -h + c], [h, h - c],
             [h - c, h], [-h + c, h], [-h, h - c], [-h, -h + c]]);
}

module cover() {
    linear_extrude(base_sq_h) square(base_w, center = true);
    translate([0, 0, base_sq_h - 0.001]) linear_extrude(base_h - base_sq_h + 0.001)
        cut_corner_square(base_w, base_corner);
    translate([0, 0, base_h - 0.001]) linear_extrude(top - base_h + 0.001)
        difference() {
            rounded_square(sleeve_w, sleeve_r);
            rounded_square(sleeve_w - 2 * sleeve_wall, sleeve_r);
        }
}

// placed as drawn: base corner at the origin
scale(in) translate([base_w / 2, base_w / 2, 0]) cover();
