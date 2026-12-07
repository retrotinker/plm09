VERSION := 0.7.0

# CFLAGS and LDFLAGS may be replaced (rpmbuild sets its own); the language
# and warning flags are always used, and WERROR= turns off -Werror
CC      ?= gcc
CFLAGS  ?= -O2 -g
WERROR  ?= -Werror
ALL_CFLAGS = -std=c11 -Wall -Wextra $(WERROR) $(CPPFLAGS) $(CFLAGS) -DPLM09_VERSION='"$(VERSION)"'
BUILD   := build

PLMC_SRCS := $(wildcard src/*.c)
PLMC_OBJS := $(PLMC_SRCS:src/%.c=$(BUILD)/src/%.o)

PLMC := $(BUILD)/plmc09

# the tests run programs in sim6809 (mc6809-tools',
# https://github.com/retrotinker/mc6809-tools)
SIM6809   ?= sim6809
# the runtime libraries are built, and programs assembled and linked, with
# mc6809-tools (https://github.com/retrotinker/mc6809-tools; part of bcc09
# until its 2.0.0)
AS09      ?= as09
AR09      ?= ar09
LD09      ?= ld09
OBJCOPY09 ?= objcopy09
export SIM6809 AS09 LD09 OBJCOPY09

PREFIX ?= /usr/local
BINDIR ?= $(PREFIX)/bin
MANDIR ?= $(PREFIX)/share/man
DATADIR ?= $(PREFIX)/share
RUNTIME_DIRS := $(sort $(dir $(wildcard runtime/*/hooks.s)))

