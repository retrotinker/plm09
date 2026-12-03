#!/usr/bin/env bash
# plm09 test runner.  Programs run in sim6809 and FLEX programs are made
# by srec2flex, from the sim6809 project: $SIM6809 and $SREC2FLEX, default
# from PATH.
#   run_tests.sh rt|man|lex|parse|err|run|coco|xroar   run one suite
#   run_tests.sh os9 [N]                   run tests + N fuzz seeds as OS-9 modules
#   run_tests.sh flex [N]                  run tests + N fuzz seeds as FLEX commands
#   run_tests.sh dragonflex                run tests on real FLEX (Dragon 64, XRoar)
#   run_tests.sh obj                       multi-module programs: plmc09 --obj, lwasm -f obj, lwlink
#   run_tests.sh fuzz [N]                  random expression tests
#   run_tests.sh one FILE.plm              compile, assemble, simulate one program
set -u

ROOT=$(cd "$(dirname "$0")/.." && pwd)
BUILD=$ROOT/build
PLMC=$BUILD/plmc09
SIM=$(command -v "${SIM6809:-sim6809}") || { echo "${SIM6809:-sim6809} not found (https://github.com/retrotinker/sim6809)" >&2; exit 2; }
S2F=$(command -v "${SREC2FLEX:-srec2flex}") || { echo "${SREC2FLEX:-srec2flex} not found (https://github.com/retrotinker/sim6809)" >&2; exit 2; }
OUT=$BUILD/tests
LWASM=(lwasm -9 -f srec -I "$ROOT/runtime" -I "$ROOT/runtime/sim")
# bcc09's assembler and linker (https://github.com/retrotinker/bcc09), and
# the runtime libraries they build (make runtime)
AS09=$(command -v "${AS09:-as09}") || { echo "${AS09:-as09} not found (https://github.com/retrotinker/bcc09)" >&2; exit 2; }
LD09=$(command -v "${LD09:-ld09}") || { echo "${LD09:-ld09} not found (https://github.com/retrotinker/bcc09)" >&2; exit 2; }
OBJCOPY09=$(command -v "${OBJCOPY09:-objcopy09}") || { echo "${OBJCOPY09:-objcopy09} not found (https://github.com/retrotinker/bcc09)" >&2; exit 2; }

pass=0
fail=0
mkdir -p "$OUT"

