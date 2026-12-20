// Thick trim panel bracket with barbs.
// The bracket itself is in rack_bracket.scad.
use <rack_bracket.scad>

in = 25.4;
scale(in) bracket(thick = true, front = "barbs", pin = "ball");
