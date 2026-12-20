// Experimental H-850 card extender: a plate with a module handle's grip
// at one end and, at the other, a pocket shaped to take another
// handle's grip.
// OpenSCAD reconstruction of H-850.skp (inches). Output is in mm.
// The grip is the one from CardHandle.scad.

use <CardHandle.scad>

in = 25.4;
$fn = 48;

bottom   = 0.045;        // the whole part sits on this plane (as drawn)
grip_floor = 0.135;      // top of the plate under the grip
grip_plate_x = 0.2479;   // that thinner plate runs out to here ...
plate_top  = 0.178;      // ... then the main plate, this high,
plate_end  = 3.3919;     // ... out to here
width      = 2.436;      // Y

// two slots through the main plate: [x range, centre Y], 0.5" wide, round ends
slot_w   = 0.5;
slot_x   = [0.5, 2.5];
slot_ys  = [0.5, 1.936];

// ---- the far end: a raised cap with the pocket ----
cap_top  = 0.294;
cap_x    = [3.2519, 3.5159];
ear      = [[3.5159, 3.5959], [0.385, 2.051]];   // the cap sticks out further here
island_x = 2.921;                                 // the raised part starts here ...
island_y = [0.646, 1.79];                         // ... between these
// pocket for the grip: a slot for the block plus a wing on each side
pocket_block_x = [3.0979, 3.2619];   // where the wings meet the slot
pocket_y   = [0.968, 1.468];
pocket_end = [plate_end + 0.01, 3.4619];   // the slot runs to here: in the plate, in the cap
pocket_tip_r = 0.04;
pocket_tips  = [[2.9514, 0.6723], [2.9557, 1.7692]];

module pocket(slot_end) {
    translate([pocket_block_x[0], pocket_y[0]]) square([slot_end - pocket_block_x[0], pocket_y[1] - pocket_y[0]]);
    for (i = [0, 1]) hull() {
        translate(pocket_tips[i]) circle(r = pocket_tip_r);
        translate([pocket_block_x[0], pocket_y[i]]) square([pocket_block_x[1] - pocket_block_x[0], 0.001]);
    }
}

module extender() {
    difference() {
        union() {
            grip(grip_floor);
            cube([grip_plate_x + 0.01, width, grip_floor]);
            // main plate
            translate([0, 0, 0]) linear_extrude(plate_top) difference() {
                translate([grip_plate_x, 0]) square([plate_end - grip_plate_x, width]);
                for (y = slot_ys) hull() {
                    translate([slot_x[0] + slot_w / 2, y]) circle(d = slot_w);
                    translate([slot_x[1] - slot_w / 2, y]) circle(d = slot_w);
                }
                pocket(pocket_end[0]);
            }
            // raised end
            translate([0, 0, plate_top - 0.001]) linear_extrude(cap_top - plate_top + 0.001) difference() {
                union() {
                    translate([cap_x[0], 0]) square([cap_x[1] - cap_x[0], width]);
                    translate([ear[0][0] - 0.01, ear[1][0]]) square([ear[0][1] - ear[0][0] + 0.01, ear[1][1] - ear[1][0]]);
                    translate([island_x, island_y[0]]) square([cap_x[0] - island_x + 0.01, island_y[1] - island_y[0]]);
                }
                pocket(pocket_end[1]);
            }
        }
        translate([-1, -1, -1]) cube([10, 10, 1 + bottom]);
    }
}

scale(in) extender();
