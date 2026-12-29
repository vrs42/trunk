# CPLD tools: changes of 12/15/2026

Based on the pinlst, topld.pl, smaller.pl and cupl2v.pl you uploaded.

    pinlst FOO.sch                        (makes FOO/FOOpins.txt and FOO/FOOprts.txt)
    cd FOO; topld.pl FOO                  (makes FOO.PLD)
    smaller.pl FOO.PLD >vv; smaller.pl vv >FOOX.PLD
    cupl2v.pl FOOX.PLD >FOO.v
    python3 run_tests.py DIR [PART ...]   (tests the scripts in DIR; needs iverilog)

## pinlst
- Lists every pad: power pins, and "unconnected"/"unused" ones, as Eagle does.
- A part with no value gets the device name.  The column used to be empty, shifting the rest.
- Sheet numbers are the part's own, not the last sheet's.
- Decodes &lt; &gt; &amp;, and reads schematics with the extra attributes from later Eagle versions.
- Elements may be arranged into lines in any way.  It used to need one on each line.
- Ends with a blank line.  Without it, topld.pl ignored the last part.

## topld.pl, engine
- An error inside a template is reported (and the exit status is 1).  It was discarded by "eval".
- An unconnected input reads as 'b'1, with a warning.  It was an empty operand.
- Equations for unconnected outputs are omitted.
- Eagle nets with different names stay separate (SUF_L and !SUF were both suf_l).  The second
  one gets a name ending in _net2, with a warning.
- Tri-state outputs on one signal are merged, along with any open collector ones.
- Two different drivers on a signal is an error.  Identical ones are reduced to one.
- A +3V module pin on a signal that something else drives is a pull-up, not a second driver.
- M506/M516 inputs with names become pins if nothing drives them.
- Characters like = ^ < > in names, and names that are CUPL or Verilog keywords, are fixed up.
- Constant folding with $ lost the parentheses on an expression with # or &.
- An OC part with no OC pin in the library gets a warning, but keeps its logic.
- Unknown 74H/S/F/C/HC/AC parts use the plain 74 template, and M206X uses M206.

## topld.pl, templates
| Part | Was wrong |
|---|---|
| 7407, 7417 | inverted |
| 7432 | had no template under that name |
| 7450 | expander pins now work (the gate used to be dropped) |
| 7462 | wrong pad; X output test |
| 7470, 7472 | J and K went to the wrong pad when only Q\ was used |
| 7472, 7473, 7476, 74106, 74393 | clocked on the wrong edge (now falling) |
| 74161 | clocked on the wrong edge (now rising) |
| 7483, 74153 | "pad{n}" without the "$"; 74153 also used pin 1 instead of 2 for select B |
| 7487 | B and C both high |
| 7490 | R9 inputs implemented |
| 7492 | didn't count (two flops clocked themselves); now has the real sequence |
| 74139, 74150 | Y1/Y2 swapped (74139); set notation that cupl2v.pl can't read (both) |
| 74155 | section 2 outputs swapped in pairs |
| 74164 | Qd not declared if unconnected |
| 74181, 74182 | typos; 74182 carry polarity |
| 74189 | CS and WE are active low; outputs are inverted |
| 74191 | counted the wrong way; typos; ripple clock polarity |
| 74193 | carry and borrow are low pulses that follow the clocks |
| 74195, 74197 | inverted data and clock gating (195); load (197) |
| 74257, 74258 | all four outputs were on pin 4 |
| 8242 | inverted |
| 75451, 75452 | swapped with each other |
| 8641, 8838 | enables are active low |
| 26S10 | enable is active low; three of the input pins |
| 8251, N8263 | a wrong pad test; "$!s0" |
| M101, M617 | were AND (and !A&C); the library says NAND |
| M111, M623 | typos dropped E1 (M111), and K1 L1 R1 S1 unless D1/E1 were used (M623) |
| M115, M117, M119, M627 | parentheses; M117 H1 was never used |
| M160 | lost everything but the first AND term |
| M161 | the inverted outputs were never generated |
| M207 | J and K were inverted; a typo lost M1 (see below, too) |
| M216 | open D input |
| M220 | "$pag" typo |
| M228 | typos, including "$$w8", "w5" and the mk_ names |

## smaller.pl
- Doesn't rename a flip-flop to an inverted signal, and doesn't remove signals with .oe.
- Keeps cross-coupled inverters.
- The result no longer depends on Perl's random hash order.
- A net named "b" no longer damages 'b'1.

