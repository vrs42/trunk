// Calcomp pen holder, another attempt: the set of parts, laid out as in
// PenHolder+.skp. Output is in mm. Parts: calcomp_parts.scad.
use <calcomp_parts.scad>
in = 25.4;
scale(in) {
    common_parts();
    place(3.905, 0) { felt_pen_body(); felt_pen_collar(); }
}
