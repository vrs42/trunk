// A rack for up to four quad-height modules, with two gaps underneath
// (as drawn).
// The rack itself is in rack.scad.
use <rack.scad>

in = 25.4;
scale(in)
  rack([0.102, 10.5695, -0.042, 1.938], rows = 4,
     runs = [[0.1609, 2.4766], [2.927, 5.227], [5.4117, 7.7274], [8.1778, 10.4777]],
     stop_t = 0.0918,
     cutouts = [[2.4766, 2.8516, 0.5], [7.7274, 8.1024, 0.5]]);
