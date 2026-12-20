// To get these to print the fine features created
// by the "text" command, I set "Outer wall" to
// 0.22mm. (Not really needed here, as the size of
// the text is quite large.)

inch = 25.4; // mm
$fn=50;
thick = 0.5; // mm
size = 1.8; // mm
gap = 0.6;

// Key measurements
PlungerLen = 3.375 * inch;
PlungerDiam = 2.25; // mm
PlungerHead = 4.3;  // mm
PlungerRecess = 5.44;  // mm
HandleLen = 42; // mm
HandleDiam = 12.8; // mm
LNeckDiam = 6.6; // mm
SNeckDiam = 6.25; // mm
NeckLen = 13.5; // mm
NotchDiam = 10.5; // mm
NotchDepth = (HandleDiam-9.3) / 2;
Text1 = "MICRO SWITCH";
Text2 = "FREEPORT, ILLINOIS";
Text3 = "15PA19";

module tool() {
  difference() {
    // The basic tool without the subtractions.
    color ("red") {
      translate([0, 0, 0])
      cylinder(h=NeckLen, d=LNeckDiam, center=false);
      translate([0, 0, NeckLen])
      cylinder(h=HandleLen, d=HandleDiam, center=false);
      translate([0, 0, NeckLen+HandleLen])
      cylinder(h=NeckLen, d=SNeckDiam, center=false);
      // Add strain relief tapers
      translate([0, 0, NeckLen-1.5])
      cylinder(h=1.5, d1=LNeckDiam, d2=HandleDiam);
      translate([0, 0, NeckLen+HandleLen])
      cylinder(h=1.5, d1=HandleDiam, d2=SNeckDiam);
    }
    // Subtract the plunger channel
    cylinder(h=PlungerLen, d=PlungerDiam+gap, center=false);
    // Subtract the finger grips
    color("red")
    translate([0, -HandleDiam/2-NotchDiam/2+NotchDepth, HandleLen/2+NeckLen])
    rotate([0, 90, 0])
    cylinder(h=NotchDiam, d=NotchDiam, center=true);
    color("red")
    translate([0, HandleDiam/2+NotchDiam/2-NotchDepth, HandleLen/2+NeckLen])
    rotate([0, 90, 0])
    cylinder(h=NotchDiam, d=NotchDiam, center=true);
    // Subtract each recess for the plunger heads
    cylinder(h=PlungerRecess+gap, d=PlungerHead+gap, center=false);
    translate([0, 0, HandleLen+2*NeckLen-PlungerRecess-gap])
    cylinder(h=PlungerRecess+gap, d=PlungerHead+gap, center=false);
    // Emboss the text
    translate ([HandleDiam/2-1.9*thick, size+.5, HandleLen/2+NeckLen])
      rotate([0, 90, 20])
      linear_extrude(height=thick)
      text (text=Text1, font=":style=Bold", size=size, valign="center", halign="center");
    translate ([HandleDiam/2-thick, 0, HandleLen/2+NeckLen])
      rotate([0, 90, 0])
      linear_extrude(height=thick)
      text (text=Text2, font=":style=Bold", size=size, valign="center", halign="center");
    translate ([HandleDiam/2-1.5*thick, -size, HandleLen/2+NeckLen])
      rotate([0, 90, -20])
      linear_extrude(height=thick)
      text (text=Text3, font=":style=Bold", size=size, valign="center", halign="center");
    
  }
  // Describe the plunger
  cylinder(h=PlungerLen, d=PlungerDiam, center=false);
  // Put heads on each end of the plunger
  cylinder(h=PlungerRecess, d1=PlungerHead, d2=PlungerDiam+gap, center=false);
  translate([0, 0, PlungerLen-PlungerRecess])
  cylinder(h=PlungerRecess, d1=PlungerDiam+gap, d2=PlungerHead, center=false);
}

tool();
