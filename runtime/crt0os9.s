; plm09 start-up code for OS-9 program modules (as09; built as
; crtplmos9.o, which ld09 -Cplmos9 links first).
;
; OS-9 enters with U = the data area, S = the top of the stack inside it,
; DP = the data area's page, and X/D describing the parameter string (not
; used).  Everything here is position-independent: the module may be
; loaded at any address.  plmc09 --os9 puts the program's variables, at
; fixed offsets from U, in the common block RT_DATA, which must therefore
; be at the start of the data area (ld09 -i links the data at 0): it is
; unless another module has data of its own, which this checks.
	.TEXT
	ENTRY	RT_START
	EXPORT	RT_START
	IMPORT	PLM_MAIN,PLM_EXIT
	.DATA
	IMPORT	RT_DATA		; (plmc09's output has it with the data)
	.TEXT
F$Exit	EQU	$06

RT_START	LDD	#RT_DATA	; its offset in the data area
	BEQ	RT_START1
	LDB	#255		; not 0: exit with status 255
	OS9	F$Exit
RT_START1	LBSR	PLM_MAIN
	CLRB			; normal end of program: exit status 0
	LBRA	PLM_EXIT
