# eagle.mk - rules to turn Eagle schematics into Verilog.
#
# Include this from a Makefile that sets:
#   BIN      folder holding pinlst, topld.pl, smaller.pl and cupl2v.pl
#   DESIGNS  design names; each is built in a subfolder of the same name
#   SCH_x    the schematic for design x (one per design)
# then:  $(foreach d,$(DESIGNS),$(eval $(call design,$(d),$(SCH_$(d)))))
#
# Each design x gets x/xpins.txt, x/xprts.txt, x/x.PLD, x/xX.PLD and x/x.v.
# pinlst writes x/x... itself, so it runs in this folder; topld.pl and
# the rest run inside x/.  topld.pl's messages go to x/topld.log.

define design
$(1)/$(1)prts.txt: $(1)/$(1)pins.txt
$(1)/$(1)pins.txt: $(2) $$(BIN)/pinlst
	$$(BIN)/pinlst $(2)
	touch $(1)/$(1)pins.txt $(1)/$(1)prts.txt

$(1)/$(1).PLD: $(1)/$(1)pins.txt $(1)/$(1)prts.txt $$(BIN)/topld.pl
	cd $(1) && $$(BIN)/topld.pl $(1) 2>topld.log || (cat topld.log; exit 1)

$(1)/$(1)X.PLD: $(1)/$(1).PLD $$(BIN)/smaller.pl
	cd $(1) && $$(BIN)/smaller.pl $(1).PLD >$(1)X.tmp && mv $(1)X.tmp $(1)X.PLD

$(1)/$(1).v: $(1)/$(1)X.PLD $$(BIN)/cupl2v.pl
	cd $(1) && $$(BIN)/cupl2v.pl $(1)X.PLD >$(1).tmp && mv $(1).tmp $(1).v

$(1): $(1)/$(1).v
.PHONY: $(1)
endef
