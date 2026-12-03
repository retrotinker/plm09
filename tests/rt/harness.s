; Check harness for the runtime tests (as09), linked with each test that
; doesn't use the start-up code.  Adapted from sim6809's lwasm harness.
;
; A test module exports MAIN, which runs with S=$8000 and finishes with
; JMP DONE: that exits with status = total number of failed checks.
;
; Check groups:  LDX #name / JSR TBEGIN ... checks ... JSR TEND
;   prints "OK name" if every check in the group passed, otherwise one
;   "FAIL name #nn ..." line per failed check (nn = check number, hex,
;   counting from 00 within the group).
	.TEXT
	ENTRY	H_START
	EXPORT	PUTS,PUTNL,PUTSP,PUTHEX,PUTHEX16
	EXPORT	TBEGIN,TEND,REPORT,CHKA,CHKD,DONE,T_NUM
	IMPORT	MAIN
IO_PUTCH	EQU	$FF00
IO_EXIT	EQU	$FF02

H_START	LDS	#$8000
	CLR	H_FAILS
	JMP	MAIN

; ---------------------------------------------------------------- output
; All output routines preserve every register except CC.

; print zero-terminated string at X
PUTS	PSHS	A,X
PUTS1	LDA	,X+
	BEQ	PUTS2
	STA	IO_PUTCH
	BRA	PUTS1
PUTS2	PULS	A,X,PC

PUTNL	PSHS	A
	LDA	#10
	STA	IO_PUTCH
	PULS	A,PC

PUTSP	PSHS	A
	LDA	#32
	STA	IO_PUTCH
	PULS	A,PC

; print A as two hex digits
PUTHEX	PSHS	A
	LSRA
	LSRA
	LSRA
	LSRA
	BSR	PUTNIB
	LDA	,S
	BSR	PUTNIB
	PULS	A,PC
PUTNIB	ANDA	#$0F
	ADDA	#'0
	CMPA	#'9
	BLS	PUTNIB1
	ADDA	#7
PUTNIB1	STA	IO_PUTCH
	RTS

; print D as four hex digits
PUTHEX16	PSHS	D
	BSR	PUTHEX
	TFR	B,A
	BSR	PUTHEX
	PULS	D,PC

; ---------------------------------------------------------------- groups

; begin a check group named by the string at X
TBEGIN	STX	T_NAME
	CLR	T_NUM
	CLR	T_BAD
	RTS

; end a check group: print OK if nothing failed
TEND	PSHS	X
	TST	T_BAD
	BNE	TEND1
	LDX	#S_OK
	JSR	PUTS
	LDX	T_NAME
	JSR	PUTS
	JSR	PUTNL
TEND1	PULS	X,PC

; count a failure of check T_NUM and print "FAIL name #nn" (no newline)
REPORT	PSHS	A,X
	INC	T_BAD
	INC	H_FAILS
	LDX	#S_FAIL
	JSR	PUTS
	LDX	T_NAME
	JSR	PUTS
	LDX	#S_NUM
	JSR	PUTS
	LDA	T_NUM
	JSR	PUTHEX
	PULS	A,X,PC

; compare A with the inline byte after the JSR; preserves all but CC
CHKA	PSHS	X
	LDX	2,S		; return address -> expected byte
	LEAX	1,X
	STX	2,S		; (STX sets flags, so compare after)
	CMPA	-1,X
	BEQ	CHKA1
	JSR	REPORT
	LDX	#S_GOT
	JSR	PUTS
	JSR	PUTHEX
	JSR	PUTNL
CHKA1	INC	T_NUM
	PULS	X,PC

; compare D with the inline word after the JSR; preserves all but CC
CHKD	PSHS	X
	LDX	2,S
	LEAX	2,X
	STX	2,S
	CMPD	-2,X
	BEQ	CHKD1
	JSR	REPORT
	LDX	#S_GOT
	JSR	PUTS
	JSR	PUTHEX16
	JSR	PUTNL
CHKD1	INC	T_NUM
	PULS	X,PC

DONE	LDA	H_FAILS
	STA	IO_EXIT
	BRA	*

S_OK	FCC	"OK "
	FCB	0
S_FAIL	FCC	"FAIL "
	FCB	0
S_NUM	FCC	" #"
	FCB	0
S_GOT	FCC	" got "
	FCB	0
S_CC	FCC	" cc "
	FCB	0

	.DATA
H_FAILS	FCB	0		; failures in whole file
T_NAME	FDB	0		; current group name
T_NUM	FCB	0		; check number within group
T_BAD	FCB	0		; failures within group
