# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

plm09 is a Linux compiler (`plmc09`, written in C11) for a minimal "tiny core" subset of PL/M. It emits 6809 assembly for mc6809-tools' assembler as09 (part of bcc09 until its 2.0.0), linked by ld09 with plm09's runtime libraries and objcopy09 writes S-records, CoCo `.BIN`, FLEX `.CMD` or OS-9 modules (lwasm/lwtools until 0.7.0). The target is a bare, generic 6809: all I/O goes through hook routines the user supplies. The headless 6809 simulator `sim6809` runs the generated code in the automated tests. It is part of mc6809-tools since that project's 2.0.0 (in `sim6809/` there, with its own CLAUDE.md; before, the project https://github.com/retrotinker/sim6809, last version 1.3.0), and changes to the simulator go there; mc6809-tools' CI runs plm09's tests. XRoar runs the xroar, dragonflex and nitros9 suites; it and MAME are also available for manual spot checks.

**Status:** milestones M0–M10 from `docs/DESIGN.md` are all done: the full tiny-core language compiles and runs. `contrib/` has example programs built against an installed plm09 (`make -C contrib [TARGET=os9]`).

Requirements: gcc, make, mc6809-tools' `as09`/`ar09`/`ld09`/`objcopy09` (https://github.com/retrotinker/mc6809-tools, local clone `~/claude/mc6809-tools`, with its own CLAUDE.md; bcc09 1.0.1 had the same programs; `make` builds the runtime libraries with them) and `sim6809` on PATH (or `make test SIM6809=... AS09=... LD09=...`; e.g. `PATH=~/claude/sim6809/build:$PATH`), and python3 (for the man suite, the RPM documentation patch and decoding XRoar snapshots). The optional xroar suite also uses XRoar with CoCo ROMs in `~/.xroar/roms` and toolshed's `decb`.

## Commands

