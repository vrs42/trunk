# Rebuild the STL (and, on request, 3MF) files from the OpenSCAD sources.
#
#   make            STLs that are out of date (same as "make stl")
#   make 3mf        3MFs that are out of date (meshes only: no plates or
#                   slicer settings, so they don't replace slicer projects)
#   make all3       both
#   make -j8 ...    in parallel
#   make clean      forget the dependency records (rebuilds everything next time)
#
# Each .scad that draws something becomes <name>-mm.stl beside it. OpenSCAD's
# -d option records every file a build read (including use <...> files), so
# editing a shared file such as Calcomp/knurl.scad rebuilds everything that
# uses it.
#
# Uses OpenSCAD's fast Manifold engine if this OpenSCAD has it (development
# snapshots do; the 2021.01 release doesn't, and works, but slowly).

OPENSCAD  ?= openscad
# --backend=manifold in current snapshots, --enable=manifold in older ones
SCADHELP  := $(shell $(OPENSCAD) --help 2>&1)
ifneq ($(findstring --backend,$(SCADHELP)),)
  FAST := --backend=manifold
else ifneq ($(findstring manifold,$(SCADHELP)),)
  FAST := --enable=manifold
endif
SCADFLAGS ?= -q $(FAST)
DEPDIR    := .deps

# .scad files that only hold modules for other files (they draw nothing)
LIBS := Calcomp/calcomp_parts.scad \
        DIP/dip_carrier.scad \
        HandleMold8/switch_mold.scad \
        ModuleStorage/rack.scad \
        RL02plug/RL02plug.scad \
        SwitchHandle8/switch_molds.scad \
        rack-bracket/rack_bracket.scad

# folders to leave alone (third-party code, unfinished work)
SKIP := gridfinity-rebuilt-openscad/% wip/%

SCAD := $(filter-out $(LIBS) $(SKIP),$(wildcard */*.scad))
STL  := $(SCAD:.scad=-mm.stl)
3MF  := $(SCAD:.scad=-mm.3mf)

# FillerPanel/6u.scad draws several things, picked with "part": the whole
# frame is 6u-mm.stl, and the four kit quarters are 6u-BL-mm.stl etc.
QUARTERS := $(foreach q,BL BR TL TR,FillerPanel/6u-$(q)-mm.stl)
STL      += $(QUARTERS)
3MF      += $(QUARTERS:.stl=.3mf)

FillerPanel/6u-mm.stl FillerPanel/6u-mm.3mf: DEFS = -D 'part="frame"'

.PHONY: stl 3mf all3 clean list
stl: $(STL)
3mf: $(3MF)
all3: stl 3mf

define build
	@mkdir -p $(DEPDIR)/$(dir $@)
	$(OPENSCAD) $(SCADFLAGS) $(DEFS) -d $(DEPDIR)/$@.d -o $@ $<
endef

%-mm.stl: %.scad
	$(build)
%-mm.3mf: %.scad
	$(build)

FillerPanel/6u-%-mm.stl: DEFS = -D 'part="$*"'
FillerPanel/6u-%-mm.3mf: DEFS = -D 'part="$*"'
FillerPanel/6u-%-mm.stl: FillerPanel/6u.scad
	$(build)
FillerPanel/6u-%-mm.3mf: FillerPanel/6u.scad
	$(build)

# show what would be built from what
list:
	@$(foreach f,$(STL),echo $(f);)

clean:
	rm -rf $(DEPDIR)

-include $(wildcard $(STL:%=$(DEPDIR)/%.d) $(3MF:%=$(DEPDIR)/%.d))
