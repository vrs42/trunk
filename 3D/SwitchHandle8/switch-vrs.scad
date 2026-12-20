// PDP-8 switch handle (toggle), "switch-vrs"
// OpenSCAD reconstruction of switch-vrs.skp, from its COLLADA export
// (inches), with the hand-drawn curves tidied into arcs about the pivot.
// Output is in mm. Based on earlier work by phooky (thingiverse 360853).
//
// Axes match the original: the handle pivots about a line along Y at
// X = 0, Z = pivot_z. The lever points toward +X. The C-shaped clip around
// the pivot opens toward -X.
//
// Most curves are arcs about the pivot:
//   outer skin r = 0.39, inner face of the windows r = 0.3165,
//   socket (bore) r = 0.0966, hub r = 0.117.

in = 25.4;
$fn = 64;

pivot_z = 0.3846;
P = [0, pivot_z];          // the pivot, in the X-Z plane

// ---- widths (Y), measured from the centre plane ----
half_w   = 0.275;          // full width 0.55
hub_hw   = 0.169;          // the hub fills the socket for |y| < hub_hw
toe_hw   = 0.108;          // the hook and toe are this wide each side
web_hw   = 0.023;          // centre web: no windows here
pin_y    = [0.169, 0.228]; // stub pins on the hub ends, into the socket
pin_d    = 0.058;

// ---- radii about the pivot ----
skin_r   = 0.39;           // back and top of the clip
window_r = 0.3165;         // inside edge of the two windows
bore_r   = 0.0966;         // the socket the hub sits in
hub_r    = 0.117;

// ---- straight edges ----
ledge_a = [-0.3442, 0.2064];   // lower lip of the clip's mouth: a straight
ledge_b = [ 0.017,  0.2897];   //   line from the back to the socket
upper_a = [ 0.062,  0.4587];   // upper lip: from the socket up to the top
upper_b = [-0.2099, 0.7121];
front_x = 0.136;               // front face of the clip

// ---- lever ----
lever_top   = 0.1977;          // top of the lever at the front face
lever_bot   = 0.0127;          // bottom of the lever at the front face
lever_end_c = [0.8509, 0.0497];// rounded end of the lever
lever_end_r = 0.0355;
lever_tip_hw = 0.175;          // in plan the lever narrows to +/- this at its end
lever_tip_x  = 0.8864;         // ... which is here
back_bottom = [0.055, -0.0013];// where the back arc meets the underside

// points along an arc in the X-Z plane: centre c, radius r, angles a0..a1
function arc(c, r, a0, a1, n = 24) =
    [for (i = [0 : n]) c + r * [cos(a0 + (a1 - a0) * i / n), sin(a0 + (a1 - a0) * i / n)]];
// angle of point q seen from the pivot
function ang(q) = atan2(q[1] - pivot_z, q[0]);

// ---- the outline of the clip and lever (full width) ----
outline = concat(
    arc(P, skin_r, ang(back_bottom), ang(ledge_a)),   // back of the clip
    [ledge_b],                                         // lower lip
    arc(P, bore_r, ang(ledge_b), ang(upper_a)),        // the socket
    [upper_b],                                         // upper lip
    arc(P, skin_r, ang(upper_b), acos(front_x / skin_r)), // top of the clip
    [[front_x, lever_top]],                            // front face
    arc(lever_end_c, lever_end_r, 74.5, -89.4, 12),   // lever, rounded end
    [[front_x, lever_bot]]);                           // underside of the lever

// ---- the hook on the lower lip and the toe on the upper lip (|y| < toe_hw) ----
hook = concat(
    arc(P, skin_r, ang(ledge_a), -164.8, 6),           // back arc carried on
    arc([-0.3575, 0.2865], 0.017, 180, 60, 8),         // rounded tip
    [[-0.2701, 0.2236]]);                              // back to the lower lip
toe = concat(
    [[-0.1545, 0.6602]],                               // from the upper lip
    arc([-0.256, 0.627], 0.031, -58, -223, 16),        // rounded knob
    [[-0.2461, 0.682], upper_b]);

// ---- the two windows through the sides (|y| > web_hw) ----
// Each is bounded by the window radius, the vertical line x = 0.046, and a
// line parallel to the lip beside it, with a small rounded end.
window_x = 0.046;
window_low = concat(
    arc(P, window_r, -acos(window_x / window_r), -126.4, 12),
    [[-0.225, 0.1644], [-0.2214, 0.1781], [window_x, 0.2399]]);
window_high = concat(
    [[window_x, 0.5636], [0.035, 0.5589], [-0.089, 0.6745], [-0.0854, 0.6883]],
    arc(P, window_r, 105.7, acos(window_x / window_r), 12));

// extrude an X-Z shape symmetrically in Y, +/- hw
module yz_band(hw) {
    translate([0, hw, 0]) rotate([90, 0, 0]) linear_extrude(2 * hw) children();
}

// plan view: full width back to the front face, then the lever narrows
module plan() {
    linear_extrude(2, center = true)
        polygon([[-1, -half_w], [front_x, -half_w], [lever_tip_x + 0.001, -lever_tip_hw],
                 [lever_tip_x + 0.001, lever_tip_hw], [front_x, half_w], [-1, half_w]]);
}

module switch_handle() {
    intersection() {
        difference() {
            union() {
                yz_band(half_w) polygon(outline);
                yz_band(hub_hw) translate(P) circle(r = hub_r);
                yz_band(toe_hw) { polygon(hook); polygon(toe); }
            }
            // windows, both sides, outside the centre web
            for (s = [-1, 1])
                translate([0, s > 0 ? web_hw : -half_w - 0.01, 0])
                    rotate([90, 0, 0]) mirror([0, 0, 1])
                        linear_extrude(half_w - web_hw + 0.01) {
                            polygon(window_low);
                            polygon(window_high);
                        }
        }
        plan();
    }
    // stub pins into the socket
    for (s = [-1, 1])
        translate([0, s * pin_y[0], pivot_z]) rotate([s * -90, 0, 0])
            cylinder(d = pin_d, h = pin_y[1] - pin_y[0]);
}

// For the molds and the 16-up layout: the handle with its pivot at the
// origin, and the two numbers they need.
module switch_handle_at_pivot() { translate([0, 0, -pivot_z]) switch_handle(); }
function handle_half_width() = half_w;
function handle_pin_end() = pin_y[1];

scale(in) switch_handle();
