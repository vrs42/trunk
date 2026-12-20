// Flip-chip module handle.
// OpenSCAD reconstruction of CardHandle.skp (inches). Output is in mm.
// (CardHandleL.scad is the separate version with label inserts.)
//
// Axes: Y along the module edge, X across (the grip sticks out toward
// -X), Z up. A base plate screws to the board; a low lip runs along its
// edge; in the middle a grip block with two wings stands 0.48" tall,
// joined to the lip by two walls with sloping tops.

in = 25.4;
$fn = 48;

// ---- base plate ----
plate    = [0.463, 2.436, 0.08];
hole_d   = 0.136;
holes    = [[0.275, 0.218], [0.2777, 2.2187]];   // as drawn
// ---- lip along the plate's -X edge ----
lip_w    = 0.08;
lip_h    = 0.24;

// ---- grip ----
grip_h   = 0.48;
grip_y   = [0.968, 1.468];
block_x  = [-0.2935, -0.1685];   // the grip's back and front faces
wall_t   = 0.08;                 // the two walls, at each end of grip_y
channel_x = -0.2185;             // floor of the channel between the walls ...
slope_z  = 0.4104;               // ... the wall tops slope from here at block_x[1]
                                 // down to lip_h at the lip
// wings: tapering from the block out to a round tip
wing_tip_r = 0.0313;
wing_tips  = [[-0.4168, 0.7129], [-0.4245, 1.7343]];   // as drawn (slightly unequal)

module wall_profile() {   // in X-Z
    polygon([[channel_x, 0], [lip_w, 0], [lip_w, lip_h], [block_x[1], slope_z],
             [block_x[1], grip_h], [channel_x, grip_h]]);
}

// Everything but the base plate: the lip, the grip block and channel
// floor (floor_z high), the two walls and the wings.
module grip(floor_z) {
    // the lip, broken where the channel runs through
    cube([lip_w, grip_y[0] + wall_t, lip_h]);
    translate([0, grip_y[1] - wall_t, 0]) cube([lip_w, plate[1] - grip_y[1] + wall_t, lip_h]);
    // grip block, and the channel floor in front of it
    translate([block_x[0], grip_y[0], 0]) cube([channel_x - block_x[0], grip_y[1] - grip_y[0], grip_h]);
    translate([block_x[0], grip_y[0], 0]) cube([-block_x[0], grip_y[1] - grip_y[0], floor_z]);
    // the two walls
    for (y = [grip_y[0], grip_y[1] - wall_t])
        translate([0, y + wall_t, 0]) rotate([90, 0, 0]) linear_extrude(wall_t) wall_profile();
    // wings
    for (i = [0, 1]) linear_extrude(grip_h) hull() {
        translate(wing_tips[i]) circle(r = wing_tip_r);
        translate([block_x[0], grip_y[i]]) square([block_x[1] - block_x[0], 0.001]);
    }
}

module handle() {
    difference() {
        cube(plate);
        for (h = holes) translate([h[0], h[1], -0.01]) cylinder(d = hole_d, h = plate[2] + 0.02);
    }
    grip(plate[2]);
}

scale(in) handle();