- `make` builds `build/plmc09` with `-std=c11 -Wall -Wextra -Werror`, and the runtime libraries in place (`runtime/crtplm.o`, `runtime/libplm.a`, `runtime/TARGET/libhooks.a`; `make clean` removes them). Warnings are errors (`WERROR ?= -Werror`; `CFLAGS`/`LDFLAGS` are only `-O2 -g`/empty, so rpmbuild's flags can replace them without losing the warnings).
- `make install` copies `plmc09` to `$(DESTDIR)$(BINDIR)` (`BINDIR ?= $(PREFIX)/bin`, `PREFIX ?= /usr/local`), and the man page `docs/man/plmc09.1` to `$(DESTDIR)$(MANDIR)/man1` (`MANDIR ?= $(PREFIX)/share/man`); it also copies `runtime/` to `$(DATADIR)/plm09/runtime`. Test it with `DESTDIR=/tmp/...`, never into system paths.
- `make rpm` / `make srpm` build `plm09.spec` from `git archive v$(VERSION)` (the release tag, matching the spec's `Source0` on GitHub; HEAD until the version is tagged, so commit first; after tagging, only spec changes reach the RPM, as Release bumps) into `build/rpm`; check with `rpmlint -r plm09.rpmlintrc` (which filters its complaints about the 6809 libraries in `/usr/share/plm09`) and `mock -r fedora-44-x86_64`. `VERSION` in the Makefile (`PLM09_VERSION`, printed by `--version`) must match the spec's `Version`; bump both and add a `%changelog` entry together. The spec's `%check` runs only the suites needing no external images; it `BuildRequires: sim6809`, so a mock build needs the sim6809 and mc6809-tools RPMs (`mock --addrepo` a local repo made with `createrepo_c`; mc6809-tools 1.0.0 has only an fc45 RPM, so rebuild its source RPM for fc44 in mock first).
- The RPM's docs say `-L/usr/share/plm09/runtime ...`: `make rpm` generates `SOURCES/plm09-$(VERSION)-datadir.patch` with `tools/rpmdocs.py`, which rewrites every `-I runtime`, `-Lruntime`, `-Sruntime/...` and `runtime/...` path in the files listed in `RPMDOCS` (Makefile) and swaps each `<!-- source-paths -->` block (`.\" source-paths` in man pages) for the `installed-paths` comment block before it, with `@RUNTIME@` filled in. It fails if a listed file doesn't change, so add a file to `RPMDOCS` only if it has runtime paths, and wrap any sentence that is only true in the source tree ("in place of `-I runtime`") in such a block. The spec rebuilds the PDFs from the patched Markdown and puts them in the noarch subpackage `plm09-doc` (which `plm09` Recommends; README and man page name its `/usr/share/doc/plm09-doc/plmc09.pdf` in installed-paths blocks); bump `Release` and `%changelog` for packaging-only changes.
- `make test` runs every suite in this order: rt, man, lex, parse, err, run, obj, coco, xroar, os9, nitros9, flex, dragonflex, simon6809, kswichit, searle6809, fuzz.
- A single suite: `make <suite>-test`. Fuzz seed counts: `N` (fuzz, default 200), `OS9N` and `FLEXN` (fuzz seeds added to os9/flex, default 25).
- `make run F=prog.plm` compiles, assembles and simulates one program, then prints its output.
- `make clean` removes `build/`.
- GitHub Actions CI (`.github/workflows/ci.yml`) runs `make test` with gcc and clang in a `fedora:44` container on every PR and push to master, with mc6809-tools built from its master (retrotinker/mc6809-tools: the tools and sim6809) and put on PATH; the suites needing XRoar, ROMs or disk images skip themselves there. Failing runs upload `build/tests/`. Changing workflow files needs the gh token's `workflow` scope.
- `make docs` rebuilds `docs/plmc09.pdf` from its Markdown source with pandoc + xelatex (`docs/tex/footnotehyper.sty` stands in for a package this TeX installation lacks). See the documentation rule below.

The suites are run by `tests/run_tests.sh <suite>`. On a mismatch it prints a diff and leaves `*.diff` files and every intermediate (`.s`, `.o`, `.lst`, `.aout`, `.s19`, stdout, stderr) in `build/tests/`. There is no single-test switch. To repeat one test by hand, use the same commands the runner uses:
```
build/plmc09 t.plm -o build/t.s
as09 -o build/t.o -l build/t.lst build/t.s
ld09 -T0100 -Lruntime -Lruntime/sim -o build/t.aout -Cplm build/t.o -lhooks -lplm
objcopy09 -O srec build/t.aout build/t.s19
sim6809 build/t.s19 </dev/null; echo rc=$?
```
(ld09 takes `-L`/`-T`/`-S` arguments attached. With `--vectors`, link with `-Sruntime/vectors.ld -o t.s19` instead: the script has ld09 write S-records itself.)

**Test file conventions:**
- **rt:** `tests/rt/X.s` + `X.out`: the runtime libraries called from assembly, assembled by as09 and linked by ld09 at $0100 (any ld09 warning fails): with `-Cplm ... -lhooks -lplm` if X exports `PLM_MAIN`, otherwise with `tests/rt/harness.s` (check routines adapted from sim6809's harness) and `-lplm -lhooks`. The expected output is stdout followed by a last line `rc=N`.
- **man:** `docs/man/plmc09.1` must format with no output from `groff -man -ww -z`, and every option `--help` lists (lines starting with spaces and `-`) must appear in the page as a whole word, written with `\-`.
- **lex / parse:** `tests/lex/X.plm` + `.tok` and `tests/parse/X.plm` + `.ast`. These are golden files compared with `plmc09 --tokens` and `plmc09 --ast` output.
- **err:** `tests/err/X.plm` + `.err`. Compilation must fail, and its stderr must contain the first line of `.err`. An optional first line `/* PLMCARGS: ... */` passes compiler options, relative to the repository root (the suites' working directory), as in `include_dir`. INCLUDE fragments live in subdirectories (`tests/err/include/`, `tests/run/include/`), which the `*.plm` globs don't reach.
- **run:** `tests/run/X.plm` + `.out`, plus optional `.rc` (expected exit status, default 0) and `.in` (fed to stdin). An optional first line `/* PLMCARGS: ... */` passes extra compiler options, and a `/* LDARGS: ... */` line (in the first two) ld09 options such as `-T2000` (the last `-T` wins); a test with either runs only in the run suite (`sim_only` in the runner; the other target suites skip it, os9 only builds it). The suite also checks that the `runtime/example/` hooks assemble and link with compiled code.
- **obj:** `tests/obj/NAME/` holds `main.plm` (the main module, with statements), other modules (`*.plm`) and `main.out` (+ `main.rc`, `main.in`). Every module is compiled and assembled, and the objects linked by ld09 with the sim hooks (`link_prog`), then run in sim6809.
- **coco:** `tests/coco/X.plm` + `.out` (+ `.in`, `.rc`; a test without `.out` runs only under XRoar, like `vsync`), linked at $3000 against the `runtime/coco` hooks and run in sim6809 together with `tests/coco/fakerom.s` (placed by `fakerom.ld`). The fake ROM is loaded last so its S9 entry (a fake `EXEC`) wins. Output keeps the CoCo's CR newlines, so write `.out` files with `printf '...\r'`. `tests/coco/obj/` (main.plm, util.plm, main.out) is a program of two modules linked at $0E00 (the suite checks the S9 entry) and run against the fake ROM linked with `-A PROG=0x0E00`, whose EXEC enters there instead of $3000.
- **xroar:** `tests/coco/obj` too (linked at $0E00 and written by `objcopy09 -O decb` as `T.BIN`; `coco_screen.py` gets marker address `0E00`; expected screen `obj/main.screen`), and the `tests/coco` programs that have a `.screen` file (and optional `.keys`, typed after `EXEC`), run on an emulated CoCo 2 (machine `cocous`, Disk Extended BASIC 1.1). Start each test program with `CALL CLS` so the screen doesn't depend on the ROM's banner. XRoar facts this suite relies on:
  - Trap addresses need a `0x` prefix.
  - `-load` doesn't put a `.BIN` in RAM, and `-run` starts it without going through BASIC's `EXEC`. That's why the suite builds a disk image with `decb` and types `LOADM`.
  - `tools/coco_screen.py` finds RAM in the snapshot by the program's first bytes (last occurrence, because Disk BASIC's buffer holds a copy) instead of parsing the format.
- **os9:** reuses `tests/run/*.plm` (except those with a `/* NOT-OS9: ... */` line, such as `interrupt`) plus fuzz seeds, built with `--os9 --memory 128` and run by `sim6809 --os9` at two placements (`PLMCARGS`/`LDARGS` tests are only built and checked, not run). It also fails on `JSR`/`JMP`, a variable operand without `,U`, or an `M_X` (AT a number) operand with an index or without `>` in the generated `.s`; modules are linked `ld09 -i -Cplmos9` and made by `objcopy09 -O os9 -v 1 -d 256`.
- **flex:** `tests/run/*.plm` (without PLMCARGS or LDARGS) plus fuzz seeds, linked with `runtime/flex`, written by `objcopy09 -O flex` and run by `sim6809 --flex` (which emulates FLEX's `$CD00` entry points, takes WARMS's B as exit status, and stops on writes to `$C700`–`$DFFF`).
- **simon6809:** the run programs plus `tests/simon6809/*.plm` on the Simon6809 board's own monitor ROM (`$SIMON_ROM`, default `~/coco/simon6809/simon09.rom.s19`; skipped if missing) in `sim6809 --swi --io 0xD800 --ft245 0xD000 --entry 0xE000`. Each program's S1/S9 lines (the monitor rejects S0/S5) are typed at the prompt, then `G400` and the `.in` file; the output is cut between the echoed `.G400` line and the monitor's `EFHINZVC A=.. B=..` register display, whose B is the exit status (absent if the program was left waiting for input).
- **searle6809:** the run programs plus `tests/searle6809/*.plm`, each run twice in `sim6809 --acia 0xA000 --stop-at-end --swi --io 0x9000 --rom 0xC000 --reset`: under Jeff Tranter's combined ROM (`$SEARLE_ROM`, default `~/coco/searle6809/combined.s19`: ASSIST09 `L` + S1/S9 + `C 1000`; output cut at `PC-xxxx A-.. B-..`, B = exit status) and Grant's BASIC ROM (`$SEARLE_BASIC`, default `~/coco/searle6809/ExBasROM.hex`, Intel HEX, loaded together with the program; `CLEAR 200,&HFFF` + `EXEC &H1000`; output cut at the first `OK`). A `.vectors` file adds a before/after dump of the interrupt vectors, which must match.
- **kswichit:** the run programs plus `tests/kswichit/*.plm` with `runtime/kswichit` in `sim6809 --swi --acia 0xA000`, loaded together with `tests/kswichit/fakemon.s` (placed by `fakemon.ld`) (last, so its reset entry wins), which stands in for the kit's keypad monitor; CR is stripped from the output.
- **dragonflex:** the run programs (without PLMCARGS or `.in`) on real FLEX: Compusense FLEX for the Dragon 64 (`$FLEX_DISK`, default `~/coco/flex/FLEX_1.3.2.VDK`; skipped if missing) under XRoar `dragon64`. `tools/flexdisk.py` puts `Tnn.CMD` and command files on a copy; STARTUP `EXEC`s `P,MARK` / `P,Tnn` lines (printer output, XRoar `-lp-file`) and `DONE` (`tests/flex/done.s` at $C600, `-trap pc=0xC600`; it and `mark.s` are linked by ld09 and written by `objcopy09 -O flex`). Pitfalls, all in DESIGN.md: `-type` doesn't reach FLEX's keyboard driver, so the boot chain (track 1 sector 1) is patched to skip the date prompt; `O` can't run from EXEC and `I` cancels `P`; EXEC parks itself at the top of user RAM (hence the FLEX hooks' stack at $C700); snapshot RAM offsets vary.
- **nitros9:** the same programs (without `PLMCARGS` or `NOT-OS9`) on NitrOS-9 Level 2 under XRoar (`coco3`). It needs `$NITROS9_DISK` (default `~/coco/nitros9.os9`) and `$COCO3_ROM` (default `/usr/share/mame/roms/coco3.rom`), and skips if they're missing.
  - Each module is named after its file (objcopy09 `-n t<name>`), because a module named like an existing command (ECHO) runs that command instead.
  - The startup script needs `-x` to survive non-zero exit statuses.
  - The image copy is padded to `DD.TOT` sectors, because truncated images make XRoar see too few cylinders and later files get corrupted.
  - `tests/nitros9/done.s` (a module made by objcopy09) reads `$FF6A`, which XRoar traps on to quit.
  - `-timeout` counts emulated seconds.
- **fuzz:** `tests/gen/exprgen.c SEED out.plm out.expected` writes a random expression program (half of them inside a REENTRANT procedure, so the scalars are Y-relative) and computes its expected output with its own C model of the typing rules. A failing program is kept as `build/tests/fuzz-fail-SEED.plm`. If you change a typing rule, change it in both `src/sema.c` and `exprgen.c`.

**sim6809** (options, MMIO, exit statuses) is documented in the sim6809 repo's CLAUDE.md and manual. What plm09 relies on: MMIO at $FF00 (+0 put char, +1 get char/0 at EOF, +2 exit status, +4/+5 print decimal, +6/+7 assert/release IRQ 1, FIRQ 2, NMI 4, +8/+9 timer period, +10 timer lines, +12..+15 the cycle counter, which the run test `time` reads; sim6809 1.1.0 or later), exit status 124 at the instruction limit and 125 on an illegal opcode, `--os9`, `--flex`, `--swi`, `--acia`, `--ft245`, `--stop-at-end`, `--rom`, `--reset`, `--io`, `--entry` and Intel HEX loading. A change there that plm09 needs is made, released and packaged in sim6809 first.

## Documentation rule

Every changed or added feature must update the matching files in `docs/`, in the same commit as the feature:
- `docs/plmc09.md`: compiler options, language, semantics, diagnostics, hooks, code generation
- `docs/DESIGN.md`: architecture, repository layout, test suites, milestones and differences from the plan
- `README.md` as well, whenever anything users see changes
- `docs/man/plmc09.1` whenever plmc09's options, exit statuses or usage change (the man suite checks every `--help` option appears)

Then run `make docs` and commit the regenerated `docs/plmc09.pdf`. The manuals quote real output and messages, so take them from actual runs and check them against the code (for example `plmc09 --help`, and the `error_at`/`unsupported` strings in `src/`).

## Architecture

### Compiler (`src/`)

The pipeline is `lexer.c` → `parser.c` (recursive descent, builds `ast.h` nodes) → `sema.c` (with `symtab.c`) → `codegen.c`, and `main.c` is the driver. Each stage reports the first error through `error_at()` in `util.c` and exits. Error tests match these messages, so a reworded message means updating `tests/err/*.err`.

- **Lexer and parser:**
  - The parser pulls tokens from the lexer through a growable lookahead buffer that also does LITERALLY substitution: `peek_at(k)` expands visible literal names at positions 0..k.
  - A name being *defined* must be read with `next_raw_ident()`, and tested with `raw_type()`, never with an expanding peek. Otherwise an outer literal would be substituted for it.
  - The parser has its own scope stack (`lit_push`/`lit_pop`/`declare_name`) for literals and the names that hide them.
  - Strings are `T_STRING` tokens: one or two characters make a constant, and longer ones are only valid as LITERALLY text.
  - `$` in column 1 starts a control line (`control_line()` in lexer.c); only `$INCLUDE(file)` / `$IC(file)` has an effect, and other controls are skipped (with any `(argument)`) with a warning. The err suite checks only the first line of `.err`, so `control_ignored` checks the warning and then fails on purpose. The lexer keeps a stack of reading positions and switches files transparently; every `Loc` has a `file` index into `src_files` (`loc_file()`), so diagnostics and `src_line(loc)` follow included files. Construct `Loc`s with all three fields (`-Wmissing-field-initializers`). `lex_tokens()` sets `in_body` so LITERALLY text never pops a file or reads a control line.
- **Unsupported features** (PUBLIC and EXTERNAL on variables, `:=`, and so on) are rejected in the parser with "X is not supported".
- **Labels:** any statement can carry labels (`Stmt.labels`). `DECLARE L LABEL [PUBLIC|EXTERNAL]` is a `D_LABEL` decl; sema enters it before `collect_labels()`, which then binds the block-level definition to it (`Symbol.label_declared`/`defined`/`used`). EXTERNAL labels use their exact name in the assembly; PUBLIC ones get `NAME EQU G_NAME`. Every DO body is its own scope, and `collect_labels()` must run before a block's declarations and statements are checked, because labels may be used before they are defined, even from procedures.
- **Arrays:** `NAME(args)` in an expression is parsed as `E_CALL`. Sema turns it into `E_INDEX` (`lhs` = subscript) when NAME is an array, and folds the built-ins `LENGTH`/`LAST`/`SIZE` into constants (`LENGTH`/`LAST` are BYTE if 255 or less). Assignment targets are parsed as `E_INDEX` directly.
- **Built-ins:** all PL/M-80 built-in procedures other than LENGTH/LAST/SIZE, on undeclared names, become `E_BUILTIN` (`builtin`, `lhs` = argument, `rhs` = count; MOVE keeps `args`) in `check_value_builtin()` (table `builtins[]`; TIME and MOVE only as `CALL`), compiled by `gen_builtin()`; `exprgen.c` models most of them. The predeclared variables MEMORY and STACKPTR are symbols (`Symbol.predef`) in a scope with id -1 around the program's, so declarations hide them: MEMORY is the label `RT_MEMORY` (after everything, or `--memory` bytes of an OS-9 data area), and a read of STACKPTR becomes `BI_STACKPTR`. Hooks give `RT_CYCLES100` (TIME). INPUT and OUTPUT (8080 port I/O) are deliberately not provided: `lookup()` reports an undeclared one as "not supported" (use a BYTE variable AT the device), and they are ordinary declarable names.
- **Structures:** `NAME[(i)].M[(j)]` becomes `E_MEMBER` (`member_suffix()`). A whole structure is only allowed under `.` and the built-ins, which sema tracks with `whole_ok`/`shorthand_ok`; always check subscripts with `check_sub()`, which clears them.
- **Declaration order:** sema processes declarations in source order (declare before use). A procedure's name is visible inside its own body. The one exception: `check_block` predeclares the outer level's REENTRANT procedures (`Symbol.pending`), and `lookup()` lets only REENTRANT procedures see a pending one.
- **Output of sema:** it gives every `Expr` a `type` (BYTE or ADDRESS), resolves `sym`, sets `Stmt.proc` for RETURN, and fills `sema_vars` (the data section) and `sema_procs` (the order procedures are emitted in). It also checks argument counts and typed/untyped procedure use, and builds a call graph that rejects any cycle through a procedure that isn't REENTRANT (`check_recursion`), because those use static storage as in classic PL/M-80.

Debug output: `plmc09 --tokens` and `plmc09 --ast`.

**Semantic rules that are easy to get wrong:**
- All arithmetic and comparisons are unsigned.
- BYTE op BYTE for `+ - MOD AND OR XOR` gives BYTE; `+ -` wrap at 8 bits *before* any widening.
- `*` and `/` always give an ADDRESS result. `MOD` follows the `+ -` rule: BYTE MOD BYTE is BYTE. (Checked against the z80pack PL/M-80 summary; Intel manual 9800268B is the primary source.)
- One-character string constants are BYTE, two-character ones ADDRESS.
- Relationals give 0FFH or 00H.
- IF and WHILE test only bit 0 of the condition.
- AND and OR do not short-circuit.
- The "flags" (PLUS, MINUS, SCL, SCR, DEC, CARRY, ZERO, SIGN, PARITY) are those of the last `+ - PLUS MINUS SCL SCR DEC` executed, kept in `RT_CC` (carry bit 0, half carry bit 5) and `RT_RES` (the result; a BYTE stored twice) by `save_flags()`, only as far as `sema_carry`/`sema_half`/`sema_result` say; interrupt entry code saves them. Right operands are evaluated before left ones (and a count before its pattern), and `exprgen.c`'s carry statements model exactly that, so keep the order if you change `gen_operands`. In BYTE code A is free, which `save_flags` and DEC rely on.
- Constants of 255 or less are typed BYTE.

**Code generation conventions:**
- BYTE values live in B and ADDRESS values in D.
- A binary operator evaluates its right operand, pushes it, evaluates the left, then combines with `op ,S+` or `op ,S++`.
- Statement control flow uses long branches. Comparisons use unsigned branches only (BLO/BHS/BHI/BLS).
- A BYTE result is widened with `CLRA` only where a 16-bit value is needed (`gen_as`).
- Relational results are produced as values with a short branch. IF and WHILE conditions skip that and branch straight on the compare (`gen_cond_false`).
- BYTE*BYTE uses `MUL` inline. Everything else calls `RT_MUL16` or `RT_DIV16` (`runtime/mul16.s`, `div16.s`), with X = left and D = right; DIV16 returns the quotient in D and the remainder in X.
- **Internal calls:** if no argument contains a call, each argument is stored straight into the callee's static parameter slot. Otherwise all arguments are pushed first and then popped into the slots, so that `F(1,F(2,3))` works. Then `JSR P_name`.
- **EXTERNAL calls (the hook ABI):** each argument is pushed as a 16-bit word, the last one is also left in D, then `JSR NAME` and `LEAS 2n,S`.
- **PUBLIC procedures:** `emit_public_entry()` writes, after the procedure, an entry labeled with the bare name that accepts that ABI (words on the stack, arg i of n at `2+2*(n-1-i),S`): it stores them in the static parameter slots and `JMP P_X`, or for REENTRANT re-pushes them in declared widths, calls and pops. Sema: outer level only, not with EXTERNAL, not a register name; `sema_public_procs`.
- **Modules and imports:** every as09 output is an object for ld09. `sema_main` (the outer block has statements) makes it the main module, which exports `PLM_MAIN`; only it may have INTERRUPT procedures, `--vectors` or INITIAL AT a number. PUBLIC procedures and labels are `EXPORT`ed. Anything another module defines must be `IMPORT`ed: call runtime/hook routines with `call_rt()` (or `need()` the name), and take an EXTERNAL procedure's or label's name through `ext()`; codegen lists the collected names at the end, and the suites assemble without `as09 -u`, so a missing one fails. MEMORY is ld09's `__end` (imported in `.DATA`; an `EQU` can't name an import). `--org` and `--obj` were removed in 0.7.0. Flags (`RT_CC`/`RT_RES`) are per module.

**OS-9 mode (`--os9`, `pic` in codegen.c):**
- Variable operands must go through `var_ref()`, which adds `,U`, and calls and jumps through `emit_call()`/`emit_jump()`, which give LBSR/LBRA. Never emit a variable label or `JSR`/`JMP` directly.
- The output: `.TEXT`, `EXPORT PLM_MAIN`, the variables as absolute offsets (`V_X EQU n`, before the code so as09 uses short `,U` forms; `emit_data_area()`), the code, aliases of DATA variables (`emit_code_aliases()`), then `.DATA` with one common block `RT_DATA COMM n` holding them all and MEMORY (an `RMB` would be put in the module as zeros). Linked by `ld09 -i -Lruntime -Lruntime/os9 -Cplmos9 ... -lhooks -lplm` (data at 0), made a module by `objcopy09 -O os9 -n NAME -v 1 -d 256` (the 256-byte stack is plm09's default; objcopy09's is 1024). `crtplmos9.o` checks `RT_DATA` is at offset 0, so OS-9 hooks keep no data in the data area (stack buffers). A variable AT a number is `>M_X` (DP is the data page). `--name`/`--stack` were removed in 0.7.0.
- In this mode, hooks must preserve U and be position-independent.

**Names in the output.** PL/M identifiers contain no `_`, so these prefixes never collide with user names:

| Name | Meaning |
|---|---|
| `V_X` | global variable |
| `Vn_X` | variable local to procedure scope n |
| `M_X` / `Mn_X` | variable AT a fixed address (`Symbol.absolute`) |
| `P_X` | procedure |
| `G_X` / `Gn_X` | statement label |
| `Lnnn` | compiler label |
| `RT_*` | runtime routine |
| `PLM_*` | hook entry point |
| exact name | EXTERNAL procedure |

**Layout of the generated .s file** (as09):
1. `.TEXT`, `SETDP 0`, `EXPORT PLM_MAIN` (main module) and the PUBLIC names
2. `PLM_MAIN`, the procedures, PUBLIC and interrupt entries, DATA and INITIAL templates
3. `.DATA`: `RT_MAINS`/`RT_CC`/`RT_RES`, every variable in declaration order (one section: an alias may span several), then the AT aliases' `EQU`s; `IMPORT __end` if MEMORY is used
4. `.TEXT`: the constant lists, and with `--vectors` the table $FFF0–$FFFF in `LOC 15` (placed by `runtime/vectors.ld`)
5. the `IMPORT`s, `END` (no entry: crtplm.o's `ENTRY RT_START` gives it)

**Runtime libraries** (DESIGN.md "Runtime libraries"): `runtime/crt0.s` → `crtplm.o` (`ld09 -Cplm`: sets the stack, DP=0, `JSR PLM_MAIN`, `JMP PLM_EXIT`), one module per routine in `runtime/libplm.a` (ld09 links only those used), and each target's `runtime/TARGET/hooks.s` → `libhooks.a`, chosen by `-Lruntime/TARGET -lhooks`: `sim` for the simulator, `coco` for a Color Computer under Color BASIC (`objcopy09 -O decb`), `flex` for FLEX 9 (only the DOS jump table; `objcopy09 -O flex`), `simon6809` (Simon6809 board, BUGGY monitor vectors), `kswichit` (Wichit Sirichote's 6809 kit, ACIA at $A000), `searle6809` (Grant Searle's SBC, ACIA at $A000, ASSIST09 or BASIC); `example/hooks.s` (MC6850 ACIA) is the template for other hardware, linked as an object in place of `-lhooks`. Hooks export `RT_STACKTOP`, `RT_CYCLES100`, `RT_TIMEK` (= (RT_CYCLES100-4)/8: as09 can't compute with an import), `PLM_EXIT`, `PLM_HALT`, `PLM_SETINT` and their procedures; writable data in `.DATA`; `IMPORT` a symbol in the segment it is defined in (`RT_ENTRYS` in `.DATA`, routines in `.TEXT`), or ld09 warns. `RT_STACKTOP` = 0 makes crt0 keep the caller's stack, which the CoCo and Searle hooks use to return through `RT_ENTRYS`. Compiler output never depends on the target or the address. OS-9 modules link `crtplmos9.o` (`-Cplmos9`) and `runtime/os9/libhooks.a`.

**GOTO in codegen:** within a procedure (or main) a GOTO is just `LBRA`, because statements leave the stack balanced. A GOTO out of a procedure (`Stmt.goto_out`) must `LDS RT_MAINS`, which `PLM_MAIN` saves at entry when `sema_goto_out` is set. Keep that invariant if you add anything that leaves data on the stack across statements.

**BASED and `.` in codegen:**
- BASED variables are never `fixed_location()`. They are reached through `based_location()` / `gen_base_x()`, which loads X with the base's value, or through `gen_elem_offset()`.
- `gen_addr()` handles every form of the dot operator. In `--os9` mode the address of a variable must come from `LEAX ...,U` and that of a procedure or constant list from `,PCR`, never from an immediate label.

**INITIAL/DATA in codegen:** as09 output has `FCB`/`FDB` (INITIAL among the variables in `.DATA`, DATA among the code); INITIAL AT a number is a template that the `PLM_MAIN` prologue copies there (`needs_template()`, as in `--os9`). In `--os9` modules, DATA lives in the module and must be reached `,PCR` (`var_ref()` → `pic_suffix()` checks `Symbol.in_code`), and INITIAL is a module template copied in by the `PLM_MAIN` prologue (`RT_COPY`), with addresses stored at run time. Emit constant lists after everything that might register one.

**AT in codegen:** an AT variable is an `EQU` (`at_text()`): `M_X EQU $nnnn` for a number, or the target's label plus offset for an alias, which inherits the target's `absolute`/`in_code`. The EQUs come after all variables' storage (no EQU may refer forward: as09 can't). `pic_suffix()` gives no suffix for absolute variables, and `gen_base_x()`/`gen_addr()` use `#M_X` for them even in `--os9` mode. INITIAL AT an alias is written into the storage it lands in (`build_images()`/`emit_image()`, no `ORG`). These codegen checks (and `--vectors` outside the main module) are the only errors after sema; `error_at()`/`fatal()` remove the output file (`output_path`).

