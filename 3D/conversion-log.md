# SketchUp to OpenSCAD conversion log

Times are wall-clock, from when the source files were in hand to a
checked .scad. They don't include exporting from SketchUp or test prints.
Accuracy is checked by comparing the model against the original STL slice
by slice (OpenSCAD itself isn't available where the conversion is done).

| Part | Source used | Started | Finished | Time | Match to original |
|---|---|---|---|---|---|
| FillerPanel/6u.scad | 6u-mm.stl (no .dae) | 2026-12-17 18:15 | 2026-12-17 18:44 | ~30 min | volume within 0.6% |
| FillerPanel/6u.scad, corner-foot fillets | 6u-mm.stl | 2026-12-19 23:04 | 2026-12-19 23:13 | ~10 min | |
| 11-70/1170Handle.scad | 1170Handle.dae (untriangulated export) | 2026-12-19 23:49 | 2026-12-19 23:55 | ~5 min | volume within 0.05%; every slice within 0.3% |
| CardGuide/8AGuide.scad, 8AGuide2.scad, 8AGuidePair.scad | batch .dae exports | 2026-12-20 00:27 | 2026-12-20 00:33 | ~6 min for all 3 | 8AGuide exact; 8AGuide2 within 0.1%; pair matches its STL |
| RL02plug/RL02plug.scad + 0.scad-7.scad | batch .dae exports + STLs | 2026-12-20 10:29 | 2026-12-20 10:32 | ~3 min for all 8 | body and keying match all 8 STLs exactly; lettering uses an OpenSCAD font |
| rack-bracket/rack_bracket.scad + 6 version files | batch .dae exports + STLs | 2026-12-20 10:32 | 2026-12-20 10:37 | ~5 min for all 6 | all within 0.25% of their STLs |
| SwitchHandle8/switch-vrs.scad | batch .dae + STL | 2026-12-20 10:37 | 2026-12-20 10:44 | ~7 min (plus a question about the curves) | volume within 0.25%; tidied curves move some surfaces up to ~0.004" |
| SwitchHandle8/switch_molds.scad + mold1, mold2, mold16, switch16 | batch .dae + STLs | 2026-12-20 10:44 | 2026-12-20 10:50 | ~6 min (plus a question about which handle) | blocks, pins and vents match the drawings; cavities are the new handle |
| SwitchHandle8: pin vent added to mold1 | | 2026-12-20 10:50 | 2026-12-20 10:51 | ~1 min | |
| ModuleStorage/rack.scad + ModuleRack, CBRack, SingleRack, QuadRack | batch .dae exports | 2026-12-20 10:51 | 2026-12-20 10:55 | ~4 min for all 4 | all 4 match their .dae volumes exactly, bounds identical |
| Molex-AMP/1-480459-0.scad, 1-480460-0.scad | STLs (sliced) | 2026-12-20 10:55 | 2026-12-20 11:00 | ~5 min for both | both within 0.35% of their STLs, bounds identical |
| RK05/12-10798.scad, 12-12177.scad | .dae + STLs | 2026-12-20 11:00 | 2026-12-20 11:05 | ~5 min for both | 12-10798 exact; 12-12177 within ~1.5% (round tube where the drawing has a 24-sided one), see notes |
| 8AClip/8aClip.scad | .dae + STL | 2026-12-20 11:13 | 2026-12-20 11:15 | ~2 min | within 0.2% of its STL, bounds identical |
| 8EPanel/8EBar.scad | .dae + STL | 2026-12-20 11:15 | 2026-12-20 11:16 | ~1 min | within 0.15%, bounds identical |
| 8IPanel/Bezel.scad | .dae + STL (sliced) | 2026-12-20 11:16 | 2026-12-20 11:21 | ~5 min | within 0.02%, bounds identical |
| 8ISwitch/Handle.scad | .dae + STL | 2026-12-20 11:21 | 2026-12-20 11:24 | ~3 min | within 0.1%; tips are true arcs where the drawing has 3 flats |
| HandleMold8/switch_mold.scad + switch-mold, switch-mold-2 | .dae + STLs | 2026-12-20 11:24 | 2026-12-20 11:28 | ~4 min | within 0.05% (at the corrected scale, see notes) |
| FCTester/TesterBox0w.scad, TesterGuide.scad, TesterGuideFlipped.scad | .dae + STLs | 2026-12-20 11:28 | 2026-12-20 11:31 | ~3 min for all 3 | box within 0.15%; guides exact |
| DIP/dip_carrier.scad + carrier14, carrier16 | .dae + STLs | 2026-12-20 11:38 | 2026-12-20 11:40 | ~2 min for both | within 0.25%, bounds identical |
| CardHandle/CardHandle.scad, H-850.scad | .dae + STLs | 2026-12-20 11:40 | 2026-12-20 11:42 | ~2 min for both | within 0.1% |
| Life/LedGuide.scad | .dae + STL | 2026-12-20 11:42 | 2026-12-20 11:43 | ~1 min | within 0.1% |
| BA11MGuide/guide.scad | .dae + STL | 2026-12-20 11:43 | 2026-12-20 11:44 | ~1 min | within 0.1% |
| xx2247/xx2247.scad | .dae + STL | 2026-12-20 11:44 | 2026-12-20 11:46 | ~2 min | within 0.7% (lettering is an OpenSCAD font) |
| DataGeneral/Nova3Handle | .dae + STL | 2026-12-20 11:46 | (stopped 11:48) | ~2 min so far | not finished, see notes |
| Calcomp/knurl.scad | .dae + STL | 2026-12-20 11:53 | 2026-12-20 11:56 | ~3 min | within 0.15%; thread profile within 0.004" of the drawing |
| Calcomp/SpacePen.scad | .dae + STL | 2026-12-20 11:56 | 2026-12-20 11:57 | ~1 min | within 0.4% |
| Calcomp/calcomp_parts.scad + PenHolder, PenHolder+, HPPenHolder | .dae + STLs | 2026-12-20 11:57 | 2026-12-20 12:21 | ~24 min for all 3 sets (21 parts, 15 different) | parts within 0.3% where the STL can be checked; see notes |

## Notes

- **FillerPanel/6u.scad**: rebuilt from cross-sections of the STL. Adds a
  four-piece half-lap split for 256 mm beds (Bambu P1S), selected with
  `part`. Test prints went well with `bore_fit = .01` (inches).
- **11-70/1170Handle.scad**: the COLLADA export had the real SketchUp
  faces (not triangles), which made the conversion much faster than
  working from an STL.
  - The STL's own mesh volume is about 9% too high (0.543 in³ against
    0.498 in³ measured by slicing), so it shouldn't be trusted for volume.
  - The SketchUp model is slightly asymmetric, and those values were kept
    as drawn: the -Y wedge corner, the two inner flats at different
    heights, and the detent tab on the -X side only.

