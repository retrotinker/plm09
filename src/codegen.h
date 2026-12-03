/* plmc09 code generator */
#ifndef CODEGEN_H
#define CODEGEN_H

#include "ast.h"

#include <stdio.h>

typedef struct CodegenOptions {
    int vectors;        /* emit the vector table (reset and interrupts) */
    int os9;            /* OS-9 program module: position-independent code,
                           U-relative data */
    unsigned stack;     /* --os9: stack space reserved in the data area */
    unsigned memory;    /* --os9: bytes of the data area for MEMORY */
    const char *name;   /* --os9: module name, or NULL for the program name */
} CodegenOptions;

/* write the assembly for a checked program: an as09 object for ld09, or
   (--os9) lwasm source for an OS-9 module */
void codegen(FILE *f, const Program *prog, const CodegenOptions *opt);

#endif
