; plm09 start-up code (as09; built as crtplm.o, which ld09 -Cplm links
; first).  The hooks must define RT_STACKTOP and PLM_EXIT.
; RT_STACKTOP = 0 means "keep running on the caller's stack" (for example
; BASIC's, so PLM_EXIT can return with LDS RT_ENTRYS / RTS).
	.TEXT
	ENTRY	RT_START
	EXPORT	RT_START,RT_ENTRYS
	IMPORT	PLM_MAIN,PLM_EXIT,RT_STACKTOP
RT_START	STS	RT_ENTRYS
	LDX	#RT_STACKTOP
	BEQ	RT_START1
	TFR	X,S
RT_START1	CLRA
	TFR	A,DP
	JSR	PLM_MAIN
	CLRB			; normal end of program: exit status 0
	JMP	PLM_EXIT

	.BSS
RT_ENTRYS	RMB	2		; S on entry to RT_START
