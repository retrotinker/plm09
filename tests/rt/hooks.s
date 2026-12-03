; crtplm.o + the sim hooks (libhooks.a) used the way compiled code uses them (EXTERNAL ABI:
; arguments pushed as words, last one also in D, caller pops).
	.TEXT
	EXPORT	PLM_MAIN
	IMPORT	PUTCH,PUTDEC,GETCH,EXIT
PLM_MAIN	LDD	#'H
	PSHS	D
	JSR	PUTCH
	LEAS	2,S
	LDD	#'I
	PSHS	D
	JSR	PUTCH
	LEAS	2,S
	LDD	#1234
	PSHS	D
	JSR	PUTDEC
	LEAS	2,S
	JSR	GETCH		; stdin is empty: 0
	PSHS	D
	JSR	PUTDEC
	LEAS	2,S
	TFR	S,D		; stack is balanced at the top
	PSHS	D
	JSR	PUTDEC
	LEAS	2,S
	LDD	#7
	PSHS	D
	JSR	EXIT
	LEAS	2,S
	RTS