# the runtime for ld09, built in place so that -L runtime -L runtime/TARGET
# finds it in the source tree as in the installed one: crtplm.o (the
# start-up code, ld09 -Cplm; crtplmos9.o for OS-9 modules, -Cplmos9),
# libplm.a (one module per routine, so ld09 links only those a program
# uses) and each target's libhooks.a
RT_MODULES := mul16 div16 copy time parity
RT_LIB_OBJS := $(RT_MODULES:%=runtime/%.o)
HOOK_LIBS := $(patsubst %/hooks.s,%/libhooks.a,$(wildcard runtime/*/hooks.s))
RUNTIME_LIBS := runtime/crtplm.o runtime/crtplmos9.o runtime/libplm.a $(HOOK_LIBS)
MANPAGES := docs/man/plmc09.1

N ?= 200
OS9N ?= 25
FLEXN ?= 25

.PHONY: all runtime install rpm srpm docs test man-test rt-test lex-test parse-test err-test run-test obj-test coco-test xroar-test os9-test nitros9-test flex-test dragonflex-test simon6809-test kswichit-test searle6809-test fuzz-test run clean

all: $(PLMC) runtime

runtime: $(RUNTIME_LIBS)

runtime/crtplm.o: runtime/crt0.s
	$(AS09) -o $@ $<

runtime/crtplmos9.o: runtime/crt0os9.s
	$(AS09) -o $@ $<

runtime/%.o: runtime/%.s
	$(AS09) -o $@ $<

runtime/libplm.a: $(RT_LIB_OBJS)
	rm -f $@
	$(AR09) rc $@ $^

runtime/%/libhooks.a: runtime/%/hooks.o
	rm -f $@
	$(AR09) rc $@ $^

.SECONDARY: $(HOOK_LIBS:libhooks.a=hooks.o)

$(PLMC): $(PLMC_OBJS)
	$(CC) $(ALL_CFLAGS) $(LDFLAGS) -o $@ $^

$(BUILD)/src/%.o: src/%.c | $(BUILD)/src
	$(CC) $(ALL_CFLAGS) -MMD -MP -c -o $@ $<

$(BUILD)/src:
	mkdir -p $@

-include $(PLMC_OBJS:.o=.d)

# plmc09 prints VERSION (--version), so it is rebuilt when it changes
$(BUILD)/src/main.o: Makefile

# install plmc09 in BINDIR (default $(PREFIX)/bin, PREFIX default
# /usr/local), its man page in MANDIR/man1 (default
# $(PREFIX)/share/man) and the runtime in DATADIR/plm09/runtime (default
# $(PREFIX)/share); DESTDIR prefixes them all for staged installs
install: all
	install -d $(DESTDIR)$(BINDIR) $(DESTDIR)$(MANDIR)/man1
	install -m 755 $(PLMC) $(DESTDIR)$(BINDIR)
	install -m 644 $(MANPAGES) $(DESTDIR)$(MANDIR)/man1
	install -d $(DESTDIR)$(DATADIR)/plm09/runtime
	install -m 644 runtime/*.ld runtime/*.s runtime/crtplm.o runtime/crtplmos9.o \
		runtime/libplm.a $(DESTDIR)$(DATADIR)/plm09/runtime
	for d in $(RUNTIME_DIRS); do \
		install -d $(DESTDIR)$(DATADIR)/plm09/$$d && \
		install -m 644 $$(ls $$d*.s $$d*.a 2>/dev/null) \
			$(DESTDIR)$(DATADIR)/plm09/$$d || exit 1; \
	done

# Fedora RPMs, in build/rpm.  The tarball is the release tag v$(VERSION),
# the same files as the GitHub archive the spec's Source0 names, or HEAD
# while VERSION isn't tagged yet; the spec itself comes from the work tree.
RPMTOP := $(abspath $(BUILD)/rpm)
TARBALL := $(RPMTOP)/SOURCES/plm09-$(VERSION).tar.gz
RPMTREE = $(shell git rev-parse -q --verify refs/tags/v$(VERSION) >/dev/null && echo v$(VERSION) || echo HEAD)

$(TARBALL): .FORCE
	mkdir -p $(RPMTOP)/SOURCES
	@echo "plm09-$(VERSION).tar.gz from $(RPMTREE)"
	git archive --format=tar.gz --prefix=plm09-$(VERSION)/ -o $@ $(RPMTREE)

# the patch plm09.spec applies: the documentation's runtime paths changed to
# the directory the spec installs it in (make install DATADIR=%{_datadir})
RPM_DATADIR := $(shell rpm --eval '%{_datadir}' 2>/dev/null)
RPMDOCS := README.md docs/plmc09.md docs/man/plmc09.1
DOCPATCH := $(RPMTOP)/SOURCES/plm09-$(VERSION)-datadir.patch

$(DOCPATCH): $(TARBALL)
	rm -rf $(RPMTOP)/docpatch && mkdir -p $(RPMTOP)/docpatch/a $(RPMTOP)/docpatch/b
	tar -xzf $(TARBALL) -C $(RPMTOP)/docpatch/a --strip-components=1
	tar -xzf $(TARBALL) -C $(RPMTOP)/docpatch/b --strip-components=1
	cd $(RPMTOP)/docpatch/b && python3 -I tools/rpmdocs.py $(RPM_DATADIR) $(RPMDOCS)
	cd $(RPMTOP)/docpatch && { diff -ruN a b > $@; [ $$? -eq 1 ]; }
	rm -rf $(RPMTOP)/docpatch

rpm: $(TARBALL) $(DOCPATCH)
	rm -rf $(RPMTOP)/RPMS $(RPMTOP)/SRPMS
	rpmbuild -ba --define "_topdir $(RPMTOP)" plm09.spec

srpm: $(TARBALL) $(DOCPATCH)
	rpmbuild -bs --define "_topdir $(RPMTOP)" plm09.spec

.FORCE:

test: rt-test man-test lex-test parse-test err-test run-test obj-test coco-test xroar-test os9-test nitros9-test flex-test dragonflex-test simon6809-test kswichit-test searle6809-test fuzz-test

rt-test man-test lex-test parse-test err-test run-test obj-test coco-test xroar-test: all
	tests/run_tests.sh $(@:-test=)

fuzz-test: all
	tests/run_tests.sh fuzz $(N)

os9-test: all
	tests/run_tests.sh os9 $(OS9N)

nitros9-test: all
	tests/run_tests.sh nitros9

flex-test: all
	tests/run_tests.sh flex $(FLEXN)

dragonflex-test: all
	tests/run_tests.sh dragonflex

simon6809-test kswichit-test searle6809-test: all
	tests/run_tests.sh $(@:-test=)

run: all
	@test -n "$(F)" || { echo "usage: make run F=file.plm" >&2; exit 2; }
	tests/run_tests.sh one $(F)

# PDF manuals.  docs/tex supplies a stand-in for footnotehyper.sty, which
# pandoc's LaTeX template needs but this TeX installation lacks.
DOCS := docs/plmc09.pdf

docs: $(DOCS)

docs/%.pdf: docs/%.md docs/tex/footnotehyper.sty
	cd docs && TEXINPUTS=./tex//: pandoc $*.md -o $*.pdf --pdf-engine=xelatex

clean:
	rm -rf $(BUILD)
	rm -f runtime/*.o runtime/*.a runtime/*/*.o runtime/*/*.a
