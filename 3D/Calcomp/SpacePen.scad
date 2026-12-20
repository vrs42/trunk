// A model of a space pen (refill), for fitting the Calcomp pen holders.
// OpenSCAD reconstruction of SpacePen.skp (inches). Output is in mm.
// A solid of revolution about the Y axis, tip at Y = 0.

in = 25.4;
$fn = 48;

tip_r = 0.0106;     // ball tip, centred tip_r up the axis
// the outline from the ball up to the end, as [radius, Y]: a cone, then
// lands of the narrow tube with two raised bands, then the barrel,
// each change made with a short 0.01" chamfer
outline = [
    [0.0104, 0.0085],   // where the ball meets the cone
    [0.0499, 0.1623],   // cone ends: tube
    [0.0499, 0.2323], [0.0549, 0.2423],   // first band
    [0.0549, 0.3423], [0.0499, 0.3523],
    [0.0499, 0.6523], [0.0549, 0.6623],   // second band, running into ...
    [0.0549, 0.9723], [0.0949, 1.0223],   // ... the barrel
    [0.0949, 3.5123], [0.0899, 3.5223]];  // chamfered end

module pen() {
    rotate_extrude() polygon(concat(
        [for (a = [-90 : 10 : -40]) [tip_r * cos(a), tip_r + tip_r * sin(a)]],
        outline, [[0, outline[len(outline) - 1][1]]]));
}

// rotate_extrude builds about Z; turn Z into Y, as drawn
scale(in) rotate([-90, 0, 0]) pen();
