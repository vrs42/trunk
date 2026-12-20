// TesterGuide upside down (turned over about the X axis), so that the
// print supports go on the outside. No loose pins in this version.
use <TesterGuide.scad>
in = 25.4;
scale(in) rotate([180, 0, 0]) guide();
