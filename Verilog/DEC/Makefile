BIN	= ~/Verilog/bin
EAGLE	= ~/Eagle
FAILS	= lbrtst M8416C M8416P M8416V1

# Every folder here is a module; its schematic is found under Mxxx by name,
# whatever the parent folder is called (M220C is in Mxxx/M220).
DIRS	:= $(filter-out $(FAILS),$(patsubst %/.,%,$(wildcard */.)))
$(foreach d,$(DIRS),$(eval SCH_$(d) := $(firstword $(wildcard $(EAGLE)/projects/DEC/Mxxx/*/$(d).sch))))
DESIGNS	:= $(foreach d,$(DIRS),$(if $(SCH_$(d)),$(d)))
NOSCH	:= $(filter-out $(DESIGNS),$(DIRS))

all:	$(DESIGNS)
	$(if $(NOSCH),@echo "no schematic for: $(NOSCH)")

include $(BIN)/eagle.mk
$(foreach d,$(DESIGNS),$(eval $(call design,$(d),$(SCH_$(d)))))

.PHONY:	all
