Name:           plm09
Version:        0.7.1
Release:        1%{?dist}
Summary:        PL/M-80 compiler for the Motorola 6809

License:        MIT
URL:            https://github.com/retrotinker/plm09
Source0:        %{url}/archive/v%{version}/%{name}-%{version}.tar.gz
# made by make rpm with tools/rpmdocs.py: the documentation's runtime paths
# (-Lruntime ...) changed to %%{_datadir}/plm09/runtime, where this package
# installs the runtime, and the PDF manual's to plm09-doc's directory
Patch0:         %{name}-%{version}-datadir.patch

BuildRequires:  gcc
BuildRequires:  make
# to rebuild the PDF manuals from the patched Markdown: the TeX packages
# xelatex reads for them (found with xelatex -recorder; pandoc's template
# skips some, such as parskip, when they aren't installed)
BuildRequires:  pandoc-cli
BuildRequires:  texlive-xetex
BuildRequires:  texlive-latex
BuildRequires:  texlive-amsfonts
BuildRequires:  texlive-amsmath
BuildRequires:  texlive-bookmark
BuildRequires:  texlive-booktabs
BuildRequires:  texlive-etoolbox
BuildRequires:  texlive-fontspec
BuildRequires:  texlive-geometry
BuildRequires:  texlive-hyperref
BuildRequires:  texlive-iftex
BuildRequires:  texlive-lm
BuildRequires:  texlive-lm-math
BuildRequires:  texlive-microtype
BuildRequires:  texlive-tools
BuildRequires:  texlive-unicode-math
BuildRequires:  texlive-url
BuildRequires:  texlive-xcolor
BuildRequires:  texlive-xurl
# as09 and ar09, for the runtime libraries; ld09 and objcopy09 for %%check
# (mc6809-tools 1.0.0, the programs of bcc09 1.0.1: as09 reports an unknown
# operation, objcopy09 writes OS-9 editions)
BuildRequires:  mc6809-tools >= 1.0.0
# for %%check
BuildRequires:  sim6809 >= 1.1.0
BuildRequires:  python3
BuildRequires:  groff-base
# plmc09's output is assembled and linked with mc6809-tools' as09 and ld09,
# and written as S-records, CoCo, FLEX or OS-9 files by its objcopy09
Requires:       mc6809-tools >= 1.0.0
# runs programs built with the runtime/sim hooks (it was part of this
# package before 0.5.0)
Recommends:     sim6809
Recommends:     %{name}-doc = %{version}-%{release}

%description
plm09 is a compiler for PL/M-80, plmc09, that emits Motorola 6809 assembly
language for mc6809-tools' as09 and ld09, together with the startup code,
runtime libraries and hooks for several targets (the sim6809 simulator, the
Tandy Color Computer, OS-9 and NitrOS-9, FLEX 9 and small 6809 boards).

The sim6809 simulator and srec2flex, formerly part of plm09, are now the
separate sim6809 package.  The PDF manual is in plm09-doc.

%package doc
Summary:        The plmc09 manual, for the PL/M-80 compiler for the Motorola 6809
BuildArch:      noarch

%description doc
The plmc09 manual (PDF): building and installing plm09, the PL/M-80 it
compiles and its semantics, the diagnostics, the hooks and each target
(the sim6809 simulator, the Tandy Color Computer, OS-9 and NitrOS-9, FLEX
9 and small 6809 boards), modules and linking with mc6809-tools' ld09, the
generated code, and the tests.

%prep
%autosetup -p1
# the patch must name the directory %%install puts the runtime in
grep -q -- '%{_datadir}/plm09/runtime/sim' docs/man/plmc09.1

%build
%set_build_flags
%make_build WERROR=
# the PDF manuals, from the patched Markdown
make -B docs

%install
%make_install PREFIX=%{_prefix} BINDIR=%{_bindir} MANDIR=%{_mandir} DATADIR=%{_datadir} WERROR=

%check
# the suites that need nothing beyond mc6809-tools, sim6809, python3 and groff
make WERROR= rt-test man-test lex-test parse-test err-test run-test obj-test fuzz-test

%files
%license LICENSE
%doc README.md contrib
%{_bindir}/plmc09
%{_mandir}/man1/plmc09.1*
%{_datadir}/%{name}/

%files doc
%license LICENSE
%doc docs/plmc09.pdf

%changelog
* Tue Dec 08 2026 John W. Linville <linville@tuxdriver.com> - 0.7.1-1
- Update to 0.7.1: the same compiler and runtime as 0.7.0; the
  documentation, the man page and the test runner name mc6809-tools for
  as09, ar09, ld09, objcopy09 and sim6809 (part of mc6809-tools since its
  2.0.0), and the installed man page points to plm09-doc's PDF manual

