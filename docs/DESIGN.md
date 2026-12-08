# plm09: a minimal PL/M to 6809 compiler

This is the design document as built. It started as the approved project
plan; sections now describe what was implemented, and
[Milestones](#milestones) records where the implementation differs from
the plan. The user manual is `plmc09.md` (PDF alongside); the simulator's is in the sim6809 project.

## Context
`plmc09` is a Linux compiler, written in C11, for a "tiny core" subset of PL/M-80. It produces 6809 assembly for mc6809-tools' as09 (bcc09's until its 2.0.0), linked by ld09 with plm09's runtime libraries (0.7.0 on; before, lwasm). Everything machine-specific lives in a hooks library chosen at link time (`-Lruntime/TARGET -lhooks`). Hooks are provided for the simulator, the Tandy Color Computer under Color BASIC, OS-9/NitrOS-9, FLEX 9, and an MC6850 ACIA board (template). With `--os9` the compiler emits position-independent, reentrant OS-9 program modules.

Testing is automated with `sim6809`, a headless 6809 simulator kept in the same repo. The CoCo hooks are also tested automatically on an emulated CoCo 2 under XRoar (the `xroar` suite).

**Status:** milestones M0–M10 are complete. Since then, these have been added:
- the Color Computer hooks, with their two test suites
- the PDF manuals
- OS-9 support (`--os9`, the OS-9 hooks, `sim6809 --os9`, and the `os9` and `nitros9` suites)
- FLEX support (the FLEX hooks, `srec2flex`, `sim6809 --flex`, and the `flex` suite)
- the move to bcc09's as09 and ld09 (0.7.0; see [Runtime libraries](#runtime-libraries-as09ld09))

