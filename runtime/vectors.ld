/* ld09 script for plmc09 --vectors programs: as ld09's default layout
   (code at -T's address, then the data), with segment 15, plmc09's vector
   table, at $FFF0.  ld09 writes S-records itself, each section at its
   address (an a.out file, and so objcopy09, would fill the gap between
   the data and $FFF0):

       ld09 -T0100 -Svectors.ld -L... -o prog.s19 -Cplm prog.o -lhooks -lplm */

OUTPUT_FORMAT(srec)

SECTIONS
{
    .text 0x0100 : SUBALIGN(4)
    {
        __btext = .;
        *(LOC0)
        *(COMMON0)
        *(LOC1)
        *(COMMON1)
        __etext = .;
    }

    .data __etext : SUBALIGN(4)
    {
        __bdata = .;
        *(LOC2) *(COMMON2)
        *(LOC3) *(COMMON3)
        *(LOC4) *(COMMON4)
        *(LOC5) *(COMMON5)
        *(LOC6) *(COMMON6)
        *(LOC7) *(COMMON7)
        *(LOC8) *(COMMON8)
        *(LOC9) *(COMMON9)
        *(LOC10) *(COMMON10)
        *(LOC11) *(COMMON11)
        *(LOC12) *(COMMON12)
        *(LOC13) *(COMMON13)
        *(LOC14) *(COMMON14)
        __edata = .;
        __end = .;
    }

    .vectors 0xFFF0 :
    {
        KEEP(*(LOC15))
    }

    ASSERT(SIZEOF(.vectors) == 16, "the vector table (plmc09 --vectors) must be 16 bytes")
}
