; Stand-in for the Color BASIC ROM so runtime/coco hooks can be tested in
; sim6809.  Only what the hooks use: the POLCAT/CHROUT vectors at $A000,
; CLS at $A928, the interrupt vectors, which jump through RAM at
; $0109-$0111, plus a fake EXEC caller that runs the program at PROG
; (ld09 -A PROG=0x3000, or 0x0E00) on a BASIC-like stack and checks that
; it comes back with S intact and BASIC's RAM interrupt vectors put back.
; Linked by ld09 with fakerom.ld, which places each part and writes
; S-records; load them AFTER the program, so this entry point wins.
	.TEXT
	ENTRY	FBASIC
	IMPORT	PROG		; where EXEC enters the program (ld09 -A)
SIM_IO	EQU	$FF00
BASIC_S	EQU	$2F00		; stack pointer at EXEC time

	LOC	1		; (fakerom.ld: at $A000)
	FDB	FPOLCAT		; [$A000] POLCAT
	FDB	FCHROUT		; [$A002] CHROUT

	.TEXT			; (at $A100)
; POLCAT: A = key or 0 with Z set.  End of input looks like "no key".
FPOLCAT	LDA	SIM_IO+1
	RTS
; CHROUT: print A unchanged (so CR stays CR).  Clobbers Y to catch hooks
; that rely on the ROM preserving it.
FCHROUT	STA	SIM_IO
	LDY	#$A5A5
	RTS

; EXEC: B (the hooks' exit status) becomes the simulator's exit status;
; 99 means the program came back with the wrong stack pointer.
; 98 means an interrupt vector in RAM wasn't put back.
FBASIC	LDS	#BASIC_S
	CLRA
	TFR	A,DP
	LDX	#$0109		; NMI, IRQ, FIRQ: JMP FRTI
FBASIC0	LDA	#$7E
	STA	,X+
	LDD	#FRTI
	STD	,X++
	CMPX	#$0112
	BNE	FBASIC0
	ANDCC	#$EF		; BASIC runs with IRQ enabled
	JSR	PROG
	CMPS	#BASIC_S
	BEQ	FBASIC1
	LDB	#99
	BRA	FBASIC3
FBASIC1	LDX	#$010A
FBASIC2	LDY	,X++
	CMPY	#FRTI
	BNE	FBASIC4
	LEAX	1,X
	CMPX	#$0113
	BNE	FBASIC2
FBASIC3	STB	SIM_IO+2
FBASIC5	BRA	FBASIC5
FBASIC4	LDB	#98
	BRA	FBASIC3
FRTI	RTI

	LOC	2		; (at $A928)
FCLS	LDA	#'[
	STA	SIM_IO
	LDA	#'C
	STA	SIM_IO
	LDA	#']
	STA	SIM_IO
	RTS

	LOC	15		; (at $FFF6) the ROM's vectors: through RAM
	FDB	$010F		; FIRQ
	FDB	$010C		; IRQ
	FDB	$0106		; SWI
	FDB	$0109		; NMI
	END