Until 0.7.0 the output was lwasm source; probes of lwasm 4.24 settled its design (history; see [Runtime libraries](#runtime-libraries-as09ld09) for as09):
- **lwasm defaults to 6309 mode.** Generated files contain `PRAGMA 6809` and every build passes `-9`.
- **`-f srec` carries load addresses and the entry point.** It writes `END label` as the S9 record, and `RMB` emits no bytes. S-records are therefore the format the simulator loads.
- **One lwasm run per program by default.** The runtime and hooks are pulled in with `INCLUDE`. (This was first chosen because lwlink was thought unable to write srec; lwlink 4.24 does write it, which `--obj` relies on, below.)
- **Object files (`--obj`, until 0.7.0), from later probes:**
  - `lwasm -f obj` rejects `SETDP` (so crt0 skips it under `RT_OBJ`);
  - `PRAGMA undefextern` turns undefined names into imports;
  - `PRAGMA export` exports exactly the symbols defined while it is on;
  - `lwlink -f srec -e SYM` writes S1 records and an S9 entry record, with the code at `$0400` under its built-in script. `--section-base` has no effect on srec output, but a script (`runtime/plm09.link`) places the sections; a script must define `basesympat`/`lensympat` itself if `s_SECT`/`l_SECT` are wanted.
- **Listings need `--list=FILE`.** A separate `-l FILE` fails.
- **`,PCR` forward references** always get a 16-bit offset.

## Repository
The repository is `/home/linville/claude/plm09/`, a git repo with one commit per milestone. All paths below are relative to it.

## Layout
```
Makefile  README.md  CLAUDE.md  TODO (plans)  LICENSE (MIT)  plm09.spec (Fedora RPM)  plm09.rpmlintrc  .gitignore
src/      main.c util.[ch] lexer.[ch] ast.[ch] parser.[ch] symtab.[ch] sema.[ch] codegen.[ch]
runtime/  crt0.s (-> crtplm.o)  mul16.s div16.s copy.s time.s parity.s (-> libplm.a)
          sim/ coco/ flex/ simon6809/ kswichit/ searle6809/  hooks.s (-> libhooks.a, chosen with -L)
          example/hooks.s (template: copy, assemble, link in place of -lhooks)
            (make builds the .o and .a files in place; see "Runtime libraries")
          vectors.ld (ld09 script for --vectors programs: segment 15 at $FFF0, S-records)
          crt0os9.s (-> crtplmos9.o, OS-9 modules)  os9/hooks.s (-> libhooks.a)
tests/    run_tests.sh
          rt/*.s+.out, rt/harness.s (the runtime libraries called from assembly, with check routines)
          lex/*.plm+.tok  parse/*.plm+.ast  err/*.plm+.err
          run/*.plm+.out[+.rc][+.in]
          obj/NAME/main.plm + other modules + main.out[+.rc][+.in] (programs of several modules)
          coco/*.plm+.out[+.in][+.rc][+.screen][+.keys], coco/fakerom.s + .ld (EXEC at PROG: ld09 -A PROG=...)
          coco/obj/ main.plm util.plm main.out (two modules linked at $0E00)
          kswichit/fakemon.s + .ld (stand-in monitor), flex/done.s mark.s (dragonflex helpers)
          nitros9/done.s (completion signal for the nitros9 suite)
          gen/exprgen.c (random expressions + C reference evaluator)
tools/    coco_screen.py (decodes the CoCo text screen from an XRoar snapshot)
          rpmdocs.py (the RPM's documentation patch: runtime paths to the installed ones)
contrib/  Makefile hello.plm sum.plm (example programs built with an installed plm09: TARGET=sim or os9; %doc in the RPM)
          obj/ main.plm util.plm Makefile (two modules, linked by ld09)
docs/     DESIGN.md  plmc09.md/.pdf  tex/footnotehyper.sty
          man/plmc09.1 (man page)
```

**Makefile targets**

| Target | Effect |
|---|---|
| `all` | builds the runtime libraries (`make runtime`: as09 and ar09, `AS09`/`AR09`) and `build/plmc09` with `-std=c11 -Wall -Wextra $(WERROR) $(CPPFLAGS) $(CFLAGS)` and `$(LDFLAGS)`; `CFLAGS` (default `-O2 -g`) and `LDFLAGS` can be replaced, as rpmbuild does, and `WERROR` (default `-Werror`) is emptied by the spec; `VERSION` (0.7.1) becomes `PLM09_VERSION`, printed by `--version` |
| `install` | copies `plmc09` to `$(DESTDIR)$(BINDIR)` and its man page to `$(DESTDIR)$(MANDIR)/man1`, and `runtime/` to `$(DESTDIR)$(DATADIR)/plm09/runtime`; `BINDIR` defaults to `$(PREFIX)/bin`, `MANDIR` to `$(PREFIX)/share/man`, `DATADIR` to `$(PREFIX)/share`, `PREFIX` to `/usr/local` |
| `rpm`, `srpm` | `git archive` of the tag `v$(VERSION)` (HEAD if there is none yet; the same files as GitHub's release archive, the spec's `Source0`) to `build/rpm/SOURCES/plm09-$(VERSION).tar.gz`, and `plm09-$(VERSION)-datadir.patch` (a copy of the tarball's README, plmc09.md and plmc09.1 converted by `tools/rpmdocs.py $(rpm --eval %{_datadir})`, diffed against the original), then (for `rpm`, after removing earlier builds' `RPMS` and `SRPMS`) `rpmbuild -ba`/`-bs plm09.spec` with `_topdir` `build/rpm`; the spec applies the patch, checks it names `%{_datadir}/plm09/runtime`, rebuilds the PDFs (`make -B docs`, hence its pandoc and TeX BuildRequires) for the noarch subpackage `plm09-doc`, and `%check` runs rt, man, lex, parse, err, run, obj and fuzz (with sim6809 from its BuildRequires) |
| `test` | runs the suites rt, man, lex, parse, err, run, coco, xroar, os9, nitros9, flex, dragonflex, simon6809, kswichit, searle6809, fuzz |
| `rt-test`, `man-test`, `lex-test`, `parse-test`, `err-test`, `run-test`, `coco-test`, `xroar-test`, `nitros9-test` | one suite each |
| `os9-test OS9N=25` | the os9 suite, with OS9N fuzz seeds |
| `flex-test FLEXN=25` | the flex suite, with FLEXN fuzz seeds |
| `fuzz-test N=200` | the fuzz suite, with N seeds |
| `run F=x.plm` | compile, assemble and run one program |
| `docs` | build `docs/*.pdf` from the Markdown (pandoc + xelatex) |
| `clean` | remove `build/` and the runtime libraries' objects |

**CI.** `.github/workflows/ci.yml`: `make test` with gcc and clang in a `fedora:44` container, against sim6809 and mc6809-tools' as09, ar09, ld09 and objcopy09 built from their masters; xroar, nitros9, dragonflex, simon6809 and searle6809 skip there.

**Test pipeline** (the `run` suite)
```
plmc09 [PLMCARGS] t.plm -o t.s
as09 -o t.o -l t.lst t.s
ld09 -T0100 [LDARGS] -Lruntime -Lruntime/sim -o t.aout -Cplm t.o -lhooks -lplm
objcopy09 -O srec t.aout t.s19     # (with --vectors, -Sruntime/vectors.ld has ld09 write t.s19)
sim6809 t.s19 < t.in          # /dev/null if there is no .in file
```
- The runner compares stdout, plus a final `rc=N` line, with `.out` and `.rc` (default 0).
- A first line `/* PLMCARGS: ... */` in the source passes extra compiler options, and a `/* LDARGS: ... */` line in the first two ld09 options (`-T2000`). Tests with either run only in the run suite (`sim_only`).
- Any ld09 output (a warning, such as an import in the wrong segment) fails the test.
- Err tests accept a `PLMCARGS` first line too, which is how the option-conflict errors are tested.
- The run suite also checks that the `runtime/example` hooks assemble and link with compiled code, in place of `-lhooks`.
- Intermediate files and `.diff` files go to `build/tests/`.

## Language subset (tiny core)
**Source**
- Input is case-insensitive.
- `$` is ignored inside identifiers and numbers.
- Comments are `/* */`.
- Identifiers start with a letter. `_` is not allowed, which keeps generated labels collision-free.
- Numbers take an optional base suffix `H B O Q D`. A hex number must start with a digit. Values must fit in 16 bits.
- Constants of one or two characters (`'A'`, `'AB'`) are numeric values, and `''` is a quote character. Longer strings are rejected.
- All PL/M reserved words are reserved, including ones for features that aren't implemented.

**Program structure**
- A program is `NAME: DO; decls stmts END [NAME];`, optionally followed by `EOF`.
- Declarations: `DECLARE X BYTE`, `DECLARE (A,B) ADDRESS`, `DECLARE A(10) BYTE`, `DECLARE (A,B)(5) ADDRESS`, `DECLARE X LITERALLY 'text'`, or a comma-separated list. They must precede the statements of their block.
- Labels and GOTO (manual 5.3, 9.1–9.3):
  - Any executable statement may carry labels (`A: B: stmt`).
  - A label is implicitly declared in the smallest enclosing block. Every DO block, of any kind, and every procedure is a block; an IF isn't.
  - Labels may be used before their definition.
  - A label on a DO statement belongs to the enclosing block.
  - A GOTO may target any visible label, so not one inside a nested block. Leaving a procedure is allowed only to a label at the outer level of the main program.
- BASED variables (manual 3.6.3):
  - `X BASED P` must come right after the name, and the base must be an already declared ADDRESS scalar that isn't BASED.
  - A BASED variable has no storage; every reference uses P's value at that moment.
  - BASED arrays are allowed. Parameters and iterative DO indexes can't be BASED.
- The dot operator (manual 4.1.3) gives an ADDRESS:
  - `.X`, `.A(i)`, and `.A` (element 0)
  - for a BASED variable, the base's value (plus the element offset)
  - `.P` for an outer-level procedure written without arguments
  - `.(constant list)` for numbers 0–255 and strings, stored with the code
- LITERALLY (PL/M-80 manual 6.4) is a parameterless macro whose text, up to 255 characters, is substituted as tokens:
  - Literals are block-scoped, and an inner declaration of any kind hides an outer literal.
  - A name can't be declared twice in one block if either declaration is a literal.
  - A LITERALLY can't be factored or dimensioned.
  - A literal that expands more than 32 levels deep is reported as recursive.
- Arrays:
  - The dimension is a numeric constant, 1–65535, and the array must fit in 64 KB.
  - `A(i)` is an element, usable in expressions and as an assignment target. Subscripts are any expression, zero-extended, and not range-checked.
  - An unsubscripted `A` means `A(0)`.
  - Arrays can't be parameters.
  - `LENGTH(A)`/`LAST(A)` are folded to constants, BYTE if 255 or less and ADDRESS otherwise (manual 11.1.2), unless the name is declared by the user. `SIZE(X)` is folded to an ADDRESS constant. Until the structures change they were always ADDRESS, which deviated from the manual.
  - `HIGH`, `LOW`, `DOUBLE`, `SHL`, `SHR`, `ROL`, `ROR` (manual 11.1.3–11.1.4), also only where the name isn't declared, become `E_BUILTIN` (`check_value_builtin`) and are compiled inline by `gen_builtin`, so no hooks or runtime routines are involved. A count of 0 (undefined in PL/M-80) leaves the pattern unchanged.
- INITIAL and DATA (manual 6.2.9):
  - Value lists (numbers, strings of any length, location reference ± numbers) fill a declaration's scalars in storage order, across factored names. They may be shorter than the declaration but not longer.
  - `(*)` takes the dimension from the list.
  - INITIAL is allowed only at the outer level of the main program; DATA anywhere, and it can't be assigned.
  - BASED variables and parameters can't be initialized.
- Structures (manual 3.5, 6.2.7):
  - `STRUCTURE (m [(dim)] BYTE|ADDRESS, ...)` is a type, usable with dimensions, factoring and BASED.
  - Members can't be factored, BASED or structures, and are laid out contiguously in order.
  - References are `X.M`, `X(i).M`, `X.M(j)` and `X(i).M(j)`.
  - Whole structures, or elements of structure arrays, can be used only as operands of `.` and the built-ins, which also allow the `LIST.M` shorthand.
  - Structures can't be parameters or iterative DO indexes.
- Names must be declared before use. Inner declarations hide outer ones.
- Procedures:
  - `P: PROCEDURE (a,b) [BYTE|ADDRESS] [EXTERNAL]; ... END [P];`
  - Parameters must be declared in the procedure body.
  - Procedures may be nested.
  - A typed procedure with no parameters is called by naming it in an expression.
  - The body of an EXTERNAL procedure may only declare its parameters.

**Statements**
- assignment, including multiple targets `A,B(i) = e` (evaluated once)
- `IF/THEN/ELSE`; ELSE binds to the nearest IF
- `[L:] DO; ... END [L];` (may declare variables), and `[L:] DO WHILE e;`, `[L:] DO I = a TO b [BY c];` and `[L:] DO CASE e;`, which may not
- iterative DO follows PL/M-80 manual 5.1.4:
  - the start value is evaluated once
  - the limit is re-evaluated before each pass, and the loop exits when the index is greater than it
  - the step is re-evaluated after each pass, and the loop exits when adding it wraps around
  - all three are converted to the index's type
  - the index must be a scalar variable
- DO CASE: cases count from 0, and null statements are cases. The manual leaves an out-of-range selector undefined; plmc09 range-checks it and runs no case.
- `CALL`, `RETURN [e]`, `HALT`, and the empty statement

**Operator precedence**, highest first:
1. unary `-` and `+`
2. `* / MOD`
3. `+ -`
4. relationals
5. `NOT`
6. `AND`
7. `OR XOR`

Operators group left to right.

**Semantics** (PL/M-80)
- BYTE is 8-bit unsigned and ADDRESS is 16-bit unsigned. All comparisons are unsigned.
- Constants of 255 or less are BYTE.
- `+ - MOD AND OR XOR`: BYTE op BYTE gives BYTE (wrapping at 8 bits for `+ -`). If either side is ADDRESS, the result is ADDRESS.
- `*` and `/` always give an ADDRESS result. `MOD` follows the `+ -` rule (BYTE MOD BYTE is BYTE). This was verified against the z80pack PL/M-80 language summary; the primary source is Intel's PL/M-80 Programming Manual (9800268B). The plan originally had MOD always giving ADDRESS, and was corrected before M8.
- One-character string constants are BYTE and two-character ones ADDRESS.
- Unary `-` and `NOT` keep their operand's type.
- Relationals give 0FFH or 0.
- IF and WHILE test only bit 0 of the condition.
- AND and OR are evaluated in full, without short-circuiting.
- `PLUS`/`MINUS` follow the `+ -` typing and add/subtract the carry (borrow); `SCL`/`SCR` rotate through it, `DEC` uses it and the half carry, and `CARRY`/`ZERO`/`SIGN`/`PARITY` read the flags. The 8080 compiler uses the CPU flags, which the manual calls unpredictable; plmc09 defines them as those of the last `+ - PLUS MINUS SCL SCR DEC` executed and keeps them in memory, as far as the program needs them: the carry (and, for BYTE operations when DEC is used, the half carry) in `RT_CC`, by `ROL` (or `TFR CC,A`/`STA`); the result in `RT_RES`. PLUS, MINUS, SCL and SCR get the carry back with `LSR`; DEC puts carry and half carry into CC (leaving I and F) before `DAA`. Interrupt entry code saves and restores them.
- **No I/O ports:** PL/M-80's `INPUT(n)`/`OUTPUT(n)` (the 8080's `IN`/`OUT`) have no 6809 counterpart, so they are not provided: sema (`lookup()`) reports an undeclared `INPUT` or `OUTPUT` as not supported, pointing to a BYTE variable AT the device's address, and a program may declare the names for itself. (In 0.1.0 they were mapped to the bytes at `RT_PORTS + n`, an address from the hooks.)
- **TIME** is `RT_TIME`, a loop of 8 × `RT_TIMEK` + 8 cycles per 100 µs, from the hooks' `RT_CYCLES100`. **MOVE** uses `RT_COPY`. **MEMORY** is ld09's `__end`, the end of the program's data (sema's predeclared name; `sema_uses_memory` makes codegen import it in `.DATA`), or in an OS-9 module the label `RT_MEMORY` (`--memory` bytes of its data area). **STACKPTR** is `TFR S,D` / `TFR D,S`.
- Assigning ADDRESS to BYTE keeps the low byte. BYTE to ADDRESS zero-extends. Arguments and RETURN values are converted to the declared type.
- Division by zero gives a quotient of 0FFFFH and a remainder equal to the dividend. This is documented as something not to rely on.
- The order in which operands are evaluated is unspecified. The code generator evaluates the right operand first, except when it can be used directly as an instruction operand.

