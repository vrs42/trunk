// Flip-Chip module storage racks
// OpenSCAD reconstruction of CBRack, ModuleRack, QuadRack and SingleRack
// (.skp), from their COLLADA exports (inches). Output is in mm. Each
// *Rack.scad calls rack() from here with its own sizes.
//
// A rack is a 0.6" block with slots for the module edges. The slots go
// right through, so dust falls out. A stop wall at the far end of each run
// of slots stands 0.16" proud.
// Axes: X along the slots (modules slide in toward +X), Y across them.

in = 25.4;

block_h  = 0.6;
slot_w   = 0.08;        // module edge fits here
chamfer  = 0.011;       // slots widen by this each side at the top...
chamfer_h = 0.022;      // ... over this depth
pitch    = 0.474;       // slot spacing
first_y  = 0.237;       // centre of the first slot
stop_h   = 0.16;        // stop walls stand this far above the block

// One slot of a run, from x0 to x1 (the stop end), centred on y.
// The top edges, and the top of the open end, are chamfered.
module slot(x0, x1, y) {
    // through slot
    translate([x0, y - slot_w/2, -0.01]) cube([x1 - x0, slot_w, block_h + 0.02]);
    // chamfer: a wedge widening to the top
    hull() {
        translate([x0, y - slot_w/2, block_h - chamfer_h]) cube([x1 - x0, slot_w, 0.001]);
        translate([x0 - chamfer, y - slot_w/2 - chamfer, block_h])
            cube([x1 - x0 + chamfer, slot_w + 2*chamfer, 0.01]);
    }
}

// footprint: [x0, x1, y0, y1]
// rows: number of slots across
// runs: list of [slot start, slot end] along X; each run ends at a stop wall
// stop_t: stop wall thickness (in X)
// cutouts: optional list of [x0, x1, height] gaps under the block (full width)
module rack(footprint, rows, runs, stop_t, cutouts = []) {
    x0 = footprint[0]; x1 = footprint[1]; y0 = footprint[2]; y1 = footprint[3];
    difference() {
        union() {
            translate([x0, y0, 0]) cube([x1 - x0, y1 - y0, block_h]);
            for (r = runs)
                translate([r[1], y0, block_h - 0.001]) cube([stop_t, y1 - y0, stop_h + 0.001]);
        }
        for (r = runs, i = [0 : rows - 1]) slot(r[0], r[1], first_y + i * pitch);
        for (c = cutouts) translate([c[0], y0 - 0.01, -0.01]) cube([c[1] - c[0], y1 - y0 + 0.02, c[2] + 0.01]);
    }
}
