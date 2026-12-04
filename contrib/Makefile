.PHONY: all clean

all: hello sum

# Supported TARGET values are "sim" (the default) and "os9"
TARGET ?= sim

PLM09_SHARE = /usr/share/plm09
RUNTIME = $(PLM09_SHARE)/runtime
PLMC ?= plmc09
SIM6809 ?= sim6809
AS09 ?= as09
LD09 ?= ld09
OBJCOPY09 ?= objcopy09

%.o: %.s
	$(AS09) -o $@ $<

ifeq ($(TARGET), sim)
# an object for as09, linked by ld09 with the runtime and the sim hooks
%.s: %.plm
	$(PLMC) -o $@ $<

%.s19: %.o
	$(LD09) -T0100 -L$(RUNTIME) -L$(RUNTIME)/sim -o $*.aout -Cplm $< -lhooks -lplm
	$(OBJCOPY09) -O srec $*.aout $@

%: %.s19
	$(SIM6809) $<
else ifeq ($(TARGET), os9)
# an OS-9 program module: linked with its data at 0 (-i), then given its
# header, name and CRC by objcopy09
%.s: %.plm
	$(PLMC) --os9 -o $@ $<

%.mod: %.o
	$(LD09) -i -L$(RUNTIME) -L$(RUNTIME)/os9 -o $*.aout -Cplmos9 $< -lhooks -lplm
	$(OBJCOPY09) -O os9 -n $* -v 1 -d 256 $*.aout $@

%: %.mod
	$(SIM6809) --os9 $<
else
$(error unknown TARGET: $(TARGET))
endif

clean:
	rm -f *.s *.o *.aout *.s19 *.mod