**Procedures** use static storage, as in classic PL/M, unless they are REENTRANT:
- Parameters and locals get fixed RAM slots, so every access is a plain extended-address access.
- Nested procedures can reach outer variables directly.
- Sema rejects recursion through procedures that aren't REENTRANT: for each one, `check_recursion` searches the call graph for a path back to it and reports the cycle.
- A typed procedure whose last statement can fall through (not RETURN, HALT, GOTO, or an IF/ELSE or DO block ending in them) gets a warning.
- **REENTRANT** procedures (outer level only, no nested procedures, not EXTERNAL) keep parameters and locals in a stack frame addressed through Y:
  - Prologue `PSHS Y`, `LEAS -n,S`, `TFR S,Y`; epilogue `LEAS n,Y`, `PULS Y,PC`. Callers push the arguments in their declared widths and remove them with `LEAS`.
  - Sema's `layout_frame()` assigns the offsets after the body is checked (variables from 0, arguments above the saved Y and return address); codegen emits them as `EQU`s before the procedure, and `var_ref()` adds `,Y`.
  - Y must survive calls: ordinary procedures and the runtime don't use it, and EXTERNAL calls save it when the program has any REENTRANT procedure.
  - `check_block` predeclares the main program's REENTRANT procedures (`Symbol.pending`) so REENTRANT procedures can call them before their declaration, as the manual allows.
- `Symbol.dim` holds array sizes. `Symbol.storage` is `ST_FRAME` for the variables of REENTRANT procedures (Y-relative).

**LITERALLY in the parser.** Substitution happens in the parser's token buffer, so sema and codegen never see literals.
- **Lexer:** strings are `T_STRING` tokens. The parser turns one- and two-character strings into constants, and `lex_tokens()` tokenizes a literal's text, located at the place it is used.
- **PUBLIC procedures:** sema checks them (outer level, not EXTERNAL, not a register name) and lists them in `sema_public_procs`. Codegen's `emit_public_entry()` writes, after the procedure, an entry under its own name for EXTERNAL-convention callers: it copies the stacked words (argument i of n at `2+2*(n-1-i),S`) into the parameter slots and jumps to `P_X`, or, for a REENTRANT procedure, pushes them again in their declared widths, calls it and pops them.
- **Modules:** every as09 output is an object; `sema_main` (the outer block has statements) makes it the main module, which exports `PLM_MAIN`. Only the main module may have INTERRUPT procedures, `--vectors`, or INITIAL AT a number (its `PLM_MAIN` stores the values). `RT_CC`/`RT_RES` stay per module. Until 0.7.0 this was `--obj` (`sema_obj`): lwasm `-f obj` modules linked by lwlink, with MEMORY and INITIAL AT rejected, and the main module assembling the runtime and hooks for the others.
- **INCLUDE:** `skip_space()` treats a `$` in column 1 as a control line (`control_line()`); `$INCLUDE(file)`/`$IC(file)` pushes the reading position on a 16-deep stack and switches to the file (found by `find_include()`: the including file's directory, then the `-I` directories, as written and in lower case, ISIS `:Fn:` dropped), and the end of that file pops back to the end of the control line. The parser never sees file boundaries. `Loc.file` indexes `src_files` (util.c), so `error_at()`, the `--tokens` dump, codegen's source comments (`src_line(loc)`) and "already declared at FILE:N" name included files; LITERALLY bodies (`in_body`) neither see control lines nor end files. Other controls are skipped, with any parenthesized argument (which may hold quoted strings), and give a warning.
- **Scopes:** the parser keeps its own scope stack (`LitScope`) of declared names, pushed for the program, procedures and simple DO blocks.
- **Lazy expansion:** `peek_at(k)` expands positions 0..k, replacing a visible literal name by its tokens, which may expand in turn. Expansion depth is counted per token.
- **Raw names:** names being defined (DECLARE items, procedure and parameter names, labels, the program name, END labels) are read raw, by `next_raw_ident()` / `raw_type()`, and never expanded. This is what lets `DCL TWO BYTE` in an inner block hide an outer literal `TWO`.
- **Mixed lookahead:** `NAME: PROC` works with `PROC LITERALLY 'PROCEDURE'`, because the name and ':' are checked raw and only the third token is expanded.

**Rejected features.** Every unimplemented PL/M feature produces "... is not supported" rather than being misparsed:
- PUBLIC (except on labels)
- `:=`

The full list of messages is in `plmc09.md`.

**Diagnostics** take the form `file:line:col: error: ...`. Compilation stops at the first error (codegen reports a few too, about INITIAL AT, and then removes the partly written output file). The exit status is 0 on success, 1 on an error, and 2 on bad usage.

## Codegen (src/codegen.c)
**Registers and evaluation**
- A BYTE result goes in B and an ADDRESS result in D. `CLRA` widens B to D, and is emitted only where a 16-bit value is needed (`gen_as`).
- For a binary operator: evaluate the right operand and push it, evaluate the left, then combine with `op ,S+` or `op ,S++`.
- When the right operand is a constant, or a variable of the operation's width, it is used directly as the instruction operand instead of being pushed.
- 16-bit AND/OR/XOR are done as an A part and a B part.
- Each statement is preceded by its source line as a comment.

**Relationals**
- Emit `CMPx`, then use unsigned branches only (BLO/BHS/BHI/BLS/BEQ/BNE).
- To produce a value: `Bcc Lt; CLRB; BRA Le; Lt LDB #$FF`. Don't load B before the branch, because that changes the flags.
- A comparison is 16-bit if either operand is ADDRESS.

**Conditions in IF and WHILE**
- If the condition's root is a relational, emit the compare followed by a long branch on the inverse condition.
- Otherwise use `LSRB` + `LBCC`.
- Statement control flow uses long branches (`LBxx`/`LBRA`).

**Labels and GOTO:**
- **Parser:** a statement's labels are read raw into `Stmt.labels` (each an `E_NAME`). Any of a DO's labels can close it with `END`. Literal scopes are pushed for every DO block.
- **Sema:**
  - Every DO body gets its own `Scope`.
  - `check_block()` first runs `collect_labels()` over the block's statements, descending into IF branches but not into nested blocks, so labels exist before the block's procedure bodies and statements are checked.
  - Labels are `SYM_LABEL` symbols with `owner` = the enclosing procedure; their assembler names are `G_X` / `Gn_X`.
  - `check_goto()` resolves the target through normal scope lookup, so labels in nested blocks are invisible. If the label's owner differs from the current procedure, it must be in scope 0 (the main program's outer level). Such a jump sets `Stmt.goto_out` and `sema_goto_out`.
  - A label/declaration clash is reported at the label.
  - LABEL declarations are entered first (`declare_label`, `Symbol.label_declared`); `collect_labels()` binds a definition at the outer level of the same block to the declared symbol instead of defining a new one. After the block is checked, a declared label that is used (or PUBLIC) but undefined is an error, and an unused one a warning.
  - `LABEL EXTERNAL` symbols take their exact name as assembler name and are never defined; GOTO treats them as main-program outer-level labels. `LABEL PUBLIC` symbols go in `sema_public_labels`, and codegen emits `NAME EQU G_NAME` for them.
- **Codegen:** labels are emitted before their statement's code, and a GOTO is `LBRA`. With `sema_goto_out`, `PLM_MAIN` starts with `STS RT_MAINS`, and a `goto_out` GOTO does `LDS RT_MAINS` first.

