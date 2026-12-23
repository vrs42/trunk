// Calcomp pen holder for HP pens (an attempt): the set of parts, laid
// out as in HPPenHolder.skp. Output is in mm. Parts: calcomp_parts.scad.
use <calcomp_parts.scad>
in = 25.4;
scale(in) {
    common_parts();
    place(3.905, 0) felt_pen();
    place(4.655, 0) hp_tube(4.71, "wall");
    place(5.405, 0) hp_tube(4.71, "flange", half = 1);   // the lower half
    place(6.155, 0) hp_tube(4.67, "open", half = -1);    // the upper half
    place(4.624, 5.21) box();
    place(4.654, 4.71) stem_tube();
    place(7.1, 4.4434) hp_knurl_sleeve();
    place(7.1, -1.1913) hp_adapter();
}