ok()  { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL $1: $2"; }

# assemble ASM -> S19; listing alongside
assemble() {
    "${LWASM[@]}" --list="${2%.s19}.lst" -o "$2" "$1" 2>"$2.err"
}

# compare actual file $2 with expected $3; name $1
check_diff() {
    if diff -u "$3" "$2" >"$2.diff" 2>&1; then
        return 0
    fi
    bad "$1" "output differs (see $2.diff)"
    head -20 "$2.diff"
    return 1
}

# runtime test: tests/rt/X.s, assembled by as09 and linked by ld09 at $0100
# with the runtime libraries: with crtplm.o and the sim hooks if it
# exports PLM_MAIN (as a compiled program would), otherwise with the check
# harness (tests/rt/harness.s).  It is run, and its stdout plus "rc=N"
# compared with X.out.
suite_rt() {
    local f name base objs
    "$AS09" -o "$OUT/rt-harness.o" "$ROOT/tests/rt/harness.s" >"$OUT/rt-harness.err" 2>&1 ||
        { bad rt/harness "as09 failed"; cat "$OUT/rt-harness.err"; return; }
    for f in "$ROOT"/tests/rt/*.s; do
        [ -e "$f" ] || continue
        name=rt/$(basename "$f" .s)
        [ "$name" = rt/harness ] && continue
        base=$OUT/rt-$(basename "$f" .s)
        if ! "$AS09" -o "$base.o" -l "$base.lst" "$f" >"$base.err" 2>&1; then
            bad "$name" "as09 failed"; cat "$base.err"; continue
        fi
        if grep -qE '^[[:space:]]+EXPORT[[:space:]].*PLM_MAIN' "$f"; then
            objs=(-Cplm "$base.o" -lhooks -lplm)
        else
            objs=("$OUT/rt-harness.o" "$base.o" -lplm -lhooks)
        fi
        if ! "$LD09" -T0100 -L"$ROOT/runtime" -L"$ROOT/runtime/sim" -o "$base.out" "${objs[@]}" \
                >"$base.err" 2>&1 ||
            ! "$OBJCOPY09" -O srec "$base.out" "$base.s19" >>"$base.err" 2>&1; then
            bad "$name" "link failed"; cat "$base.err"; continue
        fi
        # ld09's warnings (such as a symbol imported in the wrong segment)
        if [ -s "$base.err" ]; then
            bad "$name" "link warnings"; cat "$base.err"; continue
        fi
        "$SIM" "$base.s19" </dev/null >"$base.stdout" 2>"$base.stderr"
        echo "rc=$?" >>"$base.stdout"
        check_diff "$name" "$base.stdout" "${f%.s}.out" && ok
    done
}

suite_golden() {    # $1 = dir, $2 = plmc09 flag, $3 = expected extension
    local f name act
    for f in "$ROOT/tests/$1"/*.plm; do
        [ -e "$f" ] || continue
        name=$1/$(basename "$f" .plm)
        act=$OUT/$1-$(basename "$f" .plm).$3
        "$PLMC" "$2" "$f" >"$act" 2>&1
        check_diff "$name" "$act" "${f%.plm}.$3" && ok
    done
}

suite_err() {
    local f name act want args
    for f in "$ROOT"/tests/err/*.plm; do
        [ -e "$f" ] || continue
        name=err/$(basename "$f" .plm)
        act=$OUT/err-$(basename "$f" .plm).stderr
        args=$(sed -n '1s/^\/\* PLMCARGS: \(.*\) \*\/$/\1/p' "$f")
        # shellcheck disable=SC2086
        if "$PLMC" $args -o "$OUT/err.asm" "$f" 2>"$act" >/dev/null; then
            bad "$name" "compiled without error"; continue
        fi
        want=$(head -1 "${f%.plm}.err")
        if grep -qF -- "$want" "$act"; then ok; else
            bad "$name" "expected '$want' in:"; cat "$act"
        fi
    done
}

# compile+assemble+run; stdout plus "rc=N" goes to $2.  A first line
# "/* PLMCARGS: ... */" in the source passes extra compiler options.
build_and_run() {
    local base=${2%.stdout} args
    args=$(sed -n '1s/^\/\* PLMCARGS: \(.*\) \*\/$/\1/p' "$1")
    # shellcheck disable=SC2086
    "$PLMC" $args -o "$base.asm" "$1" 2>"$base.plmc09.err" || { cat "$base.plmc09.err"; return 10; }
    assemble "$base.asm" "$base.s19" || { cat "$base.s19.err"; return 11; }
    "$SIM" "$base.s19" <"${3:-/dev/null}" >"$2" 2>"$base.sim.err"
    echo "rc=$?" >>"$2"
}

suite_run() {
    local f name act exp
    for f in "$ROOT"/tests/run/*.plm; do
        [ -e "$f" ] || continue
        name=run/$(basename "$f" .plm)
        act=$OUT/run-$(basename "$f" .plm).stdout
        build_and_run "$f" "$act" "$( [ -e "${f%.plm}.in" ] && echo "${f%.plm}.in")" \
            || { bad "$name" "build failed"; continue; }
        exp=$OUT/run-$(basename "$f" .plm).expected
        cat "${f%.plm}.out" >"$exp"
        echo "rc=$(cat "${f%.plm}.rc" 2>/dev/null || echo 0)" >>"$exp"
        check_diff "$name" "$act" "$exp" && ok
    done
    # the example (real hardware) hooks must assemble with compiled code
    if [ -e "$OUT/run-hello.asm" ]; then
        if lwasm -9 -f srec -I "$ROOT/runtime" -I "$ROOT/runtime/example" \
                -o "$OUT/hello-example.s19" "$OUT/run-hello.asm" 2>"$OUT/hello-example.err"; then
            ok
        else
            bad run/example-hooks "lwasm failed with runtime/example hooks"
            cat "$OUT/hello-example.err"
        fi
    fi
}

# Programs of several modules (tests/obj/NAME/*.plm, with main.plm the main
# module): each compiled with --obj and assembled with lwasm -f obj (all
# with the simulator's hooks on the include path, which only the main
# module uses), linked by lwlink with runtime/plm09.link, run in sim6809;
# stdout and the exit status compared with NAME/main.out (+ main.rc,
# main.in).  Every module must assemble with no INCLUDE but the main one's.
suite_obj() {
    local d name base f m objs
    for d in "$ROOT"/tests/obj/*/; do
        [ -e "$d/main.plm" ] || continue
        name=obj/$(basename "$d")
        base=$OUT/obj-$(basename "$d")
        objs=()
        for f in "$d"*.plm; do
            m=$base-$(basename "$f" .plm)
            if ! "$PLMC" --obj -o "$m.asm" "$f" 2>"$m.plmc09.err"; then
                bad "$name" "plmc09 failed on $(basename "$f")"; cat "$m.plmc09.err"; continue 2
            fi
            if ! lwasm -9 -f obj -I "$ROOT/runtime" -I "$ROOT/runtime/sim" --list="$m.lst" \
                    -o "$m.o" "$m.asm" 2>"$m.o.err"; then
                bad "$name" "lwasm failed on $(basename "$f")"; cat "$m.o.err"; continue 2
            fi
            objs+=("$m.o")
        done
        if ! lwlink -f srec -s "$ROOT/runtime/plm09.link" -m "$base.map" -o "$base.s19" \
                "${objs[@]}" 2>"$base.link.err"; then
            bad "$name" "lwlink failed"; cat "$base.link.err"; continue
        fi
        "$SIM" "$base.s19" <"$( [ -e "$d/main.in" ] && echo "$d/main.in" || echo /dev/null)" \
            >"$base.stdout" 2>"$base.sim.err"
        echo "rc=$?" >>"$base.stdout"
        cat "$d/main.out" >"$base.expected"
        echo "rc=$(cat "$d/main.rc" 2>/dev/null || echo 0)" >>"$base.expected"
        check_diff "$name" "$base.stdout" "$base.expected" && ok
    done
}

# CoCo hooks in sim6809, against tests/coco/fakerom.asm (a stand-in for
# the Color BASIC ROM whose fake EXEC also checks the stack on return)
suite_coco() {
    local rom=$OUT/coco-fakerom.s19 f name base exp
    if ! lwasm -9 -f srec -o "$rom" "$ROOT/tests/coco/fakerom.asm" 2>"$rom.err"; then
        bad coco/fakerom "lwasm failed"; cat "$rom.err"; return
    fi
    for f in "$ROOT"/tests/coco/*.plm; do
        [ -e "${f%.plm}.out" ] || continue          # XRoar-only (vsync)
        name=coco/$(basename "$f" .plm)
        base=$OUT/coco-$(basename "$f" .plm)
        if ! "$PLMC" --org 3000H -o "$base.asm" "$f" 2>"$base.plmc09.err"; then
            bad "$name" "plmc09 failed"; cat "$base.plmc09.err"; continue
        fi
        if ! lwasm -9 -f srec -I "$ROOT/runtime" -I "$ROOT/runtime/coco" \
                -o "$base.s19" "$base.asm" 2>"$base.s19.err"; then
            bad "$name" "lwasm failed"; cat "$base.s19.err"; continue
        fi
        cat "$base.s19" "$rom" >"$base.both.s19"     # ROM last: its S9 entry wins
        "$SIM" "$base.both.s19" <"$( [ -e "${f%.plm}.in" ] && echo "${f%.plm}.in" || echo /dev/null)" \
            >"$base.stdout" 2>"$base.sim.err"
        echo "rc=$?" >>"$base.stdout"
        exp=$base.expected
        cat "${f%.plm}.out" >"$exp"
        echo "rc=$(cat "${f%.plm}.rc" 2>/dev/null || echo 0)" >>"$exp"
        check_diff "$name" "$base.stdout" "$exp" && ok
    done
    # an --obj program linked with runtime/coco/plm09.link (code at $0E00),
    # against a fake ROM whose EXEC enters it there
    local d=$ROOT/tests/coco/obj m objs=()
    base=$OUT/coco-obj
    if ! lwasm -9 -f srec -DPROG=3584 -o "$base-rom.s19" "$ROOT/tests/coco/fakerom.asm" \
            2>"$base-rom.err"; then
        bad coco/obj "lwasm failed on the fake ROM"; cat "$base-rom.err"; return
    fi
    for f in "$d"/main.plm "$d"/util.plm; do       # the main module first: RT_START at $0E00
        m=$base-$(basename "$f" .plm)
        if ! "$PLMC" --obj -o "$m.asm" "$f" 2>"$m.plmc09.err" ||
           ! lwasm -9 -f obj -I "$ROOT/runtime" -I "$ROOT/runtime/coco" -o "$m.o" "$m.asm" \
               2>"$m.o.err"; then
            bad coco/obj "build failed on $(basename "$f")"; cat "$m.plmc09.err" "$m.o.err" 2>/dev/null
            return
        fi
        objs+=("$m.o")
    done
    if ! lwlink -f srec -s "$ROOT/runtime/coco/plm09.link" -m "$base.map" -o "$base.s19" \
            "${objs[@]}" 2>"$base.link.err"; then
        bad coco/obj "lwlink failed"; cat "$base.link.err"; return
    fi
    if ! grep -q '^S9030E00' "$base.s19"; then
        bad coco/obj "entry point is not \$0E00"; return
    fi
    cat "$base.s19" "$base-rom.s19" >"$base.both.s19"
    "$SIM" "$base.both.s19" </dev/null >"$base.stdout" 2>"$base.sim.err"
    echo "rc=$?" >>"$base.stdout"
    cat "$d/main.out" >"$base.expected"
    echo "rc=0" >>"$base.expected"
    check_diff coco/obj "$base.stdout" "$base.expected" && ok
}

# The same CoCo programs on an emulated CoCo 2 (XRoar, Disk Extended Color
# BASIC): each X.plm with an X.screen file is put on a disk image and run
# with  POKE&H2F00,57:LOADM"T":EXEC:EXEC&H2F00  (plus X.keys, if present,
# typed afterwards).  XRoar traps at $2F00, which is reached only if the
# program returned to BASIC, snapshots the machine, and the text screen is
# compared with X.screen.  tests/coco/obj, an --obj program, is linked by
# lwlink into a .BIN at $0E00 and run the same way.  Skipped when xroar,
# decb or the ROMs are missing.
suite_xroar() {
    local f name base marker keys
    for t in xroar decb; do
        command -v $t >/dev/null || { echo "xroar: $t not found (skipped)"; exit 0; }
    done
    if ! xroar -q -machine cocous -ui null -ao null -timeout 1 >/dev/null 2>&1; then
        echo "xroar: cannot start a cocous machine; missing ROMs? (skipped)"; exit 0
    fi
    for f in "$ROOT"/tests/coco/*.plm; do
        [ -e "${f%.plm}.screen" ] || continue
        name=xroar/$(basename "$f" .plm)
        base=$OUT/xroar-$(basename "$f" .plm)
        rm -f "$base.sna" "$base.dsk"
        if ! "$PLMC" --org 3000H -o "$base.asm" "$f" 2>"$base.plmc09.err" ||
           ! lwasm -9 -f decb -I "$ROOT/runtime" -I "$ROOT/runtime/coco" \
                -o "$base.bin" "$base.asm" 2>"$base.err" ||
           ! decb dskini "$base.dsk" >/dev/null 2>&1 ||
           ! decb copy -2 -b "$base.bin" "$base.dsk,T.BIN" >/dev/null 2>&1; then
            bad "$name" "build failed"; cat "$base.plmc09.err" "$base.err" 2>/dev/null; continue
        fi
        marker=$(od -An -tx1 -j5 -N8 "$base.bin" | tr -d ' \n')   # first 8 bytes at $3000
        keys=$(cat "${f%.plm}.keys" 2>/dev/null)
        timeout 120 xroar -q -machine cocous -ui null -ao null -no-ratelimit \
            -load-fd0 "$base.dsk" -type "POKE&H2F00,57:LOADM\"T\":EXEC:EXEC&H2F00\r$keys" \
            -trap pc=0x2F00 -trap-snap "$base.sna" -trap-timeout 0 -timeout 60 >/dev/null 2>&1
        if [ ! -e "$base.sna" ]; then
            bad "$name" "never returned to BASIC (no trap at \$2F00)"; continue
        fi
        python3 -I "$ROOT/tools/coco_screen.py" "$base.sna" "$marker" 3000 >"$base.screen"
        check_diff "$name" "$base.screen" "${f%.plm}.screen" && ok
    done
    # the --obj program, linked with runtime/coco/plm09.link into a .BIN
    local d=$ROOT/tests/coco/obj m objs=()
    base=$OUT/xroar-obj
    rm -f "$base.sna" "$base.dsk"
    for f in "$d"/main.plm "$d"/util.plm; do
        m=$base-$(basename "$f" .plm)
        if ! "$PLMC" --obj -o "$m.asm" "$f" 2>"$m.plmc09.err" ||
           ! lwasm -9 -f obj -I "$ROOT/runtime" -I "$ROOT/runtime/coco" -o "$m.o" "$m.asm" \
               2>"$m.o.err"; then
            bad xroar/obj "build failed on $(basename "$f")"; cat "$m.plmc09.err" "$m.o.err" 2>/dev/null
            return
        fi
        objs+=("$m.o")
    done
    if ! lwlink -f decb -s "$ROOT/runtime/coco/plm09.link" -o "$base.bin" "${objs[@]}" \
            2>"$base.link.err" ||
       ! decb dskini "$base.dsk" >/dev/null 2>&1 ||
       ! decb copy -2 -b "$base.bin" "$base.dsk,T.BIN" >/dev/null 2>&1; then
        bad xroar/obj "link or disk image failed"; cat "$base.link.err"; return
    fi
    marker=$(od -An -tx1 -j5 -N8 "$base.bin" | tr -d ' \n')       # first 8 bytes at $0E00
    timeout 120 xroar -q -machine cocous -ui null -ao null -no-ratelimit \
        -load-fd0 "$base.dsk" -type "POKE&H2F00,57:LOADM\"T\":EXEC:EXEC&H2F00\r" \
        -trap pc=0x2F00 -trap-snap "$base.sna" -trap-timeout 0 -timeout 60 >/dev/null 2>&1
    if [ ! -e "$base.sna" ]; then
        bad xroar/obj "never returned to BASIC (no trap at \$2F00)"; return
    fi
    python3 -I "$ROOT/tools/coco_screen.py" "$base.sna" "$marker" 0E00 >"$base.screen"
    check_diff xroar/obj "$base.screen" "$d/main.screen" && ok
}

# Every run test (and some fuzz programs) again as OS-9 modules: compiled
# with --os9, assembled with -f os9 and the runtime/os9 hooks, and run by
# sim6809 --os9 at two different module and data addresses, which must give
# the same output.  The generated code must contain no absolute calls or
# jumps and no variable reference that isn't U-relative, and (if toolshed is
# installed) "os9 ident" must accept the module.
OS9_PLACES=("" "--load 0x3123 --data 0x9E00")

os9_build() {     # $1 = source, $2 = base path, [$3 = module name]; module in $2.mod
    # --memory: room for MEMORY (the memory test uses 100 bytes of it)
    "$PLMC" --os9 --memory 128 ${3:+--name "$3"} -o "$2.asm" "$1" 2>"$2.plmc09.err" || { cat "$2.plmc09.err"; return 1; }
    lwasm -9 -f os9 -I "$ROOT/runtime" -I "$ROOT/runtime/os9" \
        --list="$2.lst" -o "$2.mod" "$2.asm" 2>"$2.err" || { cat "$2.err"; return 1; }
}

os9_check_pic() {   # $1 = name, $2 = generated .asm
    # absolute = operand without an index register (JMP D,X is fine)
    if grep -nE '^[[:space:]]+(JSR|JMP)[[:space:]]+[^,[:space:]]+([[:space:]]|$)' "$2" >"$2.pic"; then
        bad "$1" "absolute JSR/JMP in --os9 output"; cat "$2.pic"; return 1
    fi
    if grep -nE '^[[:space:]]+[A-Z]+[[:space:]]+#?V[0-9]*_[A-Z0-9]+(\+[0-9]+)?([[:space:]]|$)' "$2" >"$2.pic"; then
        bad "$1" "variable reference that is not U-relative"; cat "$2.pic"; return 1
    fi
    if grep -nE '^[[:space:]]+[A-Z]+[[:space:]]+M[0-9]*_[A-Z0-9]+(\+[0-9]+)?,' "$2" >"$2.pic"; then
        bad "$1" "fixed-address (AT) variable reference that is relative"; cat "$2.pic"; return 1
    fi
    if command -v os9 >/dev/null && ! os9 ident "${2%.asm}.mod" 2>&1 | grep -q 'CRC.*(Good)'; then
        bad "$1" "os9 ident does not accept the module"; return 1
    fi
}

os9_run() {    # $1 = name, $2 = module, $3 = input, $4 = expected; all places
    local place out=${2%.mod}.stdout
    for place in "${OS9_PLACES[@]}"; do
        # shellcheck disable=SC2086
        "$SIM" --os9 $place "$2" <"$3" >"$out" 2>"$out.err"
        echo "rc=$?" >>"$out"
        check_diff "$1 ${place:-(default addresses)}" "$out" "$4" || return 1
    done
}

suite_os9() {
    local f name base exp n=${1:-25} seed gen=$BUILD/exprgen
    for f in "$ROOT"/tests/run/*.plm; do
        [ -e "$f" ] || continue
        grep -q '^/\* NOT-OS9:' "$f" && continue      # e.g. INTERRUPT procedures
        name=os9/$(basename "$f" .plm)
        base=$OUT/os9-$(basename "$f" .plm)
        os9_build "$f" "$base" || { bad "$name" "build failed"; continue; }
        os9_check_pic "$name" "$base.asm" || continue
        # --org/--vectors/AT-a-number tests: build and check only
        grep -q '^/\* PLMCARGS:' "$f" && { ok; continue; }
        exp=$base.expected
        cat "${f%.plm}.out" >"$exp"
        echo "rc=$(cat "${f%.plm}.rc" 2>/dev/null || echo 0)" >>"$exp"
        os9_run "$name" "$base.mod" "$( [ -e "${f%.plm}.in" ] && echo "${f%.plm}.in" || echo /dev/null)" "$exp" && ok
    done
    cc -std=c11 -O2 -Wall -Wextra -Werror -o "$gen" "$ROOT/tests/gen/exprgen.c" || { bad os9/fuzz "generator build"; return; }
    for seed in $(seq 1001 $((1000 + n))); do
        base=$OUT/os9-fuzz
        "$gen" "$seed" "$base.plm" "$base.expected"
        echo "rc=0" >>"$base.expected"
        if ! os9_build "$base.plm" "$base"; then
            bad "os9/fuzz/$seed" "build failed"
        elif os9_check_pic "os9/fuzz/$seed" "$base.asm" &&
             os9_run "os9/fuzz/$seed" "$base.mod" /dev/null "$base.expected"; then
            ok
            continue
        fi
        cp "$base.plm" "$OUT/os9-fuzz-fail-$seed.plm"
        echo "  program kept as $OUT/os9-fuzz-fail-$seed.plm"
        break
    done
}

# The man pages in docs/man: each must format without groff warnings, and
# must mention every option its program's --help lists.
suite_man() {
    local p o warn missing
    for p in plmc09; do
        if [ ! -e "$ROOT/docs/man/$p.1" ]; then bad "man/$p" "no docs/man/$p.1"; continue; fi
        warn=$(groff -man -ww -z "$ROOT/docs/man/$p.1" 2>&1)
        [ -n "$warn" ] && { bad "man/$p" "groff warnings"; echo "$warn"; continue; }
        # each option, written \- in roff, as a whole word
        missing=$("$BUILD/$p" --help 2>&1 | python3 -I -c '
import re, sys
page = open(sys.argv[1]).read()
for o in re.findall(r"^ +(-[-a-z0-9]+)", sys.stdin.read(), re.M):
    roff = re.escape(o.replace("-", "\\-"))
    if not re.search(r"(^|[^-A-Za-z0-9\\])" + roff + r"($|[^-A-Za-z0-9\\])", page, re.M):
        print(o, end=" ")
' "$ROOT/docs/man/$p.1")
        [ -n "$missing" ] && { bad "man/$p" "options missing from the page:$missing"; continue; }
        ok
    done
}

# The run tests (and fuzz seeds) as FLEX commands: assembled with the FLEX
# hooks, converted to a .CMD file by srec2flex, and run by sim6809 --flex,
# which emulates the FLEX DOS entry points and protects FLEX's memory.
# Tests with PLMCARGS (fixed addresses, vectors, interrupts) are skipped.
flex_build() {     # $1 = source, $2 = base path; command in $2.cmd
    "$PLMC" -o "$2.asm" "$1" 2>"$2.plmc09.err" || { cat "$2.plmc09.err"; return 1; }
    lwasm -9 -f srec -I "$ROOT/runtime" -I "$ROOT/runtime/flex" \
        --list="$2.lst" -o "$2.s19" "$2.asm" 2>"$2.err" || { cat "$2.err"; return 1; }
    "$S2F" "$2.s19" "$2.cmd" 2>>"$2.err" || { cat "$2.err"; return 1; }
}

flex_run() {    # $1 = name, $2 = command, $3 = input, $4 = expected
    local out=${2%.cmd}.stdout
    "$SIM" --flex "$2" <"$3" >"$out" 2>"$out.err"
    echo "rc=$?" >>"$out"
    check_diff "$1" "$out" "$4"
}

suite_flex() {
    local f name base exp n=${1:-25} seed gen=$BUILD/exprgen
    for f in "$ROOT"/tests/run/*.plm; do
        [ -e "$f" ] || continue
        grep -q '^/\* PLMCARGS:' "$f" && continue
        name=flex/$(basename "$f" .plm)
        base=$OUT/flex-$(basename "$f" .plm)
        flex_build "$f" "$base" || { bad "$name" "build failed"; continue; }
        exp=$base.expected
        cat "${f%.plm}.out" >"$exp"
        echo "rc=$(cat "${f%.plm}.rc" 2>/dev/null || echo 0)" >>"$exp"
        flex_run "$name" "$base.cmd" "$( [ -e "${f%.plm}.in" ] && echo "${f%.plm}.in" || echo /dev/null)" "$exp" && ok
    done
    cc -std=c11 -O2 -Wall -Wextra -Werror -o "$gen" "$ROOT/tests/gen/exprgen.c" || { bad flex/fuzz "generator build"; return; }
    for seed in $(seq 2001 $((2000 + n))); do
        base=$OUT/flex-fuzz
        "$gen" "$seed" "$base.plm" "$base.expected"
        echo "rc=0" >>"$base.expected"
        if flex_build "$base.plm" "$base" && flex_run "flex/fuzz/$seed" "$base.cmd" /dev/null "$base.expected"; then
            ok
            continue
        fi
        cp "$base.plm" "$OUT/flex-fuzz-fail-$seed.plm"
        echo "  program kept as $OUT/flex-fuzz-fail-$seed.plm"
        break
    done
}

# The run tests with the hooks for Wichit Sirichote's 6809 Microprocessor
# Kit, in sim6809 with an MC6850 ACIA at $A000 (--acia) and SWI executed
# (--swi), and tests/kswichit/fakemon.asm standing in for the kit's
# monitor (loaded last, so its reset entry wins).  CR LF output is
# compared as LF.
suite_kswichit() {
    local mon=$OUT/kswichit-fakemon.s19 f name base exp
    if ! lwasm -9 -f srec -o "$mon" "$ROOT/tests/kswichit/fakemon.asm" 2>"$mon.err"; then
        bad kswichit/fakemon "lwasm failed"; cat "$mon.err"; return
    fi
    for f in "$ROOT"/tests/run/*.plm "$ROOT"/tests/kswichit/*.plm; do
        grep -q '^/\* PLMCARGS:' "$f" && continue
        name=kswichit/$(basename "$f" .plm)
        base=$OUT/kswichit-$(basename "$(dirname "$f")")-$(basename "$f" .plm)
        if ! "$PLMC" --org 0200H -o "$base.asm" "$f" 2>"$base.plmc09.err" ||
           ! lwasm -9 -f srec -I "$ROOT/runtime" -I "$ROOT/runtime/kswichit" \
                -o "$base.s19" "$base.asm" 2>"$base.err"; then
            bad "$name" "build failed"; cat "$base.plmc09.err" "$base.err" 2>/dev/null; continue
        fi
        cat "$base.s19" "$mon" >"$base.both.s19"
        "$SIM" --swi --acia 0xA000 --rom 0xC000 "$base.both.s19" \
            <"$( [ -e "${f%.plm}.in" ] && echo "${f%.plm}.in" || echo /dev/null)" \
            2>"$base.sim.err" | tr -d '\r' >"$base.stdout"
        echo "rc=${PIPESTATUS[0]}" >>"$base.stdout"
        exp=$base.expected
        cat "${f%.plm}.out" >"$exp"
        echo "rc=$(cat "${f%.plm}.rc" 2>/dev/null || echo 0)" >>"$exp"
        check_diff "$name" "$base.stdout" "$exp" && ok
    done
}

# The run tests on Grant Searle's 6809 SBC, simulated with sim6809's ACIA at
# $A000 (--acia, --stop-at-end), each program twice:
#   - under Jeff Tranter's combined ROM ($SEARLE_ROM, combined.s19): typed
#     in with ASSIST09's L command and run with C 1000; the output is what
#     follows the C 1000 line, up to ASSIST09's register display, whose B
#     (the exit status) is compared with .rc;
#   - under Grant Searle's BASIC ROM ($SEARLE_BASIC, ExBasROM.hex), which
#     can't load machine code itself: the program is loaded with the ROM,
#     and CLEAR 200,&HFFF and EXEC &H1000 run it; the output is what
#     follows the EXEC line, up to BASIC's OK (no exit status).
# A program still waiting for input at the end of its .in file has no
# register display or OK.  With a .vectors file, the interrupt vectors
# (ASSIST09's table at $70C2, BASIC's RAM JMPs at $00A4-$00AC) are dumped
# before and after the run, and must be the same.
suite_searle6809() {
    local rom=${SEARLE_ROM:-$HOME/coco/searle6809/combined.s19}
    local basic=${SEARLE_BASIC:-$HOME/coco/searle6809/ExBasROM.hex} f t name base exp vec
    local peek='?PEEK(&HA4);PEEK(&HA5);PEEK(&HA6);PEEK(&HA7);PEEK(&HA8);PEEK(&HA9);PEEK(&HAA);PEEK(&HAB);PEEK(&HAC)'
    [ -r "$rom" ] || [ -r "$basic" ] ||
        { echo "searle6809: no ROM at $rom or $basic (set SEARLE_ROM / SEARLE_BASIC; skipped)"; exit 0; }
    for f in "$ROOT"/tests/run/*.plm "$ROOT"/tests/searle6809/*.plm; do
        [ -e "$f" ] || continue
        grep -q '^/\* PLMCARGS:' "$f" && continue
        base=$OUT/searle6809-$(basename "$(dirname "$f")")-$(basename "$f" .plm)
        if ! "$PLMC" --org 1000H -o "$base.asm" "$f" 2>"$base.plmc09.err" ||
           ! lwasm -9 -f srec -I "$ROOT/runtime" -I "$ROOT/runtime/searle6809" \
                -o "$base.s19" "$base.asm" 2>"$base.err"; then
            bad "searle6809/$(basename "$f" .plm)" "build failed"; cat "$base.plmc09.err" "$base.err" 2>/dev/null; continue
        fi
        vec=
        [ -e "${f%.plm}.vectors" ] && vec=1
        for t in assist09 basic; do
            name=searle6809/$t/$(basename "$f" .plm)
            if [ $t = assist09 ]; then
                [ -r "$rom" ] || continue
                { [ -n "$vec" ] && printf 'D 70C2 70D3\r'
                  printf 'L\r'; grep '^S[19]' "$base.s19" | tr -d '\r' | tr '\n' '\r'; printf 'C 1000\r'
                  [ -n "$vec" ] && printf 'D 70C2 70D3\r'
                  [ -e "${f%.plm}.in" ] && cat "${f%.plm}.in"; } >"$base.$t.feed"
                cp "$rom" "$base.$t.image"
            else
                [ -r "$basic" ] || continue
                { [ -n "$vec" ] && printf '%s\r' "$peek"
                  printf 'CLEAR 200,&HFFF\rEXEC &H1000\r'
                  [ -n "$vec" ] && printf '%s\r' "$peek"
                  [ -e "${f%.plm}.in" ] && cat "${f%.plm}.in"; } >"$base.$t.feed"
                { grep '^S1' "$base.s19"; cat "$basic"; } >"$base.$t.image"
            fi
            "$SIM" --acia 0xA000 --stop-at-end --swi --io 0x9000 --rom 0xC000 --reset "$base.$t.image" <"$base.$t.feed" \
                >"$base.$t.console" 2>"$base.$t.sim.err"
            python3 -I - "$t" "$base.$t.console" "$base.$t.stdout" "$vec" <<'PY'
import re, sys
kind, text = sys.argv[1], open(sys.argv[2], 'rb').read().decode('latin-1')
vectors = ''
if sys.argv[4]:                         # the two vector dumps must match
    dumps = [l.rstrip() for l in text.replace('\r', '').split('\n')
             if re.match(r'70[CD]0 | \d+  \d+  \d+  \d+ ', l)]
    half = len(dumps) // 2
    vectors = ('vectors restored\n' if half and dumps[:half] == dumps[half:]
               else 'vectors changed: %r\n' % dumps)
text = text.replace('\0', '').replace('\r', '')
rc = ''
if kind == 'assist09':
    out = text.split('>C 1000\n', 1)[1] if '>C 1000\n' in text else ''
    m = re.search(r'PC-[0-9A-F]{4} A-.. B-(..)', out)
    if m:
        rc = 'rc=%d\n' % int(m.group(1), 16)
        out = out[:m.start()]
else:
    out = text.split('EXEC &H1000\n', 1)[1] if 'EXEC &H1000\n' in text else ''
    if 'OK\n' in out:                   # BASIC's prompt after the program
        out = out[:out.index('OK\n')]
        rc = 'ended\n'
open(sys.argv[3], 'w').write(out + rc + vectors)
PY
            exp=$base.$t.expected
            cat "${f%.plm}.out" >"$exp"
            if [ -e "${f%.plm}.in" ] && ! grep -q '^rc=\|^ended$' "$base.$t.stdout"; then
                :       # still waiting for input
            elif [ $t = assist09 ]; then
                echo "rc=$(cat "${f%.plm}.rc" 2>/dev/null || echo 0)" >>"$exp"
            else
                echo "ended" >>"$exp"
            fi
            [ -n "$vec" ] && echo "vectors restored" >>"$exp"
            check_diff "$name" "$base.$t.stdout" "$exp" && ok
        done
    done
}

# The run tests on a Simon6809 board, simulated: sim6809 runs the board's
# own monitor ROM ($SIMON_ROM, simon09.rom.s19 from the board's repository)
# with an FT245RL console at $D000 (--ft245) and SWI executed (--swi).
# Each program is typed into the monitor as S1/S9 records, started with
# G400, and given its .in file; its output is what the console shows
# between the G400 line and the monitor's register display, whose B (the
# exit status) is compared with .rc.  A program still waiting for input at
# the end of its .in file has no register display.
suite_simon6809() {
    local rom=${SIMON_ROM:-$HOME/coco/simon6809/simon09.rom.s19} f name base exp
    [ -r "$rom" ] || { echo "simon6809: no monitor ROM at $rom (set SIMON_ROM; skipped)"; exit 0; }
    for f in "$ROOT"/tests/run/*.plm "$ROOT"/tests/simon6809/*.plm; do
        grep -q '^/\* PLMCARGS:' "$f" && continue
        name=simon6809/$(basename "$f" .plm)
        base=$OUT/simon6809-$(basename "$(dirname "$f")")-$(basename "$f" .plm)
        if ! "$PLMC" --org 0400H -o "$base.asm" "$f" 2>"$base.plmc09.err" ||
           ! lwasm -9 -f srec -I "$ROOT/runtime" -I "$ROOT/runtime/simon6809" \
                -o "$base.s19" "$base.asm" 2>"$base.err"; then
            bad "$name" "build failed"; cat "$base.plmc09.err" "$base.err" 2>/dev/null; continue
        fi
        { grep '^S[19]' "$base.s19" | tr -d '\r' | tr '\n' '\r'
          printf 'G400\r'
          [ -e "${f%.plm}.in" ] && cat "${f%.plm}.in"; } >"$base.feed"
        "$SIM" --swi --io 0xD800 --ft245 0xD000 --rom 0xE000 --entry 0xE000 "$rom" <"$base.feed" >"$base.console" 2>"$base.sim.err"
        echo "sim rc=$?" >>"$base.sim.err"
        python3 -I - "$base.console" "$base.stdout" <<'PY'
import re, sys
text = open(sys.argv[1], 'rb').read().decode('latin-1').replace('\r', '')
out = text.split('.G400\n', 1)[1] if '.G400\n' in text else ''
m = re.search(r'EFHINZVC A=.. B=(..)', out)
rc = ''
if m:
    rc = 'rc=%d\n' % int(m.group(1), 16)
    out = out[:m.start()]
open(sys.argv[2], 'w').write(out + rc)
PY
        exp=$base.expected
        cat "${f%.plm}.out" >"$exp"
        if [ -e "${f%.plm}.in" ] && ! grep -q '^rc=' "$base.stdout"; then
            :       # still waiting for input: no exit status to compare
        else
            echo "rc=$(cat "${f%.plm}.rc" 2>/dev/null || echo 0)" >>"$exp"
        fi
        check_diff "$name" "$base.stdout" "$exp" && ok
    done
}

# The run tests as commands on real FLEX: Compusense FLEX for the Dragon 64
# ($FLEX_DISK), booted from DragonDOS under XRoar.  The programs are put on
# a copy of the disk with tools/flexdisk.py, and the STARTUP file EXECs a
# command file that runs each one as "P,Tnn" (output to the printer, which
# XRoar appends to a file), after "P,MARK" (a separator line), then DONE
# (tests/flex/done.asm at $C600, where XRoar traps and quits).  The copy's
# boot image (the FLEX that DragonDOS loads, at track 1 sector 1) is
# patched not to ask for the date: XRoar's -type only reaches BASIC, not
# FLEX's keyboard driver.  Tests with PLMCARGS or an input file are skipped
# (FLEX's I command resets P's printer output), and FLEX has no exit status.
suite_dragonflex() {
    local disk=${FLEX_DISK:-$HOME/coco/flex/FLEX_1.3.2.VDK}
    local img=$OUT/dragonflex.vdk lp=$OUT/dragonflex.lp list=$OUT/dragonflex.exec
    local fd=(python3 -I "$ROOT/tools/flexdisk.py" "$img") f name base n=0 names=()
    command -v xroar >/dev/null || { echo "dragonflex: xroar not found (skipped)"; exit 0; }
    [ -r "$disk" ] || { echo "dragonflex: no Dragon FLEX disk image at $disk (set FLEX_DISK; skipped)"; exit 0; }
    cp "$disk" "$img"
    # FLEX's cold start calls its date prompt at $CA02 (JSR $CAAC): skip it
    if ! "${fd[@]}" patch @1/1 CA02 BDCAAC 121212; then
        bad dragonflex "this FLEX boot image can't be patched (Compusense FLEX 1.2/1.3 expected)"; return
    fi
    for prog in done mark; do
        if ! lwasm -9 -f srec -o "$OUT/dragonflex-$prog.s19" "$ROOT/tests/flex/$prog.asm" 2>"$OUT/dragonflex-$prog.err" ||
           ! "$S2F" "$OUT/dragonflex-$prog.s19" "$OUT/dragonflex-$prog.cmd" ||
           ! "${fd[@]}" put "$OUT/dragonflex-$prog.cmd" "${prog^^}.CMD"; then
            bad dragonflex "cannot build tests/flex/$prog.asm"; return
        fi
    done
    : >"$list"
    for f in "$ROOT"/tests/run/*.plm; do
        grep -q '^/\* PLMCARGS:' "$f" && continue
        [ -e "${f%.plm}.in" ] && continue
        name=$(basename "$f" .plm)
        base=$OUT/dragonflex-$name
        n=$((n + 1))
        flex_build "$f" "$base" || { bad "dragonflex/$name" "build failed"; continue; }
        "${fd[@]}" put "$base.cmd" "$(printf 'T%02d.CMD' $n)" || { bad "dragonflex/$name" "no room on the disk"; continue; }
        printf 'P,MARK\nP,T%02d\n' $n >>"$list"
        names+=("$name")
    done
    printf 'DONE\n' >>"$list"
    printf 'EXEC TESTS\n' >"$OUT/dragonflex.startup"
    "${fd[@]}" puttext "$list" TESTS.TXT && "${fd[@]}" puttext "$OUT/dragonflex.startup" STARTUP.TXT ||
        { bad dragonflex "cannot write the command files"; return; }

    # RETURN dismisses the Dragon 64's PRESS ANY KEY; -timeout (emulated
    # seconds) only guards against a hang
    rm -f "$lp"
    timeout 900 xroar -q -machine dragon64 -ui null -ao null -no-ratelimit \
        -load-fd0 "$img" -type '\rBOOT\r' -lp-file "$lp" \
        -trap pc=0xC600 -trap-timeout 1 -timeout $((60 + 30 * n)) >/dev/null 2>&1
    # the printer output, split at the MARK lines; NUL (TTYSET's padding)
    # and LF dropped, CR made a newline
    python3 -I - "$lp" "$OUT/dragonflex-" "${names[@]}" <<'PY'
import sys
data = open(sys.argv[1], 'rb').read() if __import__('os').path.exists(sys.argv[1]) else b''
text = data.replace(b'\0', b'').replace(b'\n', b'').replace(b'\r', b'\n').decode('latin-1')
parts = text.split('=== plm09 ===\n')[1:]
for i, name in enumerate(sys.argv[3:]):
    with open(sys.argv[2] + name + '.out', 'w') as f:
        f.write(parts[i] if i < len(parts) else '')
PY
    for name in "${names[@]}"; do
        check_diff "dragonflex/$name" "$OUT/dragonflex-$name.out" "$ROOT/tests/run/$name.out" && ok
    done
}

# The run tests as OS-9 modules on real NitrOS-9: all of them are put in
# CMDS on a copy of a bootable NitrOS-9 Level 2 disk ($NITROS9_DISK), whose
# startup script runs each one with output redirected to a file; XRoar boots
# it on an emulated CoCo 3 ($COCO3_ROM is the Super Extended BASIC ROM), and
# the output files are copied back off the disk and compared with .out.
# Exit statuses are not visible this way and are not checked.  Skipped when
# xroar, toolshed's os9 tool, the disk image or the ROM are missing.
suite_nitros9() {
    local disk=${NITROS9_DISK:-$HOME/coco/nitros9.os9}
    local rom=${COCO3_ROM:-/usr/share/mame/roms/coco3.rom}
    local img=$OUT/nitros9.os9 script=$OUT/nitros9-startup f name base lname n=0
    for t in xroar os9; do
        command -v $t >/dev/null || { echo "nitros9: $t not found (skipped)"; exit 0; }
    done
    [ -r "$disk" ] || { echo "nitros9: no NitrOS-9 disk image at $disk (set NITROS9_DISK; skipped)"; exit 0; }
    [ -r "$rom" ] || { echo "nitros9: no CoCo 3 ROM at $rom (set COCO3_ROM; skipped)"; exit 0; }

    cp "$disk" "$img"
    # Images are often stored truncated after the last used sector, and XRoar
    # then sees fewer cylinders than the file system has (sectors written
    # beyond the end are lost).  Pad to DD.TOT (LSN0 bytes 0-2) sectors.
    local want
    want=$(od -An -tu1 -N3 "$img" | awk '{ print ($1 * 65536 + $2 * 256 + $3) * 256 }')
    [ "$want" -gt "$(stat -c %s "$img")" ] && truncate -s "$want" "$img"
    : >"$OUT/nitros9-empty"
    os9 copy -r "$OUT/nitros9-empty" "$img,empty.in" >/dev/null
    # -x: keep going when a command fails (exit.plm exits with status 42)
    printf -- '-x\r' >"$script"
    for f in "$ROOT"/tests/run/*.plm; do
        grep -q '^/\* PLMCARGS:' "$f" && continue
        grep -q '^/\* NOT-OS9:' "$f" && continue
        name=$(basename "$f" .plm)
        # module and file both named t<name>: a module named after an
        # existing command (ECHO) would run that command instead
        lname=t$name
        base=$OUT/nitros9-$name
        os9_build "$f" "$base" "$lname" || { bad "nitros9/$name" "build failed"; continue; }
        os9 copy -r "$base.mod" "$img,CMDS/$lname" >/dev/null &&
            os9 attr -e -pe "$img,CMDS/$lname" >/dev/null || { bad "nitros9/$name" "os9 copy failed"; continue; }
        if [ -e "${f%.plm}.in" ]; then
            os9 copy -r -l "${f%.plm}.in" "$img,$name.in" >/dev/null
            printf '%s </dd/%s.in >/dd/%s.out\r' "$lname" "$name" "$name" >>"$script"
        else
            printf '%s </dd/empty.in >/dd/%s.out\r' "$lname" "$name" >>"$script"
        fi
        n=$((n + 1))
    done
    # last: tdone reads $FF6A, which XRoar traps on to quit
    if ! lwasm -9 -f os9 -o "$OUT/nitros9-done.mod" "$ROOT/tests/nitros9/done.asm" 2>"$OUT/nitros9-done.err" ||
       ! os9 copy -r "$OUT/nitros9-done.mod" "$img,CMDS/tdone" >/dev/null ||
       ! os9 attr -e -pe "$img,CMDS/tdone" >/dev/null; then
        bad nitros9 "cannot build tests/nitros9/done.asm"; return
    fi
    printf 'echo done >/dd/done.txt\rtdone\r' >>"$script"
    os9 copy -r -l "$script" "$img,startup" >/dev/null

    # -timeout (emulated seconds, about 20x real time here) only guards
    # against a hang; normally the trap on tdone's read ends the run
    timeout 900 xroar -q -machine coco3 -extbas "$rom" -ui null -ao null -no-ratelimit \
        -load-fd0 "$img" -type 'DOS\r' -trap read=0xFF6A -trap-timeout 1 \
        -timeout $((600 + 150 * n)) >/dev/null 2>&1
    if ! os9 dir "$img" 2>/dev/null | grep -qw done.txt; then
        bad nitros9 "startup script did not finish (see $img)"; return
    fi
    for f in "$ROOT"/tests/run/*.plm; do
        grep -q '^/\* PLMCARGS:' "$f" && continue
        grep -q '^/\* NOT-OS9:' "$f" && continue
        name=$(basename "$f" .plm)
        base=$OUT/nitros9-$name
        rm -f "$base.out"
        os9 copy -l "$img,$name.out" "$base.out" >/dev/null 2>&1 || : >"$base.out"
        check_diff "nitros9/$name" "$base.out" "${f%.plm}.out" && ok
    done
}

suite_fuzz() {
    local n=${1:-200} gen=$BUILD/exprgen seed act
    if [ ! -e "$ROOT/tests/gen/exprgen.c" ]; then
        echo "fuzz: no generator yet (skipped)"; exit 0
    fi
    cc -std=c11 -O2 -Wall -Wextra -Werror -o "$gen" "$ROOT/tests/gen/exprgen.c" || { bad fuzz "generator build"; return; }
    for seed in $(seq 1 "$n"); do
        "$gen" "$seed" "$OUT/fuzz.plm" "$OUT/fuzz.out"
        act=$OUT/fuzz.stdout
        echo "rc=0" >>"$OUT/fuzz.out"
        if ! build_and_run "$OUT/fuzz.plm" "$act"; then
            bad "fuzz/$seed" "build failed"
        elif check_diff "fuzz/$seed" "$act" "$OUT/fuzz.out"; then
            ok
            continue
        fi
        cp "$OUT/fuzz.plm" "$OUT/fuzz-fail-$seed.plm"
        echo "  program kept as $OUT/fuzz-fail-$seed.plm"
        break
    done
}

case ${1:-} in
    rt)    suite_rt ;;
    lex)   suite_golden lex --tokens tok ;;
    parse) suite_golden parse --ast ast ;;
    err)   suite_err ;;
    run)   suite_run ;;
    obj)   suite_obj ;;
    fuzz)  suite_fuzz "${2:-200}" ;;
    coco)  suite_coco ;;
    os9)   suite_os9 "${2:-25}" ;;
    nitros9) suite_nitros9 ;;
    flex)  suite_flex "${2:-25}" ;;
    man)   suite_man ;;
    dragonflex) suite_dragonflex ;;
    simon6809) suite_simon6809 ;;
    kswichit) suite_kswichit ;;
    searle6809) suite_searle6809 ;;
    xroar) suite_xroar ;;
    one)
        act=$OUT/one.stdout
        build_and_run "$2" "$act" /dev/stdin || exit 1
        cat "$act"; exit 0 ;;
    *) echo "usage: $0 rt|man|lex|parse|err|run|coco|xroar|os9 [N]|nitros9|fuzz [N]|one FILE" >&2; exit 2 ;;
esac

if [ $((pass + fail)) -eq 0 ] && [ "$1" != fuzz ]; then
    echo "$1: no tests"
else
    echo "$1: $pass passed, $fail failed"
fi
[ "$fail" -eq 0 ]
