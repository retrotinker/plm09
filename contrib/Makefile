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
LWASM ?= lwasm -9

ifeq ($(TARGET), sim)
# an object for as09, linked by ld09 with the runtime and the sim hooks
%.s: %.plm
	$(PLMC) -o $@ $<

%.o: %.s
	$(AS09) -o $@ $<

%.s19: %.o
	$(LD09) -T0100 -L$(RUNTIME) -L$(RUNTIME)/sim -o $*.aout -Cplm $< -lhooks -lplm
	$(OBJCOPY09) -O srec $*.aout $@

%: %.s19
	$(SIM6809) $<
else ifeq ($(TARGET), os9)
# an OS-9 program module, assembled by lwasm with the runtime and the hooks
%.asm: %.plm
	$(PLMC) --os9 -o $@ $<

%.mod: %.asm
	$(LWASM) -f os9 -I $(RUNTIME) -I $(RUNTIME)/os9 -o $@ $<

%: %.mod
	$(SIM6809) --os9 $<
else
$(error unknown TARGET: $(TARGET))
endif

clean:
	rm -f *.s *.o *.aout *.s19 *.asm *.mod
