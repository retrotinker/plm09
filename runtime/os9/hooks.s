; plm09 hooks for OS-9 / NitrOS-9 (Level 1 and Level 2) program modules,
; for ld09: libhooks.a, linked with -Lruntime/os9 -lhooks.
;
; Build and run:
;     plmc09 --os9 -o prog.s prog.plm
;     as09 -o prog.o prog.s
;     ld09 -i -Lruntime -Lruntime/os9 -o prog.out -Cplmos9 prog.o -lhooks -lplm
;     objcopy09 -O os9 -n prog -v 1 -d 256 prog.out prog
;     (copy prog to CMDS on an OS-9 disk, or run it with sim6809 --os9 prog)
;
; Module code must be position-independent and reentrant: only relative
; branches and calls (BRA/LBRA/BSR/LBSR), and data only through U, which
; OS-9 points at the process's data area and which must be preserved.
; These hooks keep their buffers on the stack: the start of the data area
; belongs to the program's variables (see crt0os9.s).
;
; Hook ABI: see the plmc09 manual.  Arguments arrive as 16-bit words, the
; last one also in D; BYTE results in B, ADDRESS results in D.  In OS-9
; mode a hook may change any register except S and U.
;
; Standard input is path 0 and standard output path 1.  OS-9 ends lines
; with CR, so PUTCH sends LF (10) as CR; SCF terminals add the line feed.
; An I/O error other than end of file ends the program with the error
; code as its exit status, as most OS-9 utilities do.
	.TEXT
	EXPORT	RT_CYCLES100,RT_TIMEK
	EXPORT	PLM_EXIT,PLM_HALT
	EXPORT	PUTCH,GETCH,PUTDEC,EXIT
	IMPORT	RT_DIV16

; TIME waits in a loop timed for NitrOS-9's 1.79 MHz CoCo 3 and doesn't
; give up the CPU.
RT_CYCLES100	EQU	179
RT_TIMEK	EQU	(RT_CYCLES100-4)/8	; for RT_TIME

F$Exit	EQU	$06
I$Read	EQU	$89
I$Write	EQU	$8A
E$EOF	EQU	$D3

; end of program; exit status in B
PLM_EXIT	OS9	F$Exit

; HALT statement
PLM_HALT	CLRB
	OS9	F$Exit

; I/O error: exit with the OS-9 error code in B
RT_IOERR	OS9	F$Exit

; PUTCH: PROCEDURE (C) EXTERNAL; DECLARE C BYTE;
PUTCH	CMPB	#10
	BNE	PUTCH1
	LDB	#13
PUTCH1	PSHS	B		; the character, on the stack
	TFR	S,X
	LDY	#1
	LDA	#1		; standard output
	OS9	I$Write
	LEAS	1,S		; (C unchanged)
	BCS	RT_IOERR
	RTS

; GETCH: PROCEDURE BYTE EXTERNAL;   0 at end of input
GETCH	LEAS	-1,S		; room for the character
	TFR	S,X
	LDY	#1
	CLRA			; standard input
	OS9	I$Read
	BCS	GETCH1
	PULS	B
	CLRA
	RTS
GETCH1	LEAS	1,S
	CMPB	#E$EOF
	BNE	RT_IOERR
	CLRB
	CLRA
	RTS

; PUTDEC: PROCEDURE (N) EXTERNAL; DECLARE N ADDRESS;
; prints N in decimal and a CR, with a single I$Write, from a buffer on
; the stack (up to 5 digits and the CR)
PUTDEC	TFR	D,X		; X = N
	LEAS	-6,S		; the buffer: 0,S to 5,S
	LEAY	6,S		; Y = its end; digits are stored backwards
	LDA	#13
	STA	,-Y
	TFR	X,D
PUTDEC1	TFR	D,X
	LDD	#10
	LBSR	RT_DIV16	; D = quotient, X = remainder (Y, U preserved)
	EXG	D,X
	ADDB	#'0
	STB	,-Y
	TFR	X,D
	CMPX	#0
	BNE	PUTDEC1
	TFR	Y,X		; X = first character
	LEAY	6,S		; the buffer's end
	PSHS	X
	TFR	Y,D
	SUBD	,S++
	TFR	D,Y		; Y = length
	LDA	#1
	OS9	I$Write
	LEAS	6,S		; (C unchanged)
	BCS	RT_IOERR
	RTS

; EXIT: PROCEDURE (CODE) EXTERNAL; DECLARE CODE BYTE;
EXIT	OS9	F$Exit