- **CardGuide**:
  - 8AGuidePair.scad reuses 8AGuide.scad (`use <8AGuide.scad>`). It places
    two copies clips-up, nested the way the .skp has them.
  - 8AGuide2.scad reuses the same snap clip. It matches 8AGuide2.stl
    (which is in mm despite the name) to within 0.1%.
  - 8AGuide2-mm.stl is stale: it's an abandoned 6-up version with round
    disc fins, dropped because it needed support however it was oriented.
  - Converting from the .dae files was checked against a mesh built from
    the .dae itself, so an out-of-date STL doesn't get in the way.

- **RL02plug**: one shared RL02plug.scad, with a one-line 0.scad ... 7.scad
  for each drive number.
  - Keying is three bits, one per finger pad: right finger upper pad =
    bit 0, left lower = bit 1, left upper = bit 2. A pad is long for 1 and
    short for 0.
  - The number and READY are engraved 0.01" deep using OpenSCAD's text(),
    fitted to the measured size. The font is a setting (Liberation Serif),
    so the letter shapes won't exactly match SketchUp's.
- **rack-bracket**: one shared rack_bracket.scad, with a short file per
  version. They combine three choices: thin or thick strip, barbs or
  countersunk screw holes, and ball pins or slotted pins.
  - bracket-oriented is the slotted-pin bracket laid flat. It has square
    head pockets for loose pins, which are printed beside it.
  - On the brackets-oriented plate, the second bracket is the mirror
    image (opposite hand) of the first.