* Mon Dec 07 2026 John W. Linville <linville@tuxdriver.com> - 0.7.0-4
- Requires and BuildRequires mc6809-tools >= 1.0.0 instead of bcc09: the
  assembler, librarian, linker and objcopy09 are a project of their own
  since bcc09 2.0.0 (the same programs as bcc09 1.0.1's)

* Fri Dec 04 2026 John W. Linville <linville@tuxdriver.com> - 0.7.0-3
- Requires and BuildRequires bcc09 >= 1.0.1: its as09 reports an
  unknown operation instead of taking it for a label, and its objcopy09
  gives OS-9 modules an edition byte (1)

* Fri Dec 04 2026 John W. Linville <linville@tuxdriver.com> - 0.7.0-2
- The PDF manual is in the new noarch subpackage plm09-doc, which plm09
  Recommends

* Fri Dec 04 2026 John W. Linville <linville@tuxdriver.com> - 0.7.0-1
- plmc09's output is now for bcc09's as09 and ld09, for every target
  including OS-9 modules, linked with the new runtime libraries
  (crtplm.o, crtplmos9.o, libplm.a and each target's libhooks.a) and
  written out by objcopy09; Requires bcc09 instead of lwtools
- Removed --org (ld09 -T), --obj (every output is an object), --name and
  --stack (objcopy09 -n and -d; OS-9 stacks stay 256 bytes)
- --vectors writes the whole vector table, placed by runtime/vectors.ld
- INITIAL AT a variable is written in place; INITIAL AT a number is
  stored at start-up; AT aliases may span several variables
- Fixed: DATA padding in OS-9 modules, variables AT a fixed address in
  OS-9 modules (now always extended)
- %%check no longer needs lwtools or srec2flex

* Thu Dec 03 2026 John W. Linville <linville@tuxdriver.com> - 0.6.0-1
- The compiler is now plmc09 (was plmc), with man page plmc09.1 and
  manual plmc09.pdf

* Tue Nov 10 2026 John W. Linville <linville@tuxdriver.com> - 0.5.1-1
- %%check also checks TIME's delay, with sim6809 1.1.0's cycle counter
- BuildRequires sim6809 >= 1.1.0

* Tue Nov 10 2026 John W. Linville <linville@tuxdriver.com> - 0.5.0-1
- sim6809 and srec2flex moved to their own project and package, sim6809
  (https://github.com/retrotinker/sim6809); %%check uses it
- The runtime tests are the rt suite (tests/rt)

* Mon Nov 09 2026 John W. Linville <linville@tuxdriver.com> - 0.4.6-1
- sim6809 --flex: the File Management System on host files

* Mon Nov 09 2026 John W. Linville <linville@tuxdriver.com> - 0.4.5-1
- sim6809 --flex: the command line in the line buffer (--param)

* Mon Nov 09 2026 John W. Linville <linville@tuxdriver.com> - 0.4.4-1
- sim6809 --os9: F$Mem, I$MakDir, I$ChgDir, and directories read with DIR.

* Mon Nov 09 2026 John W. Linville <linville@tuxdriver.com> - 0.4.3-1
- sim6809 --os9: I$Open, I$Create, I$Close, I$Seek, I$GetStt, I$SetStt and
  I$Delete on host files

* Wed Nov 04 2026 John W. Linville <linville@tuxdriver.com> - 0.4.2-1
- Test the CoCo --obj program as a .BIN under XRoar

* Wed Nov 04 2026 John W. Linville <linville@tuxdriver.com> - 0.4.1-1
- Add runtime/coco/plm09.link: link --obj programs for the CoCo at $0E00

* Wed Nov 04 2026 John W. Linville <linville@tuxdriver.com> - 0.4.0-1
- Add PUBLIC procedures and plmc --obj: modules assembled separately
  with lwasm -f obj and linked with lwlink (runtime/plm09.link)
- Run the obj test suite in %%check

* Wed Oct 28 2026 John W. Linville <linville@tuxdriver.com> - 0.3.3-1
- The contrib/ examples are included as documentation

* Wed Oct 28 2026 John W. Linville <linville@tuxdriver.com> - 0.3.2-2
- Include the contrib/ examples as documentation

* Wed Oct 28 2026 John W. Linville <linville@tuxdriver.com> - 0.3.2-1
- Add contrib/: example programs and a Makefile for an installed plm09

* Wed Oct 28 2026 John W. Linville <linville@tuxdriver.com> - 0.3.1-1
- Ignore compiler controls other than INCLUDE, with a warning

* Wed Oct 28 2026 John W. Linville <linville@tuxdriver.com> - 0.3.0-1
- Add the $INCLUDE compiler control and plmc's -I option

* Wed Oct 28 2026 John W. Linville <linville@tuxdriver.com> - 0.2.0-3
- Source0 is the GitHub release archive

* Tue Oct 27 2026 John W. Linville <linville@tuxdriver.com> - 0.2.0-2
- Add the URL of the GitHub repository

* Tue Oct 27 2026 John W. Linville <linville@tuxdriver.com> - 0.2.0-1
- Remove INPUT and OUTPUT: the 6809 has no I/O ports; use BYTE variables
  AT the device's address instead
- RT_PORTS is no longer defined by the hooks
* Mon Oct 26 2026 John W. Linville <linville@tuxdriver.com> - 0.1.0-2
- Patch the documentation's runtime paths to the installed directory
- Rebuild the PDF manuals from the patched Markdown
* Mon Oct 26 2026 John W. Linville <linville@tuxdriver.com> - 0.1.0-1
- First package