**INITIAL and DATA:**
- The parser attaches one `InitList` (items, plus a cursor) to all names of a declaration.
- Sema's `take_values()` walks each variable's scalars in storage order and builds `Symbol.init_vals`: numbers, or an `E_ADDR` plus an addend. A string supplies one character per BYTE and two per ADDRESS; `restricted()` checks the manual's restricted expressions. Leftover items are an error after the last name of the list.
- Codegen for as09: INITIAL becomes `FCB`/`FDB` among the variables in `.DATA` and DATA the same among the code, with addresses as label expressions (`addr_text`). INITIAL AT a number gets a template in the code, which `PLM_MAIN`'s prologue copies there with `RT_COPY` (`needs_template()`), as below.
- Codegen with `--os9`:
  - DATA is in the module, padded with `RMB` (zeros in the image; lwasm needed `ZMB`, which as09 doesn't know: before bcc09 1.0.1 it silently took it, like any unknown operation, for a label, and since then it is an error), and reached as `,PCR` (`var_ref` → `pic_suffix()` checks `Symbol.in_code`). It may not contain addresses.
  - INITIAL gets a module template, which a `PLM_MAIN` prologue copies with `RT_COPY`. The prologue then computes each address with `gen_addr` and stores it.
- Constant lists are emitted last, because initial values can register them.

**AT:**
- The parser attaches one `AtSpec` to all names of a declaration; sema's `place_at()` evaluates it once with `restricted()` and gives each name the next offset (`Symbol.at_off`), after INITIAL so that `(*)` dimensions are known.
- A number makes the variable `absolute` (labels `M_X`); a location makes an alias, which inherits the target's `absolute` and `in_code`.
- Codegen emits an `EQU` instead of storage, after all the variables' storage (`emit_variables()`), so that no `EQU` refers forward: as09 can't resolve that.
- All variables are in one section (`.DATA`), in declaration order, so an alias may span several of them (the run test `initat`'s `BOTH`, over one variable with INITIAL and one without); a `.DATA`/`.BSS` split would break that, and gain nothing, since objcopy09 writes `.BSS` as zeros too.
- INITIAL AT an alias needs no `ORG`, which an as09 object file only allows to an absolute address: `build_images()` follows the chain of aliases to the variable with storage (`at_root()`) and writes the values into a per-byte image (`Cell`) of the variables they land in, laid out in order in two regions (the data section, and DATA among the code). `emit_image()` then emits those variables as `FCB`/`FDB`/`RMB`. Values may run on into the next variables; a later alias replaces earlier values, and a word partly replaced becomes two bytes. Codegen reports values outside the region and initial addresses split or partly replaced (`error_at()`, which then removes the output file through `output_path`). INITIAL AT a number is copied there at start-up from a template (main module only). In `--os9` mode INITIAL AT goes through the same `RT_COPY` prologue as other INITIAL variables, and sema rejects INITIAL AT a DATA variable, which would write into the module.
- The os9 suite builds the `PLMCARGS` run tests too (including `atabs`, whose fixed addresses can't run under memory protection) and checks their code, and `os9_check_pic` rejects an `M_X` operand with an index register.

**Structures:**
- The parser builds `StructType`/`Member` (`parse_members`); `member_suffix()` turns `NAME[(i)].M[(j)]` into `E_MEMBER`.
- Sema lays out the members (`declare_var`) and checks references (`check_member`).
- The flags `whole_ok` (operand of `.` or a built-in) and `shorthand_ok` (built-ins only) control where whole structures and `LIST.M` are allowed. `check_sub()` clears them for subscripts.
- In codegen, `const_offset()` folds constant references into a byte offset, so `fixed_location`/`based_location` work as for arrays. `gen_elem_offset()` sums the computed parts in D using `scale_d()` (shifts, or `RT_MUL16` for other sizes), then loads the base into X.

**BASED variables and `.`:**
- `fixed_location()` excludes BASED variables. `based_location()` covers BASED scalars and constant-subscript elements, which are reached as `k,X` after `gen_base_x()` has loaded X with the base's value (`LDX P` / `LDX P,U`). Loading X doesn't disturb D, so stores need no push.
- `gen_elem_offset()` also uses `gen_base_x()`, so computed subscripts on BASED arrays work unchanged.
- `gen_addr()` builds the address in D:
  - `LDD #V+k`, or `LEAX V+k,U` / `TFR X,D` when position-independent
  - for BASED variables, the base's value plus k
  - for computed subscripts, `LEAX D,X` / `TFR X,D`
  - for procedures, `#P` or `LEAX P,PCR`
  - for constant lists, the label of `FCB` data emitted after the procedures (the `Pool` entries)

**Iterative DO** (`gen_iter`):
1. store the start value in the index
2. top: compare the index with the limit and exit when it is greater (`LBHI` when the limit is a simple operand; otherwise the limit is evaluated and compared with `CMPx index` / `LBLO`)
3. the body
4. load the index, add the step (or `#1`), store the result, and `LBCC` back to the top. The carry flag is the wrap test, and ST leaves C alone.

**DO CASE** (`gen_case`):
1. the selector goes into D, then `CMPD #n` / `LBHS end`
2. `LSLB`/`ROLA`, then `LEAX tab,PCR` / `LDD D,X` / `JMP D,X`
3. `tab FDB Lcase-tab ...`: offsets, so the code is position-independent in both modes
4. every case but the last ends with `LBRA end`

**Array elements**
- The parser can't tell `A(i)` from a call, so it builds an `E_CALL`. Sema turns it into `E_INDEX` (with `lhs` = subscript) when `A` is an array.
- Assignment targets are parsed as `E_INDEX` directly.
- **Constant subscript:** `fixed_location()` gives a variable plus a byte offset, which is used as an ordinary operand (`V_A+k` / `V_A+k,U`). This includes the shortcut that uses a simple right operand directly.
- **Computed subscript (`gen_elem_offset`):**
  - the subscript goes into D, doubled with `LSLB`/`ROLA` for ADDRESS arrays
  - the base goes into X (`LDX #V_A`, or `LEAX V_A,U` when position-independent)
  - loads use `LDB D,X` / `LDD D,X`
  - stores push the value, then `LEAX D,X`, pull the value, and `STB`/`STD ,X`

**Multiply and divide**
- BYTE*BYTE uses the `MUL` instruction inline.
- All other cases call `RT_MUL16` or `RT_DIV16` with X = left operand and D = right.
- RT_DIV16 returns the quotient in D and the remainder in X. MOD takes `TFR X,D`.
- Both routines preserve Y and U.

**Calls**
- *Internal procedures:*
  - If no argument contains a call, each argument is evaluated and stored straight into the callee's static parameter slot.
  - Otherwise every argument is evaluated and pushed first, then popped into the slots in reverse order. This makes `F(1,F(2,3))` and `F(F(1,2),F(3,4))` work.
  - Then `JSR`. Results come back in B or D.
- *EXTERNAL procedures (the hook ABI):*
  - Each argument is pushed as a 16-bit word, left to right, and the last argument is also left in D.
  - The caller does `JSR NAME` and then `LEAS 2n,S`.
  - Hooks may change any register except S.
  - An EXTERNAL name may not be a 6809 register name.

**Names in the output**
- global variables `V_X`
- variables and parameters of nested scope n: `Vn_X`
- variables AT a fixed address: `M_X` / `Mn_X`
- procedures `P_X` / `Pn_X`
- statement labels `G_X` / `Gn_X`
- compiler labels `Lnnn`
- runtime routines and data `RT_*`
- fixed hook entry points `PLM_*`
- externals keep their exact name

These can't clash with user names because PL/M identifiers have no `_`.

**Output file shape** (as09; `codegen()`'s last layout)
1. `.TEXT`, `SETDP 0` (crtplm.o and the interrupt entries set DP = 0), `EXPORT PLM_MAIN` in the main module, and an `EXPORT` for each PUBLIC procedure and PUBLIC label
2. `PLM_MAIN` (main module only: it saves S for GOTOs out of procedures, clears the flags, copies the INITIAL AT a number templates in, installs the interrupt procedures), then each non-EXTERNAL procedure, PUBLIC entries, the `RT_INTn` entries, DATA and templates (`emit_code_data()`)
3. `.DATA` (`emit_variables()`): `RT_MAINS`, `RT_CC`, `RT_RES` as needed, every variable in declaration order (`RMB`, or `FCB`/`FDB` for INITIAL and INITIAL AT values, `emit_image()`), then every AT alias's `EQU`; `IMPORT __end` if MEMORY is used
4. `.TEXT` again: the constant lists (after anything that may use one), and with `--vectors` the table in `LOC 15` (eight words for $FFF0–$FFFF: reserved, SWI3, SWI2, FIRQ, IRQ, SWI, NMI, reset; `RT_INTn`, `RT_START`, 0)
5. an `IMPORT` for each name `need()` collected (runtime and hook routines through `call_rt()`, EXTERNAL procedures and labels through `ext()`), then `END`

crtplm.o's `RT_START` saves the caller's S in `RT_ENTRYS`, loads S from `RT_STACKTOP` unless that is 0 (keeping the caller's stack), sets DP = 0, then `JSR PLM_MAIN`, `CLRB`, `JMP PLM_EXIT`.

**The hooks contract.** A hooks module (`hooks.s`, as09) must define and export:
- `RT_STACKTOP`
- `PLM_EXIT` (exit status in B; must not return)
- `PLM_HALT`
- `PLM_SETINT` (B = interrupt number, X = entry routine), only for programs with INTERRUPT procedures
- `RT_CYCLES100` (cycles in 100 µs) and `RT_TIMEK` = (`RT_CYCLES100` − 4) / 8, only for programs using TIME
- one label per EXTERNAL procedure the program uses

Other details:
- Mnemonics are always emitted with a leading tab.
- No `@` local labels.
- `HALT` becomes `JMP PLM_HALT` (preceded by `ANDCC #$AF` when the program has INTERRUPT procedures).
- INTERRUPT procedures: `PLM_MAIN` installs each through `PLM_SETINT`; the entry routines `RT_INTn` (after the procedures) set DP = 0, call the procedure and `RTI` (FIRQ's also save the registers the CPU doesn't). ENABLE/DISABLE are `ANDCC #$AF`/`ORCC #$50`; a CALL of an interrupt procedure is followed by `ANDCC #$AF`.

**Driver options**
- `-o FILE`
- `--vectors` (main module only; rejected with `--os9`)
- `--os9`, `--memory N` (see [OS-9 modules](#os-9-modules))
- `--org`, `--obj`, `--name` and `--stack` (removed in 0.7.0) give an error that says what replaces them
- `--tokens`, `--ast` (debug dumps, used by the golden tests)
- `-h`

## OS-9 modules
`--os9` sets `CodegenOptions.os9`, which turns on position-independent mode (`pic` in `codegen.c`):
- **Variables:** every variable reference goes through `var_ref()`, which appends `,U` (and puts `>` before a variable AT a number: DP is the data area's page in an OS-9 process, so it must never be direct).
- **Calls and jumps:** go through `emit_call()`/`emit_jump()`, giving `LBSR`/`LBRA` instead of `JSR`/`JMP`.
- **Other code:** everything else was already relative.

The file is an as09 object for an OS-9 module (since 0.7.0; before, lwasm `MOD`/`EMOD` source that INCLUDEd `plm_crt0_os9.asm`, `plm_rt.asm` and the hooks):
1. `.TEXT`, `EXPORT PLM_MAIN`
2. the variables as absolute offsets in the data area (`emit_data_area()`): `RT_MAINS`/`RT_CC`/`RT_RES`, each variable in declaration order (`V_X EQU n`), the aliases, `RT_MEMORY EQU n` (`--memory` bytes follow). They come before the code, so as09 knows them and uses the short indexed forms (5- and 8-bit offsets), as lwasm did.
3. the code (`PLM_MAIN` with the INITIAL prologue), constant lists, and the `EQU`s of aliases of DATA variables, which are labels in the code (`emit_code_aliases()`)
4. `.DATA`: `RT_DATA COMM n`, one common block for all of it
5. the `IMPORT`s, `END`

It is linked by `ld09 -i -Lruntime -Lruntime/os9 -Cplmos9 prog.o -lhooks -lplm` (data at 0, so offsets from U) and made a module by `objcopy09 -O os9 -n NAME -v 1 -d 256`, which writes the header (type $11, re-entrant, revision 1), the code, the name and the CRC, and asks for a data area of the data, the common blocks and `-d` bytes of stack (plm09 uses 256, as `--stack`'s default was; objcopy09's is 1024).

**Why a common block.** objcopy09 puts the a.out's initialized data in the module, for the start-up code to copy, and `RMB` in `.DATA` or `.BSS` counts as initialized data (zeros), so every variable would take its size in the module too. Only a common block (`COMM`) is real uninitialized space. Common blocks can't be laid out in a given order, and an `EQU` can't name one, so the program has a single block and its own offsets in it; that requires the block to start the data area, which `crtplmos9.o` checks (`LDD #RT_DATA`, exit status 255 if not 0). So the OS-9 hooks keep their buffers on the stack.

**Start-up.** `runtime/crt0os9.s` (`crtplmos9.o`): the check above, `LBSR PLM_MAIN`, `CLRB`, `LBRA PLM_EXIT`; it keeps OS-9's S, U and DP. libplm.a's routines are position-independent, so OS-9 modules use the same library.

**Hooks contract in this mode:**
- hooks must preserve U as well as S, and be position-independent
- no data of their own in the data area (use the stack), or `RT_DATA` isn't at 0
- `RT_STACKTOP` is not used

**Module name.** objcopy09's `-n` gives it (until 0.7.0, the program name or `--name`); without `-n` objcopy09 uses the output file's name in upper case. objcopy09 writes edition 1 after the name, as lwasm's modules had (`-e` sets another; before bcc09 1.0.1 it wrote none, so `os9 ident` showed the CRC's first byte). A name that matches a module already in memory makes OS-9 run that module instead. This was found when the run test `ECHO` ran NitrOS-9's own `echo`; the nitros9 suite therefore names every module after its file, `t<name>`.

**Simulator support.** sim6809 `--os9`:
- loads a module at `--load`, checking the sync bytes, header parity, CRC and type
- sets up registers as `F$Fork` does, with the data area at `--data` and `--param`
- emulates `F$Exit`, `I$Read`, `I$ReadLn`, `I$Write` and `I$WritLn` through `Cpu.swi2_hook`, translating CR to and from newline on the terminal (paths 0 to 2)
- opens host files as further paths (up to 15) with `I$Open` and `I$Create`, read and written as they are, with `I$Close`, `I$Seek`, `I$GetStt` and `I$SetStt` (`SS.Opt`, `SS.Size`, `SS.Pos`, `SS.EOF`) and `I$Delete`, so that a C library's stdio and file functions can run
- makes and changes to host directories (`I$MakDir`, `I$ChgDir`), and reads them, opened with `DIR.`, as RBF's 32-byte entries; grows and shrinks the data area, and with it the memory protection, with `F$Mem`
- enforces memory protection: writes only to the data area, reads only from the module or the data area, PC only in the module

**What the protection doesn't catch.** With under 256 bytes of data, a variable reference that lost its `,U` would still work, because the assembler would use direct-page addressing and OS-9's DP is the data page. The os9 suite therefore also checks the generated text for `JSR`/`JMP`, for variable operands without `,U`, and for AT-a-number operands without `>` or with an index.

## Runtime libraries (as09/ld09)

plm09 moved from lwtools to bcc09's tools (https://github.com/retrotinker/bcc09): `as09`, `ar09`, `ld09` and `objcopy09`, a project of their own since bcc09 2.0.0 (https://github.com/retrotinker/mc6809-tools). Done: codegen changes that don't depend on the assembler (AT aliases after their targets, INITIAL AT an alias written in place); the runtime and hooks as ld09 libraries; the as09 emitter for every target but OS-9 (it removed `--org` and `--obj`, every target switching at once since the output doesn't depend on the target); OS-9 modules (`--name` and `--stack` removed; see [OS-9 modules](#os-9-modules)); and the test fixtures, whose stand-in ROMs place parts at fixed addresses with small ld09 scripts (`OUTPUT_FORMAT(srec)`) instead of `ORG`. All of it in 0.7.0: lwtools and srec2flex are no longer used.

**The libraries** are built in place by `make` (`make runtime`), so `-L runtime -L runtime/TARGET` finds them in the source tree as in the installed one:
- `crtplm.o` from `crt0.s`: the start-up code, linked first by `ld09 -Cplm`. It is the only `ENTRY` (`RT_START`); `RT_ENTRYS` is in the BSS.
- `libplm.a`: one module per routine (`mul16`, `div16`, `copy`, `time`, `parity`), so ld09 links only those a program uses. This replaced lwasm's `RT_NEED_*` conditionals. The routines are position-independent, so OS-9 modules use the same library.
- `TARGET/libhooks.a` from `TARGET/hooks.s` (sim, coco, flex, simon6809, kswichit, searle6809), one module, always linked (crt0 needs `PLM_EXIT`). Writable save areas are in `.DATA`; `RT_ENTRYS` is imported in `.DATA`, where crtplm.o has it. `example/hooks.s` is only a template (assembled and linked by the run suite as a check). It exports `RT_STACKTOP`, `RT_CYCLES100` and `RT_TIMEK` = (`RT_CYCLES100` − 4) / 8, which `time.s` imports: as09 can't compute with an imported symbol, and an `EQU` can't refer forward.
- A program links as `ld09 -T0100 -Lruntime -Lruntime/sim -Cplm prog.o -lhooks -lplm`, then `objcopy09 -O srec`. A library is searched only for what is undefined when it is read; `-lhooks -lplm` works because the hooks module is already loaded when `time.o` asks for `RT_TIMEK` (the rt tests without crt0 link `-lplm -lhooks`).

**as09 and ld09 facts** (from the investigation, December 2026), which the emitter follows:
- No `-I`: `INCLUDE` is relative to the current directory. Hence libraries chosen by `-L` instead of hooks chosen by `-I`.
- No `IFDEF`/`IFNDEF`, no `PRAGMA`, no `MOD`/`EMOD`/`FCS`; `END label` is rejected (the entry is `ENTRY` or the link script's).
- An `EQU` that refers forward fails ("label moved in last pass"): as09 has two passes and no `-O`.
- In an object file `ORG` needs an absolute address and only moves the location counter within the segment. So INITIAL AT a number is copied in at start-up from a template (as `--os9` does), and `--vectors` puts the table in segment 15, which `runtime/vectors.ld` places at $FFF0.
- An `EQU` can't name an imported symbol ("non-imported expression required"): MEMORY is `__end` itself, not an `EQU` of it.
- `IMPORT` may come after the uses, so codegen collects the names while it writes and lists them at the end; the output needs no `as09 -u`.
- `.DATA` and `.BSS` are both segment 3; an a.out file holds only code and data, so objcopy09 writes `.BSS` variables as zeros (so plmc09 uses `.DATA` alone), and fills any gap up to a far section (hence `vectors.ld`'s `OUTPUT_FORMAT(srec)`, which writes each section at its address).
- Of two `-T`s, the last wins (the run suite's `LDARGS` rely on it).
- A label can't be a register name (`X`, `D`, ...). `IMPORT` belongs in the segment the symbol is defined in, or ld09 warns. `-L` and `-T` take their argument attached (`-Lruntime`).
- `SETDP 0` gives direct addressing for known page-0 addresses, as lwasm's does; plmc09's generated code is the same size as under lwasm.
- `objcopy09` writes S-records, CoCo `.BIN` (decb), FLEX `.CMD`, OS-9 modules (header, name and CRC; see bcc09's `libc/os9/crt0.s` for copying the data image) and cassette images: `srec2flex` and `lwlink -f decb` are no longer used for programs.

## Targets (runtime/*/hooks.s)
All five provide `PUTCH`, `PUTDEC`, `GETCH` and `EXIT`.

- **sim:**
  - MMIO at $FF00, stack at $FF00
  - GETCH returns 0 at end of input
  - EXIT/HALT become the simulator's exit status
- **coco** (Tandy Color Computer under Color BASIC; uses the standard POLCAT/CHROUT vectors, tested with Disk Extended BASIC 1.1):
  - PUTCH and PUTDEC go through the CHROUT vector ($A002), sending LF as CR, because Color BASIC ignores LF
  - GETCH polls POLCAT ($A000)
  - `CLS` jumps to $A928
  - `RT_STACKTOP = 0`: the program runs on BASIC's stack, and PLM_EXIT/HALT/EXIT return to BASIC with `LDS RT_ENTRYS` / `RTS`
  - Link with `-T3000` (below $0E00 is unsafe because $0100–$0111 holds BASIC's interrupt vectors; `-T0E00` is fine without PMODE graphics) and write a `.BIN` with `objcopy09 -O decb`
  - PUTDEC saves Y around ROM calls
- **os9** (OS-9 / NitrOS-9 Level 1 and 2, for `--os9` modules):
  - PUTCH/PUTDEC use `I$Write` on path 1, sending LF as CR; PUTDEC writes its digits and CR in one call
  - GETCH uses `I$Read` on path 0, returning 0 at `E$EOF`
  - EXIT, end of program and HALT use `F$Exit`
  - any other I/O error exits with the error code
  - buffers are `RMB` in the data area
- **flex** (FLEX 9, any machine; only the DOS jump table at $CD00 is used):
  - PUTCH uses PUTCHR ($CD18), sending LF as PCRLF ($CD24); PUTDEC uses OUTDEC ($CD39) on the number pushed on the stack, then PCRLF
  - GETCH uses GETCHR ($CD15)
  - EXIT, end of program and HALT jump to WARMS ($CD03); FLEX has no exit status, B is passed on (sim6809 --flex uses it)
  - stack at `RT_STACKTOP` = $C700, the top of the utility command area (the top of user RAM is where EXEC and spoolers park themselves, lowering MEMEND); `RT_CYCLES100` (100) is machine-dependent; to change either, link an edited copy of `hooks.s` (as09 has no `-D`; lwasm's hooks had `IFNDEF`s for it)
  - no PLM_SETINT (interrupt vectors depend on the machine)
  - a FLEX binary is written by `objcopy09 -O flex` ($02 records of up to 255 bytes, $16 transfer address); before 0.7.0, `srec2flex` converted lwasm's S-records
- **simon6809** (Erturk Kocalar's Simon6809 board, BUGGY monitor): console through the monitor's RAM I/O vectors (getchar $001B, putchar $001E, putcr $0027; FT245RL at $D000 underneath); exit, HALT and EXIT with SWI (a breakpoint to the monitor, which shows B); PLM_SETINT patches the RAM JMP vectors ($0009 IRQ, $0006 FIRQ, $000F NMI) and PLM_EXIT restores them; programs at $0400, stack $8000; RT_CYCLES100 100.
- **kswichit** (Wichit Sirichote's 6809 Microprocessor Kit): the 6850 ACIA at $A000 used directly (the monitor's routine addresses differ between versions); SWI back to the monitor; PLM_SETINT patches the RAM vectors ($7FF0 IRQ, $7FF6 FIRQ, $7FF3 NMI); programs at $0200, stack $7000 (below the monitor's $7000-$7FFF); RT_CYCLES100 123 (1.2288 MHz).
- **searle6809** (Grant Searle's 6809 SBC, Jeff Tranter's combined ASSIST09+BASIC ROM or Grant's BASIC ROM): the ACIA at $A000 used directly; the program is a subroutine of the monitor (C) or BASIC (EXEC) and returns with LDS RT_ENTRYS / RTS; stack $6FD0 (below ASSIST09's RAM), programs at $1000; PLM_SETINT follows the CPU vector: ASSIST09's `JMP [n,PCR]` (store the handler's address in the word it reads, 2 bytes) or a RAM JMP (BASIC's $00A4/$00A7/$00AA, 3 bytes); PLM_EXIT restores exactly the bytes changed (ASSIST09's IRQ and FIRQ words are adjacent, so restoring 3 bytes clobbered one, which the suite's vector check caught); RT_CYCLES100 184.
- **example:**
  - MC6850 ACIA template (`ACIA_BASE` $A000; `RT_STACKTOP` $8000): copy and edit it, and link the object in place of `-lhooks`
  - PUTDEC is built on RT_DIV16
  - exit and HALT spin forever
  - tests only check that it assembles and links

## Simulator
The programs run in sim6809 (srec2flex, from the same project, is no longer used). Both were in `sim/` and `tools/` here until 0.5.0; since then they are a separate project, https://github.com/retrotinker/sim6809 (moved with their history, manual, man pages and self-tests), and since mc6809-tools 2.0.0 part of mc6809-tools (https://github.com/retrotinker/mc6809-tools). The Makefile exports `SIM6809`, `AS09`, `LD09` and `OBJCOPY09` (default: from PATH) to `tests/run_tests.sh`, which stops with status 2 if sim6809 or a bcc09 tool is missing. plm09 relies on its MMIO block at $FF00 (the `runtime/sim` hooks and the `rt` tests), the exit statuses (124 instruction limit, 125 illegal opcode), `--os9`, `--flex` and the board devices (`--acia`, `--ft245`, `--swi`, `--rom`, `--reset`, `--stop-at-end`, Intel HEX).

## Test suites
| Suite | Contents |
|---|---|
| rt | the runtime libraries from assembly, assembled by as09 and linked by ld09 at $0100 (any ld09 warning fails the test): with `crtplm.o` and the sim hooks if the test exports `PLM_MAIN`, otherwise with the check harness `tests/rt/harness.s` (adapted from sim6809's lwasm harness, without its ALU tables). `muldiv` (RT_MUL16/RT_DIV16 edge cases, Y and U preserved), `misc` (RT_COPY, RT_PARITY, and RT_TIME's cycles from sim6809's counter: exactly 3 × 104 more for TIME(3) than TIME(0)) and `hooks` (crtplm.o and the sim hooks through the EXTERNAL ABI) |
| man | `docs/man/plmc09.1` formats without warnings (`groff -man -ww -z`) and names every option its program's `--help` lists |
| lex, parse | `--tokens` / `--ast` golden files |
| err | programs that must fail; the `.err` file holds the expected message, with position |
| obj | programs of several modules: each compiled and assembled, all linked by ld09 with the sim hooks, run in sim6809 |
| run | complete programs in sim6809, covering every operator and conversion rule, control flow, input, procedures, HALT, `--vectors` with `LDARGS: -T2000`, and an assembly and link check with the example hooks |
| fuzz | `exprgen` seeded random programs against an independent C model of the language rules. They include pointer statements (`P = .BA(k)` with reads and writes through BASED `PB`/`PW` and the BASED arrays `PBA`/`PWA`). They include elements of `BA(4)`/`WA(4)` (constant or `(expr) AND 3` subscripts), assignments to elements, iterative DO loops over random bounds and steps (the model follows the manual's four steps and rejects loops of over 300 passes), and `DO CASE (expr) AND 3`. A failing program is kept as `build/tests/fuzz-fail-SEED.plm` |
| coco | the CoCo hooks in sim6809 with `tests/coco/fakerom.s` (placed by `fakerom.ld`), a stand-in Color BASIC ROM loaded last so its fake EXEC is the entry point. It checks that the program returns with BASIC's S intact, and its CHROUT clobbers Y; plus `tests/coco/obj`, two modules linked at `$0E00` and checked to start there, against the fake ROM linked with `-A PROG=0x0E00` |
| xroar | the CoCo programs that have a `.screen` file, run on XRoar's `cocous` (CoCo 2, Disk Extended BASIC 1.1); skipped if xroar, `decb` or the ROMs are missing; plus `tests/coco/obj`, linked at `$0E00` into a `.BIN` by `objcopy09 -O decb` |
| os9 | every run program (those with PLMCARGS or LDARGS only built and checked) and 25 fuzz programs built with `--os9` and run by sim6809 `--os9` at two module/data placements (`$2000`/`$8000` and `$3123`/`$9E00`), with the text check for absolute references, plus `os9 ident` when toolshed is present |
| simon6809 | the run programs (and `tests/simon6809/*.plm`) on the Simon6809's real monitor ROM (`$SIMON_ROM`) in sim6809 `--ft245 0xD000 --swi --io 0xD800`: typed in as S1/S9 records, run with G400, output cut at the monitor's register display, whose B is the exit status; skipped without the ROM |
| searle6809 | the run programs (and `tests/searle6809/*.plm`) on Grant Searle's SBC in sim6809 `--acia 0xA000 --stop-at-end --swi --io 0x9000 --rom 0xC000 --reset`, twice: under Jeff Tranter's combined ROM (`$SEARLE_ROM`; ASSIST09 `L`, `C 1000`, output up to the register display, B = exit status) and Grant's BASIC ROM (`$SEARLE_BASIC`, Intel HEX; preloaded with the program, `CLEAR 200,&HFFF` / `EXEC &H1000`, output up to `OK`). With a `.vectors` file, the interrupt vectors are dumped before and after and must match |
| kswichit | the run programs (and `tests/kswichit/*.plm`) with the kit's hooks in sim6809 `--acia 0xA000 --swi`, with `tests/kswichit/fakemon.s` (placed by `fakemon.ld`) standing in for the keypad-driven monitor (its reset's RAM vectors; SWI checks they were restored and exits with B) |
| dragonflex | the run programs without PLMCARGS, LDARGS or input on real FLEX (Compusense FLEX 1.3.2 for the Dragon 64, `$FLEX_DISK`) under XRoar, outputs captured from the printer port; skipped if XRoar or the disk is missing |
| flex | every run program without PLMCARGS or LDARGS and 25 fuzz programs, linked with the FLEX hooks, written as a `.CMD` by `objcopy09 -O flex` and run by `sim6809 --flex`; FLEX's memory is protected |
| nitros9 | the same run programs on real NitrOS-9 Level 2, booted from `$NITROS9_DISK` on XRoar's `coco3` with `$COCO3_ROM`; outputs compared, exit statuses not checked; skipped if any prerequisite is missing |

How the xroar suite works:
- The program is written to a disk image with toolshed's `decb`.
- XRoar types `POKE&H2F00,57:LOADM"T":EXEC:EXEC&H2F00`, followed by the `.keys` file.
- It traps at $2F00, which is reached only if the program returned to BASIC, and writes a snapshot.
- `tools/coco_screen.py` decodes the text screen, locating RAM in the snapshot by the program's first bytes.

XRoar details the suite relies on:
- Trap addresses need a `0x` prefix.
- `-load` doesn't place a `.BIN` in RAM, and `-run` bypasses BASIC's EXEC. That is why the suite uses a disk image and `LOADM`.

How the nitros9 suite works:
- The programs are the run tests without `PLMCARGS` or a `NOT-OS9` line. Each module and its `.in` file go onto a copy of the boot disk. The copy is first padded to the size its LSN0 header gives (`DD.TOT`). Disk images are often stored truncated, and XRoar then sees fewer cylinders than the file system uses, so files allocated past the end are silently corrupted. This was found when the suite grew to 12 programs.
- The `startup` script starts with `-x`, so that `exit.plm`'s status 42 doesn't abort it. It then runs `t<name> </dd/<name>.in >/dd/<name>.out` for each program, with an empty file as stdin for programs that have no `.in`.
- The script ends with `tdone` (`tests/nitros9/done.s`, a module made by objcopy09), which reads the unused I/O address `$FF6A`. XRoar traps on that read (`-trap read=0xFF6A`) and quits, so no time budget has to be guessed. XRoar's `-timeout` counts emulated seconds and only guards against hangs.
- XRoar writes the disk back, and `os9 copy -l` extracts each output with its CRs turned into newlines.

How the dragonflex suite works (each point was found the hard way):
- **The image:** Compusense FLEX System v1.3.2 for the Dragon 64, from the Dragon Archive (worldofdragon.org), SHA-1 `c812587d…`, the same as MAME's `dragon_flex` software list. It is a VDK (40 tracks × 18 sectors of 256 bytes) whose banner says FLEX 1.2.0. `tools/flexdisk.py` reads and writes FLEX file systems: the SIR at track 0 sector 3, the directory from sector 5, sectors linked through their first two bytes, and the free chain.
- **Booting:** XRoar's `dragon64` with DragonDOS (`-type '\rBOOT\r'`; the RETURN dismisses the Dragon 64's PRESS ANY KEY). DragonDOS runs the "OS" boot code in track 0 sector 3, which loads FLEX from a chain at track 1 sector 1, not from FLEX.SYS.
- **The date prompt:** FLEX's cold start calls a date routine ($CAAC, from $CA02) that reads a line with FLEX's own keyboard driver. XRoar's `-type` intercepts the BASIC ROM's keyboard routine, so it can't answer; XRoar's GDB target could, but only with rate limiting (with `-no-ratelimit` the emulation thread starves the GDB thread). The suite instead patches the boot chain's `JSR $CAAC` to NOPs (`flexdisk.py patch @1/1 CA02 BDCAAC 121212`, which checks the old bytes).
- **The screen** is a 256×192 graphics screen at $E600, which isn't practical to read. Output goes to the printer instead: `P,command` (PRINT.SYS drives the parallel port), which XRoar appends to a file with `-lp-file`.
- **Sequencing:** `O` and `P` pass the rest of the command line to the command they run, so commands can't share a line. STARTUP `EXEC`s a command file instead. `O` (output to a file) can't run from `EXEC` ("THE REQUESTED FILE IS IN USE"); `P` can. EXEC moves itself to the top of user memory and lowers the memory end ($CC2B), which is why the hooks' stack is in the utility command area and MARK and DONE run there ($C100, $C600).
- **Input:** `I,file,command` works with the hooks' FMS path in GETCH (end of file gives 0), but `I` resets the output vectors, so `P` no longer prints; programs with a `.in` file are skipped.
- **Debugging:** an XRoar snapshot holds the 64K RAM at a small, varying offset (about 530 bytes); find it from a known byte pattern at a known address, not from the jump table, which also has a copy in low RAM after booting.

## Milestones
| # | Milestone | Verification | Status |
|---|---|---|---|
| M0 | Repo, Makefile, stub binaries | `make` builds cleanly under `-Werror` | done |
| M1 | Simulator, srec loader, MMIO, trace | `make sim-test` passes, including the listing-length check | done; moved to the sim6809 project in 0.5.0 |
| M2 | Runtime: crt0, sim hooks (PUTCH, PUTDEC, GETCH, EXIT, HALT), MUL16, DIV16 | Assembly harness over edge-case value tables | done |
| M3 | Lexer, `--tokens` | lex goldens and error tests | done |
| M4 | Parser, `--ast` | Goldens for precedence, dangling ELSE, multi-assign, nested procedures | done |
| M5 | Symbol table and sema | Error tests: undeclared, redeclared, argument count, typed/untyped call misuse, recursion | done |
| M6 | Codegen: variables, assignment, `+ - AND OR XOR NOT`, unary minus, EXTERNAL calls | Run tests, including BYTE wrap and truncation | done; the whole code generator landed here, and M7–M9 added its tests |
| M7 | Relationals, IF/ELSE, DO, DO WHILE | Loop tests, the bit-0 rule, comparisons at boundaries | done |
| M8 | `* / MOD` | Run tests and the `exprgen` fuzz test against the C reference | done, with the corrected MOD typing rule |
| M9 | Procedures, parameters and returns | Nested procedures, `F(1,F(2,3))`, a decimal printer and GCD written in PL/M | done |
| M10 | HALT, `--org`, `--vectors`, example hooks, README with the hook ABI, shortcuts | Full suite still passes; one emulator run | done; see the differences below |

**Differences from the plan**
- **Shortcuts:** the constant/variable operand shortcut was done. Shrinking long branches to short ones, and the before/after size measurement, were not.
- **Emulator check:** the single manual XRoar/MAME run was replaced by the automated `xroar` suite.
- **Divide routine:** RT_DIV16 lost a carry branch that analysis showed could never be taken.

**Added after M10**
- the Color Computer hooks
- crt0's `RT_ENTRYS` / `RT_STACKTOP = 0`
- the `coco` and `xroar` suites, and `tools/coco_screen.py`
- the PDF manuals and `make docs`
- OS-9 support: `--os9`/`--stack`/`--name`, `plm_crt0_os9.asm`, `runtime/os9`, sim6809 `--os9` with memory protection, and the `os9` and `nitros9` suites
- arrays, with `LENGTH`/`LAST`; the run tests `arrays` and `bigdata`, and arrays in the fuzz generator
- iterative DO and DO CASE; the run tests `loops` and `case`, and loops and cases in the fuzz generator
- `$INCLUDE` and `-I` (0.3.0): the run test `incl` (ISIS drive prefix, upper-case name found in lower case, `$ic`, nested INCLUDE relative to the included file, INCLUDE in an inner block) and error tests (`include_*`, with fragments in `tests/err/include/`; `include_dir` uses `-I tests/err/include`, so the suite runs from the repository root), `control_ignored` (0.3.1: the warning) and `control_no_paren`, and the run test `controls` (ignored controls, also before an INCLUDE on the same line)
- PUBLIC procedures and `--obj` (0.4.0): `runtime/plm09.link`, the `obj` suite (`calls`, `chain`), the run test `public`, the err tests `public_*`, `obj_*` and `external_variable`, and `contrib/obj`
- `runtime/coco/plm09.link` (0.4.1; code at `$0E00`) and the coco test `obj`; the fake ROM's EXEC address is `PROG`
- bcc09's as09 and ld09 (0.7.0): the runtime libraries (`crtplm.o`, `libplm.a`, `libhooks.a`) and the rt suite on them; the as09 emitter for every target but OS-9; `--org` and `--obj` removed (the err tests `opt_org`, `opt_obj`), so every output is an object and the `obj_*` err tests became `interrupt_nonmain` and `initial_at_nonmain` (MEMORY now works in any module); INITIAL AT a number copied in at start-up; `--vectors` through segment 15 and `runtime/vectors.ld` (`opt_vectors_nonmain`); the run tests' `LDARGS`; the `.link` scripts, `plm_crt0.asm` and the lwasm hooks (except OS-9's) removed; OS-9 modules on as09 too (`crtplmos9.o`, `os9/libhooks.a` with stack buffers, the variables in one common block at fixed offsets, `--name`/`--stack` removed in favour of objcopy09's `-n`/`-d`, 256-byte stacks kept as the default; err tests `opt_name`, `opt_stack`), the run test `datarest` (DATA padding, which as09 would have taken `ZMB` for a label), and the test fixtures as as09 sources with ld09 scripts, so lwtools and srec2flex are gone; plm09 requires bcc09 1.0.1 (0.7.0-3), whose as09 reports an unknown operation and whose objcopy09 writes an OS-9 edition byte (bcc09 issues #2 and #3, found here)
- LITERALLY: the lexer's `T_STRING`, parser-level substitution with scopes and raw names, the run test `literally`, a parse golden showing the expansion, and error tests
- BASED variables and the dot operator: the run test `based`, pointer statements in the fuzz generator, a parse golden and error tests
- INITIAL and DATA, `(*)`, and strings of any length in value lists: the run tests `initial`, `initat` and `initatdata` (INITIAL AT an alias), INITIAL set-up in the fuzz generator, a parse golden and error tests
- structures and `SIZE`, and BYTE/ADDRESS typing for `LENGTH`/`LAST`: the run test `structs`, structure members in the fuzz generator, a parse golden and error tests
- labels and GOTO: the run test `goto` (including 10000 GOTOs out of three nested calls, which crashes if the stack isn't reset), a parse golden and error tests
- AT: the run tests `at` (aliases) and `atabs` (fixed addresses, sim6809's I/O ports), a parse golden and error tests
- INTERRUPT, ENABLE and DISABLE, with IRQ/FIRQ/NMI and a timer in sim6809: the sim test `interrupts`, the run test `interrupt`, the coco tests `interrupt` (CoCo hooks against the fake ROM) and `vsync` (60 Hz IRQs on XRoar), a parse golden and error tests
- LABEL declarations: the run test `labels` (declared labels in the program, a procedure and a DO block, an inner implicit label hiding a declared one, a PUBLIC label, and an EXTERNAL label naming the hooks' `EXIT`), a parse golden and error tests
- PLUS and MINUS: the run test `carry` (32- and 24-bit arithmetic, what changes the carry, evaluation order), 32-bit counting under interrupts in `interrupt`, carry statements in the fuzz generator, a parse golden and error tests
- HIGH, LOW, DOUBLE, SHL, SHR, ROL, ROR: the run test `builtins`, the coco test `builtins` (also on XRoar), built-ins in the fuzz generator's expressions, a parse golden and error tests
- the other built-ins and predeclared variables: the run tests `flags` (BCD arithmetic with DEC, SCL/SCR, CARRY/ZERO/SIGN/PARITY), `memory` (MOVE, MEMORY, STACKPTR, TIME; in the os9 suites with `--memory 128`), `atio` (an array AT the simulator's I/O block, in place of INPUT/OUTPUT) and `ioname` (INPUT and OUTPUT declared as ordinary names), the XRoar test `time` (40 × TIME(250) is 59 field-sync ticks, predicted 0.983 s), flag statements in the fuzz generator, a parse golden and error tests
- Grant Searle's 6809 SBC: its hooks, sim6809 Intel HEX loading, `--reset`, `--rom`, ACIA input pacing and `--stop-at-end`, and the `searle6809` suite on both real ROMs
- the Simon6809 board and the 6809 Microprocessor Kit: their hooks, sim6809 `--swi`/`--acia`/`--ft245` (sim test `devices`), the `simon6809` and `kswichit` suites with an interrupt test each
- REENTRANT: the run test `reentrant` (the manual's SUM$ARRAY, indirect recursion through a forward call, local arrays and structures, Ackermann, a GOTO out of 20 activations), half the fuzz programs running inside a REENTRANT procedure, a parse golden and error tests
- INPUT and OUTPUT removed in 0.2.0: the 6809 has no I/O ports, so the 8080 port I/O was dropped (with `RT_PORTS` in the hooks) in favour of BYTE variables AT device addresses; the run tests `atio` and `ioname` and the error tests `input_unsupported`/`output_unsupported` replace `ports` and the port-number checks

## Known gaps
- **Language:** PUBLIC (other than on labels), `:=`, are not supported. TIME's timing is checked in sim6809 by the run test `time` (its cycle counter, from sim6809 1.1.0) and on an emulated CoCo by the xroar test `time`. Arrays are one-dimensional and can't be parameters.
- **Code size:** statement control flow always uses long branches.
- **Linking:** two linked modules that define the same PUBLIC name get only a warning from ld09 ("FOO redefined in file b.o; using definition in a.o"), which uses the first; the same when an object redefines a library's name (such as a hook). A module nothing else needs isn't linked, so a second definition there is left out without a word. (Checked December 2026, after an earlier test that only showed the second case.)
- **CoCo testing:** the CoCo hooks are tested only on an emulated CoCo 2 with Disk Extended BASIC 1.1, not on a CoCo 3, other ROM versions or real hardware. `CLS` relies on the fixed ROM address $A928.
- **FLEX:** real FLEX is only Compusense FLEX for the Dragon 64 (emulated); the FMS path of GETCH (input from a file) was checked by hand with an XRoar trace, not by the suite.
- **Example hooks:** the ACIA template is only assembled, never run (except once by hand, with its PUTDEC redirected to the simulator).
- **OS-9:**
  - Modules are tested on NitrOS-9 Level 2 only (emulated CoCo 3), not on Level 1 or Microware OS-9.
  - Exit statuses are only checked in the simulator.
  - Command-line parameters (X/D at entry) aren't available to PL/M programs.

## Verification (end-to-end)
- `make && make test` runs every suite. The xroar suite skips itself if XRoar, toolshed or the ROMs are missing.
- `make run F=tests/run/hello.plm` prints through the simulator.
- Every `.s` the compiler generates must assemble under `as09` (without `-u`) and link under ld09 with no output.
- `make docs` rebuilds the manuals.

## Documentation rule
Every changed or added feature updates the matching files in `docs/`, in the same commit:
- `plmc09.md` for the compiler, language, hooks or code generation
- this file for architecture, layout, test suites or milestones
- `README.md` when anything users see changes
- `man/*.1` when a program's options change

Then rebuild the PDFs with `make docs`.