- **SwitchHandle8/switch-vrs.scad**: the hand-drawn curves are tidied
  into arcs about the pivot, as asked.
  - Radii: outer skin 0.39", window inner edge 0.3165", socket 0.0966",
    hub 0.117".
  - The handle is built in four bands across its width: full width, hub
    (|y| < 0.169), hook and toe (|y| < 0.108), and the centre web
    (|y| < 0.023, no windows).
  - Largest change from the drawing: the very bottom of the back curve sits
    about 0.004" lower than drawn.
  - The molds and the 16-up job were drawn around an earlier handle
    (square lever end, different toe, 1.230" long). As agreed, they're now
    built from switch-vrs.scad in switch_molds.scad, so they follow any
    change to the handle.
  - mold1: one cavity. Locating pins are on half A, with blind holes in
    half B.
  - mold2: two cavities, one turned end for end and nested. Pins are on
    half B, with through holes in half A.
  - mold16: eight mold2 units. A single tray holds the eight half-B units,
    with a pocket for the eight separate half-A blocks.
  - Vents: 0.06" holes from the back of half A to six fixed points on each
    cavity, plus one into each stub pin. The positions are kept from the
    drawings and turned with the handle. mold1's drawing had no pin vent;
    one was added on 2026-12-20 at the user's request.
  - Checked in mold2: every cavity stays inside its block (walls of at least
    0.096"), the cavities don't overlap, and every vent reaches its cavity.
  - switch16: the 16 handles have no overlaps, and the plate is within
    0.005" of the original's size.

## Readability pass (2026-12-20 10:09-10:12, ~3 min)

Rewrote point lists as arcs with named dimensions, and removed a
multmatrix, so the files read as design intent rather than SketchUp output.
- **11-70/1170Handle.scad**: the side profile is now arcs about named centres.
  - The arms' outer faces and the saddle are arcs about the pivot
    (r = 0.75" and 0.25").
  - The tip is r = 0.139". The arm ends are r = 0.0325".
  - Still within 0.2% of the STL. It moved from 0.05% because true arcs
    replace SketchUp's coarser facets.
- **CardGuide/8AGuide.scad**:
  - The flared lead-in is now a 0.084" bend, a 0.041" rounded tip and a
    0.1464" inner curve, drawn for one wall and mirrored for the other.
  - The snap clip is a `snap_clip()` module built around its own origin.
- **CardGuide/8AGuide2.scad**: places the clip with translate + rotate
  instead of multmatrix.
- Both card guides are still within 0.1% of the SketchUp exports.

## Batch export (2026-12-20)

`batch_dae.rb`, run from SketchUp 8's Ruby Console, exported all 75 .skp
files under 3D/ to .dae in about 35 s (0.2-1.6 s each, logged in
batch_dae.log). All 75 came out untriangulated and in inches.
- 41 of the files keep groups or components as nested nodes with
  transforms, even with flattening requested. The converter now applies
  those transforms.
- 58 of the 60 files that have an STL match it in overall size (within
  0.1 mm). The two that don't:
  - rack-bracket/brackets-oriented-mm.stl is actually in inches, like
    the .stl. The .dae matches it.
  - CardGuide/8AGuide2-mm.stl is stale (an abandoned round-fin version).
    8AGuide2.stl matches the .skp.
- Two AutoSave_*.skp files got exported too (11-70, wip/VHandle).

## Exporting from SketchUp 8

File, Export, 3D Model, COLLADA (.dae). Under Options:
- turn off Export Two-Sided Faces
- turn off Triangulate All Faces

- **ModuleStorage**: one `rack()` module in rack.scad draws all four racks.
  - ModuleRack.stl is a hollow 0.022" shell, open at the bottom, but
    ModuleRack.skp is solid. The .scad follows the .skp.
  - OMNI_hex_v7 has no .skp, so it was left alone.
- **Molex-AMP**: the curved bores make the .dae meshes hard to slice, so
  these were measured from the STLs.
  - 1-480459-0 (computer end): the drawing has a few 0.001-0.002" slips
    (the left ear is 0.061" thick, the right one 0.059"; parts of the
    bottom sit at 0.001"). The .scad uses round values: ears 0.06".
  - 1-480460-0 (terminal end) is symmetric, so one side is drawn and
    mirrored. Pin pitch is 0.204", not 0.2" as on the 459.
- **RK05**:
  - 12-10798 (bulb cover) matches its STL exactly. Note 12-10798.stl is
    in mm despite having no -mm in its name.
  - 12-12177 (tubing coupler) is cleaned up rather than copied: the
    drawing's tube is a slightly uneven 24-sided polygon whose centre
    wanders by up to 0.02", and its last straight run leans about 0.9 deg
    (the end sits 0.023" further out than the bend). The .scad uses a
    round tube centred on the origin, a 90 deg bend (centre-line radius
    1.0867" as drawn) and a vertical last run. The flange outline is the
    hull of six rounded corners and one sharp one, matching the drawing
    to within facet error.
  - The bend radius is smaller than the tube's outer radius, so the inside
    of the bend closes up completely, as in the drawing.
  - decal.scad was already OpenSCAD; RK05Template is a .dwg/.pdf (a
    different, flat part), so neither needed converting.
- **8AClip**: the two divots are at slightly different heights on the two
  faces (0.8256" and 0.7963" centres, as drawn); the .scad keeps that.
  Both divots are in the one model.
- **8IPanel/Bezel**: built from named parts (frame, plate, switch ledge,
  rib, lip, skirt, tabs, standoffs). Small pins and tap-drill holes are
  kept as drawn: 0.125" pins at the left end (marked #6-32 in the .skp),
  0.0625" holes in the standoffs, lip and skirt.
- **8ISwitch/Handle**: the wing tips are arcs about the pivot (0.708" out,
  0.646" inside); the drawing approximates them with three flats, so the
  .scad is up to ~0.01" fuller at the very tips.
- **HandleMold8**: phooky's STLs are in mm, but SketchUp read them as
  inches, so the .skp files and the STLs exported from them are 25.4
  times too big (952 mm long). switch_mold.scad works in mm at the real
  size: a 37.5 x 25 x 10 mm block. The left half (switch-mold) is the
  mirror image of the right; it's placed at Y = 0 rather than at the
  .skp's arbitrary 15.35 offset.
- **FCTester**:
  - TesterGuideFlipped.scad reuses TesterGuide.scad turned over (the
    drawing's copy is rotated a hair off true, up to 0.0008").
  - TesterGuide.skp also has the two small loose pins; the flipped
    version doesn't.
  - ModuleRack-mm.stl here has no .skp. It is a solid copy of
    ModuleStorage/ModuleRack (it matches that .skp exactly), so
    ModuleStorage/ModuleRack.scad covers it.
- **DIP**: one `carrier(pins)` module; the 14- and 16-pin versions differ
  only in the number of leg slots.
- **CardHandle**: CardHandle.scad is drawn fresh from CardHandle.skp
  (CardHandleL.scad was already OpenSCAD and is left alone). Its
  `grip()` module is reused by H-850.scad. The two wing tips are slightly
  unequal in the drawing ((-0.4168, 0.7129) and (-0.4245, 1.7343)); kept
  as drawn.
- **BA11MGuide**: the design's dimensions are round millimetres, so
  guide.scad is written in mm (no inch scaling).
- **xx2247**: all seven code notches at the tip turned out to be cut by
  the same round cutter (r 0.11" at 0.28" from the axis), just at
  different angles and lengths, so they're one list.
- **DataGeneral/Nova3Handle**: deferred (outside the PDP-8 scope). Started but not finished. It's a
  half-disc about the pivot with a tapering lever, side plates cut away
  around the hub, two pockets, a keel and detent tabs; several curves
  in the drawing don't share centres, so it needs more care. The
  ReadMe also says it still has fit issues.
- **Calcomp/knurl**: the internal thread (27 TPI, right hand) is made by
  twisting one cross-section of the threaded bore: going round the bore,
  the radius follows the thread profile shifted by the fraction of a
  turn. That reproduces the drawing's helix to within its faceting. The
  drawing's through bore is a 24-sided polygon; the .scad makes it round
  (r 0.369"), so it's a hair larger.
- **Calcomp pen holders**: the three sets share most parts, so the parts
  are modules in calcomp_parts.scad and each set file places them where
  its .skp has them. knurl.scad (the knob) and SpacePen.scad are reused.
  - The threaded ring is the knob's thread on its own (all thread, no
    core); its phase was fitted to the drawing.
  - Several of the drawings' parts aren't closed solids, so they could
    only be checked against the .dae face values, not the STL: the
    ring, the spool, the sleeve's cross hole, and the HP adapter.
  - The sleeve has two loose discs at the ends of its cross hole (a pin
    that was never finished); the .scad has the hole and no pin.
  - The HP adapter's bore is only drawn part way and its top is open; the
    .scad makes it a plain tube with the bore through, and keeps the
    cross pin that is drawn.
  - The two HP half tubes are drawn different lengths (4.71" and 4.67")
    and the lower one has a full end flange; kept as drawn.

