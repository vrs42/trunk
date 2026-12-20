// Thin trim panel bracket with screws and sturdier but gentler engagement
// (slotted pins).
// The bracket itself is in rack_bracket.scad.
use <rack_bracket.scad>

in = 25.4;
scale(in) bracket(thick = false, front = "screws", pin = "slotted");
