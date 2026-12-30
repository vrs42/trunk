BIN	= ~/Verilog/bin
EAGLE	= ~/Eagle
DIRS	= M002A M002X M050B M050X M051B M051X M121B M121D M121X M129A M129X \
	M159A M159X M161x M163A M163X M1701D M1701X M1713A M1713X M191C M191X \
	M202B M202X M204D M204X M220X M240B M240X M242A M242X M2500D M2500X \
	M3020A M3020X M302D M302K M302X M311A M312B M312C M502A M502B M502X \
	M507A M507X M515C M515X M597D M602A M602X M611A M611B M611X M622A \
	M622X M627A M627C M627E M627X M632B M632X M652A M652X M697D M7672n \
	M8340X M8341X M8399A M850A M850x M850X M885E M896n M900X M901B M901X \
	M903B M903X M906A M906X M908B M908X M930C
FAILS	= lbrtst M8416C M8416P M8416V1

all:	$(DIRS)
	for i in $?; do (cd $$i; make -f ../Makefile $$i.v); done

# These two rules are failing because only one % is expanded per dependency.
# Which is wrong anyway -- the parent directory omits the version.
%pins.txt: $(EAGLE)/projects/DEC/Mxxx/%/%.sch $(BIN)/pinlst
	$(BIN)/pinlst $<

%prts.txt: $(EAGLE)/projects/DEC/Mxxx/%/%.sch $(BIN)/pinlst
	$(BIN)/pinlst $<

%.PLD: %pins.txt %prts.txt $(BIN)/topld.pl
	$(BIN)/topld.pl $(@:.PLD=)

%E.PLD: %.PLD
	cp $< $@

%X.PLD: %.PLD $(BIN)/smaller.pl
	$(BIN)/smaller.pl $< >vv || (rm vv; exit 1)
	$(BIN)/smaller.pl vv >$@ || (rm $@; exit 1)

%.v: %X.PLD $(BIN)/cupl2v.pl
	$(BIN)/cupl2v.pl $< >vv || (rm vv; exit 1)
	mv vv $@
