/* ld09 script for tests/coco/fakerom.s: each part at the ROM's address,
   written as S-records (ld09 -A PROG=0x3000 gives the program's address) */
OUTPUT_FORMAT(srec)
SECTIONS
{
    .vectors 0xA000 : { *(LOC1) }
    .code 0xA100 : { *(LOC0) }
    .cls 0xA928 : { *(LOC2) }
    .cpu 0xFFF6 : { *(LOC15) }
}