**Structures in codegen:** every reference (`E_NAME`, `E_INDEX`, `E_MEMBER`) goes through `const_offset()` → `fixed_location`/`based_location`, or through `gen_elem_offset()` (computed offset in D, base in X after any `RT_MUL16`). Element sizes come from the symbol (`elem_size`), not from the expression's type.

**Arrays in codegen:**
- Use `fixed_location()` for variables and constant-subscript elements; it gives a byte offset for `var_ref()`.
- Computed subscripts go through `gen_elem_offset()`, which leaves the offset in D and the base in X.
- A store pushes the value first.

**Iterative DO / DO CASE:** these follow the PL/M-80 manual's rules exactly (limit and step re-evaluated, exit on wrap-around), and the fuzz model in `exprgen.c` mirrors them. Change both together. DO CASE tables hold offsets (`FDB Lk-Ltab`), so they stay position-independent.

**REENTRANT in codegen:** a REENTRANT procedure's parameters and variables are `Symbol.storage == ST_FRAME` (still in `sema_vars`, with `owner` = the procedure, skipped by `emit_variables`). `layout_frame()` in sema gives offsets from Y; `emit_frame()` emits them as `EQU`s before the procedure, and `var_ref()` adds `,Y`. Y must survive everything a REENTRANT procedure calls: EXTERNAL calls are wrapped in `PSHS Y`/`PULS Y` whenever `sema_reentrant`, and nothing else may use Y (only the `--os9` INITIAL prologue does, before any procedure runs). Callers push arguments in their declared widths and pop them with `LEAS`.

