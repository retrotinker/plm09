/* plmc09 code generator */
#ifndef CODEGEN_H
#define CODEGEN_H

#include "ast.h"

#include <stdio.h>

typedef struct CodegenOptions {
    int vectors;        /* emit the vector table (reset and interrupts) */
    int os9;            /* OS-9 program module: position-independent code,
                           U-relative data */
    unsigned memory;    /* --os9: bytes of the data area for MEMORY */
} CodegenOptions;

/* write the assembly for a checked program: an as09 object for ld09 (with
   --os9, for an OS-9 module: ld09 -i, objcopy09 -O os9) */
void codegen(FILE *f, const Program *prog, const CodegenOptions *opt);

#endif
