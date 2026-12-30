BIN	= ~/Verilog/bin
EAGLE	= ~/Eagle

# Whole machines: the PDP-12 and the FPP12 variants.
DESIGNS	= PDP12-master PDP12A-master FPP12A-AE-draft FPP12A-AB-draft FPP12-N-draft
SCH_PDP12-master	= $(EAGLE)/projects/DEC/PDP12/PDP12-master.sch
SCH_PDP12A-master	= $(EAGLE)/projects/DEC/PDP12/PDP12A-master.sch
SCH_FPP12A-AE-draft	= $(EAGLE)/projects/DEC/FPP12/FPP12A-AE-draft.sch
SCH_FPP12A-AB-draft	= $(EAGLE)/projects/DEC/FPP12/FPP12A-AB-draft.sch
SCH_FPP12-N-draft	= $(EAGLE)/projects/DEC/FPP12/FPP12-N-draft.sch

all:	$(DESIGNS)

# Short names.
pdp12:	PDP12-master
pdp12a:	PDP12A-master
fpp12a:	FPP12A-AE-draft FPP12A-AB-draft
fpp12:	FPP12-N-draft

include $(BIN)/eagle.mk
$(foreach d,$(DESIGNS),$(eval $(call design,$(d),$(SCH_$(d)))))

.PHONY:	all pdp12 pdp12a fpp12a fpp12
