// Lamp bar for the PDP-8/E, 8/F and 8/M front panels: positions and
// protects the lamps, and keeps each lamp's light to itself.
// OpenSCAD reconstruction of 8EBar.skp (inches). Output is in mm.

in = 25.4;
$fn = 48;

bar_w = 1.5;   // X
bar_l = 18;    // Y
bar_t = 0.375; // Z

// ---- lamp holes, on a 0.5625" pitch along Y, numbered from first_y ----
lamp_d  = 0.375;
pitch   = 0.5625;
first_y = 2.8125;
// [X of the row, list of positions along it]
lamp_rows = [
    [0.375, [0 : 14]],
    [0.375, [18]],
    [1.0,   [3 : 14]]];

// ---- mounting holes ----
mount_d = 0.25;
mounts  = [[1, 0.25], [1, 3.5], [1, 11.5], [1, 17.75]];

// ---- shallow notch in the top at one edge ----
notch_y = [11, 12.5];
notch_w = 0.5;       // in from the X = 0 edge
notch_deep = 0.09375;
notch_r = 0.1875;    // its two inner corners are rounded

module notch() {
    translate([0, 0, bar_t - notch_deep]) linear_extrude(notch_deep + 0.01)
        hull() {
            translate([-1, notch_y[0]]) square([1, notch_y[1] - notch_y[0]]);
            translate([notch_w - notch_r, notch_y[0] + notch_r]) circle(r = notch_r);
            translate([notch_w - notch_r, notch_y[1] - notch_r]) circle(r = notch_r);
        }
}

module bar() {
    difference() {
        cube([bar_w, bar_l, bar_t]);
        for (row = lamp_rows, k = row[1])
            translate([row[0], first_y + k * pitch, -0.01]) cylinder(d = lamp_d, h = bar_t + 0.02);
        for (m = mounts) translate([m[0], m[1], -0.01]) cylinder(d = mount_d, h = bar_t + 0.02);
        notch();
    }
}

scale(in) bar();
