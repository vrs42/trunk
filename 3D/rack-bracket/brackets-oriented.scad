// A pair of rack brackets, laid flat for durability of the printed part.
// The second is the mirror image of the first (the opposite-hand bracket).
// The bracket itself is in rack_bracket.scad.
use <rack_bracket.scad>

in = 25.4;
scale(in) {
    translate([0, 0.899, 0]) oriented_set();
    // mirrored across its own length, beyond the first
    translate([0, 1.5633 + 0.625, 0]) mirror([0, 1, 0]) oriented_set();
}
