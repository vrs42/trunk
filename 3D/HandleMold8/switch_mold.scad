// phooky's PDP-8 switch handle mold: one half.
// OpenSCAD reconstruction of switch-mold-2.skp; switch-mold.skp is its
// mirror image. Use switch-mold.scad (left) and switch-mold-2.scad (right).
//
// Units are millimetres. The .skp files were made from phooky's STLs,
// which are in mm, but SketchUp read them as inches, so the .skp files
// (and the STLs exported from them) are 25.4 times too big. This file is
// the real size: a 37.5 x 25 x 10 mm block.
//
// The cavity is a C-shaped handle around a pivot: a rim between two
// circles about the pivot, two spokes ("webs") from the hub out to hooks
// at the ends of the C, and the lever running out to the right. A runner
// carries the material in from a groove across the top.

$fn = 96;

block    = [37.5, 25, 10];

pivot    = [12.5, 12.5];
floor_z  = 2.875;        // cavity depth: down to here from the top
rim_r    = 10.1;         // outside of the handle
inner_r  = 8.2;          // inside of the rim (where the two windows are)
hub_r    = 3;            // hub, left side ...
hub_r2   = 2.5;          // ... and right side
lever_x  = 15.5;         // the cavity ends here on the right
window_x = 13.7;         // the windows end here

// The webs are straight, each with two edges parallel to a line through
// the pivot: [angle of the web, distance of its inner edge, of its outer edge]
web1 = [-10, 2.5, 4.3];  // upper web
web2 = [40, -2.5, -4.3]; // lower web

// hooks at the ends of the C: rounded tips (two arcs each)
tip_r    = 0.4;
hook_z   = 7.2;          // the hooks are shallower: floor at this height

// boss around the pivot, with a hole for a pin
boss_z   = 5.5;
pin_d    = 2;
pin_z    = 4;            // bottom of the pin hole

// runner from the end of the lever to the right edge, its floor rising
runner_y  = [17.1442, 22.1442];   // at the lever end
runner_y2 = [20.1442, 22.1442];   // at the right end of the runner
runner_x  = 34.5;
runner_z2 = 5.75;                 // floor height at the right end
// half-round groove across the top, into the runner
groove_x = 22.5;
groove_r = 0.5;

// points along an arc about c, radius r, from angle a0 to a1 (degrees)
function arc(c, r, a0, a1, n = 24) =
    [for (i = [0 : n]) let (a = a0 + (a1 - a0) * i / n) c + r * [cos(a), sin(a)]];

// The top outline of the handle cavity, going round the C.
function cavity_outline() = concat(
    arc(pivot, hub_r, 276.4, 113.6),          // hub, left side
    [[5.2432, 16.3181],                       // along the upper web to its end
     [3.6371, 14.277]],                       // down the inside of the upper hook
    arc([3.3227, 14.5244], tip_r, -38.2, -100, 6),   // its tip
    arc([3.025, 14.5769], tip_r, -100, -192.4, 6),
    arc(pivot, rim_r, 167.6, 72.7),           // outside, over the top to the lever
    arc(pivot, rim_r, -72.7, -137.6),         // (down the lever end) and round the bottom
    arc([5.3328, 5.9638], tip_r, -150.8, -230, 6),   // tip of the lower hook
    arc([5.5644, 6.1582], tip_r, 130, 68.2, 6),
    [[8.1245, 5.565]]);                       // inside of the lower hook, to the lower web
                                              // (which runs back to the hub)

// the half-plane on the far side of a web edge: side = +1 beyond d, -1 short of it
module web_side(web, d, side) {
    translate(pivot) rotate(web[0])
        translate([-50, side > 0 ? d : d - 50]) square([100, 50]);
}

// the two windows in the handle: inside the rim, beyond each web
module windows() {
    intersection() {
        translate(pivot) circle(r = inner_r);
        square([window_x, 100]);
        union() {
            web_side(web1, web1[2], 1);
            web_side(web2, web2[2], -1);
        }
    }
}

// the hook tips: the part of the cavity beyond each web's inner edge,
// out at the left
module hooks() {
    intersection() {
        polygon(cavity_outline());
        union() {
            intersection() { web_side(web1, web1[1], -1); translate([0, pivot[1]]) square([5.2432, 50]); }
            intersection() { web_side(web2, web2[1], 1);  square([8.1245, pivot[1]]); }
        }
    }
}

module boss() {
    polygon(concat(arc(pivot, hub_r, 113.6, 276.4), arc(pivot, hub_r2, -50, 80)));
}

module runner() {
    // the floor rises from floor_z at the lever to runner_z2 at the right
    hull() {
        translate([lever_x - 0.01, runner_y[0], floor_z]) cube([0.01, runner_y[1] - runner_y[0], 10]);
        translate([runner_x - 0.01, runner_y2[0], runner_z2]) cube([0.01, runner_y2[1] - runner_y2[0], 10]);
    }
}

module cavity() {
    difference() {
        translate([0, 0, floor_z]) linear_extrude(block[2]) polygon(cavity_outline());
        // windows are left standing at full height
        translate([0, 0, floor_z - 1]) linear_extrude(block[2] + 2) windows();
        // hooks and boss are shallower
        translate([0, 0, floor_z - 1]) linear_extrude(hook_z - floor_z + 1) hooks();
        translate([0, 0, floor_z - 1]) linear_extrude(boss_z - floor_z + 1) boss();
    }
    translate([pivot[0], pivot[1], pin_z]) cylinder(d = pin_d, h = boss_z - pin_z + 0.01);
    runner();
    translate([groove_x, -1, block[2]]) rotate([-90, 0, 0]) cylinder(r = groove_r, h = runner_y[0] + 3);
}

module mold_half() {
    difference() {
        cube(block);
        cavity();
    }
}