**INTERRUPT in codegen:** `sema_interrupt[n]` (0 IRQ, 1 FIRQ, 2 NMI). `PLM_MAIN` calls the hook `PLM_SETINT` (B = n, X = `RT_INTn`) for each; `RT_INTn` (after the procedures) sets DP=0, calls the procedure and does `RTI`, saving the registers itself for FIRQ. A CALL of an interrupt procedure is followed by `ANDCC #$AF`. Not allowed with `--os9`. Hooks for new targets need `PLM_SETINT` only if programs use INTERRUPT.

Keep the PL/M-80 reserved words of unimplemented features reserved in the lexer.

## as09 and ld09 pitfalls

- No `-I`, `-D`, `IFDEF`/`IFNDEF`, `PRAGMA` or `END label`; an `EQU` may not refer forward or name an import; `ORG` in an object only takes an absolute address, within the segment. Labels can't be register names.
- `.DATA` and `.BSS` are both segment 3, and objcopy09 writes `.BSS` as zeros anyway; an a.out holds only text and data, so a section far away (vectors) needs a script with `OUTPUT_FORMAT(srec)`.
- ld09 links only modules something refers to, and searches a library only for what is undefined when it is read: `-Cplm prog.o ... -lhooks -lplm`.
- `as09 -l FILE` writes a listing; errors go to stdout.
- mc6809-tools 1.0.0 or later (or bcc09 1.0.1): as09 reports an unknown operation ("opcode expected"; bcc09 1.0.0 took it silently for a label, so lwasm's `ZMB` assembled to nothing), and objcopy09 writes an OS-9 module's edition (1). Use only as09's directives (`FCB`, `FDB`, `FCC`, `RMB`, `EQU`, `COMM`, `LOC`, `.TEXT`/`.DATA`, `EXPORT`/`IMPORT`/`ENTRY`).
