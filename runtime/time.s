; RT_TIME: wait B * 100 microseconds (PL/M-80 TIME; B = 0 returns at once).
; The hooks give RT_TIMEK = (RT_CYCLES100 - 4) / 8, RT_CYCLES100 being the
; CPU (E) cycles in 100 microseconds: each pass of the outer loop takes
; 8 * RT_TIMEK + 8 cycles (LDX 3, LEAX 5, BNE 3, DECB 2, BNE 3), so
; RT_TIMEK comes nearest.  Interrupts, if enabled, make the wait longer.
; Changes B, X and CC.
	.TEXT
	EXPORT	RT_TIME
	IMPORT	RT_TIMEK
RT_TIME	TSTB
	BEQ	RT_TIME3
RT_TIME1	LDX	#RT_TIMEK
RT_TIME2	LEAX	-1,X
	BNE	RT_TIME2
	DECB
	BNE	RT_TIME1
RT_TIME3	RTS
