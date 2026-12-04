; Last command of the nitros9 suite's startup script.  It reads $FF6A, an
; unused address in the CoCo 3 I/O page (which NitrOS-9 Level 2 maps into
; every process); XRoar traps on that read and quits, so the suite doesn't
; have to guess how long the programs take.  Made a module "tdone" by
; ld09 -i and objcopy09 -O os9 -n tdone -d 64.
	.TEXT
	ENTRY	START
START	LDA	>$FF6A
	CLRB
	OS9	$06		; F$Exit
	END
