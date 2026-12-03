# Two PL/M modules compiled with plmc09, assembled by as09 and linked by
# ld09 with the runtime and the sim hooks, using an installed plm09.  The
# main module (main.plm) is the one with statements.
.PHONY: all demo clean

all: demo

PLM09_SHARE ?= /usr/share/plm09
RUNTIME = $(PLM09_SHARE)/runtime
PLMC ?= plmc09
SIM6809 ?= sim6809
AS09 ?= as09
LD09 ?= ld09
OBJCOPY09 ?= objcopy09

%.s: %.plm
	$(PLMC) -o $@ $<

%.o: %.s
	$(AS09) -o $@ $<

demo.s19: main.o util.o
	$(LD09) -T0100 -L$(RUNTIME) -L$(RUNTIME)/sim -o demo.aout -Cplm $^ -lhooks -lplm
	$(OBJCOPY09) -O srec demo.aout $@

demo: demo.s19
	$(SIM6809) $<

clean:
	rm -f *.s *.o *.aout *.s19