## cupl2v.pl
- Merged in the BM8L fix that leaves out unused pins.
- Understands .ce, .l/.le, and .oe on a flip-flop.
- "inout reg" is now "output reg", or a separate register if there is an output enable.
- A clock like !a & b keeps its meaning.
- Adds parentheses for "a # b $ c", since Verilog's priorities are different.
- Comments may contain statements.  Signals with no "node" get declared.
- Module names like "war-in" become legal.

## Second round, from the module schematics and data sheets
| Part | Was wrong |
|---|---|
| M161 | outputs 8 and 9 don't depend on IN1 and IN2 (only matters for codes above 9) |
| M162 | is now implemented, from the schematic |
| M207 | clocks on the falling edge (it is made of 7473s) |
| M228 | W1 isn't a shift stage: W2 clocks it and D is high.  SYNC needs W8 low |
| M516 | a plain 4-input NAND.  Only the M506 inverts the bus input |
| M650, M661 | plain 3-input ANDs.  One input was inverted |
| DEC4015 | D0 is pin 2 and D1 is pin 1 (from dec-con.lbr) |

Confirmed as they were: w9 really is on two inputs of the M228 block end gate, and the
26S10 pins match dec-con.lbr.

check_modules.py compares a template with the module's own schematic, by simulation:

    python3 check_modules.py DIR dec-m.lbr M207X.sch ...

79 of 87 schematics match on every output.  The others:
- M220A is an earlier circuit, without pins AB2 and BB2.  The template is like M220B and M220C.
- M228.sch has AN2 and BD2 on one net (ST_IDLE), and AM1 and BC1 on another (SH_ST).  M228A.sch
  and M228X.sch keep them apart, like the DEC print.
- M506 and M650 (negative levels) were checked against the data sheets only.
- M310 is a delay line.
- M220X is made of M220 sub-boards, so it wasn't tried.

## Third round, from the PDP-12
- pinlst: several elements on one line.
- topld.pl: +3V module pins on a signal with another driver (including a flip-flop) are pull-ups.
  Having both a flip-flop and an equation drive a signal is now reported.
- cupl2v.pl: a flip-flop with its set or reset always on is a constant.

## Fourth round: simpler Verilog, and 16 more modules
- Open inputs, and nets named +3V that nothing drives, are constants (they used to be pins or nodes).
- smaller.pl folds constants and repeats until there's nothing left to do, so one run is enough.
- Also simplified: a # !a, a & !a, repeated terms, !(!(...)), extra parentheses, resets that never
  happen, J-K inputs that are constant, or the same, or opposite, and flip-flops without a clock.
- The open input message names the pins.
- Two gates in parallel (even with their inputs swapped) count as one driver.
- 7453 and 74H53 without an expander are a single equation.
- New: M112 M127 M133 M135 M139 M141 M155 M159 M169 M205 M212 M217 M221 M222 M238 M611.
  They were made by mktemplate.py from the schematics, and checked against every revision.

    python3 mktemplate.py DIR dec-m.lbr M112D.sch       (prints a template)
    python3 equiv.py old.v new.v                        (compares two versions by simulation)

Names like h15__2 are signals inside of the module at H15.

## Fifth round: the FPP12A
- New, made by mktemplate.py and checked against their Eagle schematics: M129 M191 M202 M204.
  mktemplate.py now knows the 74H55, 74182 and 74H72, and passes their unused inputs as 'b'1.
- New, written by hand from the DEC prints, using the dec-m.lbr pin names: M126 M172 M178.
- New, written by hand from the 1975-76 Logic Handbook: M107 (p. 299; its two flags have no
  pins in dec-m.lbr, so they are left out), M245 (p. 66), M734 (p. 319).
- M137 uses the M117 template: the handbook describes the same logic, only faster.
- M190 is PROVISIONAL: a 74181 with A, B and O registers, from the FPP12A user's manual
  (5.7, 6.1.2 and Table 6-1) and from how the FPP12A drawings use it.  No module print was
  found.  Data is active low, as Table 6-1 requires.  The register clock edges are assumed:
  A loads at the end of its strobe, B and O on the rising edge of their clocks.
- The 74181 model was checked against all eight functions of Table 6-1.
- In the FPP12A, only the cables (M904, W021, W130), the M906, the M002s and the M401 clock
  are still pins.
- sweep.py checks Stearns tester files against templates and schematics:
    python3 sweep.py replay DIR LIBDIR TEST...
    python3 sweep.py comments SCHDIR TEST...
