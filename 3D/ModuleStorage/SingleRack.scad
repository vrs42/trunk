// A small rack, for up to eight single-height modules.
// The rack itself is in rack.scad.
use <rack.scad>

in = 25.4;
scale(in)
  rack([0.102, 2.5684, -0.042, 3.834], rows = 8,
     runs = [[0.1609, 2.4766]], stop_t = 0.0918);
