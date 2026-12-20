// A small rack, for one double-height module or two single-height modules.
// The rack itself is in rack.scad.
use <rack.scad>

in = 25.4;
scale(in)
  rack([0, 5.42, 0, 0.474], rows = 1,
     runs = [[0.1609, 2.46], [2.91, 5.21]], stop_t = 0.125);
