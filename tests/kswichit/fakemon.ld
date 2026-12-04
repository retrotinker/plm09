/* ld09 script for tests/kswichit/fakemon.s: the monitor at $C000 and the
   vectors at $FFF6, written as S-records */
OUTPUT_FORMAT(srec)
SECTIONS
{
    .code 0xC000 : { *(LOC0) }
    .cpu 0xFFF6 : { *(LOC15) }
}
