// A rack the size of a connector block (2 x 4).
// The rack itself is in rack.scad.
use <rack.scad>

in = 25.4;
scale(in)
  rack([0, 5.42, 0, 1.896], rows = 4,
     runs = [[0.1609, 2.46], [2.91, 5.21]], stop_t = 0.125);
