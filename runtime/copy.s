; RT_COPY: copy D bytes (D > 0) from X to Y, upwards (X and Y end past
; the bytes).  Used by --os9 programs to load INITIAL values into the data
; area, and by MOVE.  Preserves U.
	.TEXT
	EXPORT	RT_COPY
RT_COPY	PSHS	D
RT_COPY1	LDA	,X+
	STA	,Y+
	LDD	,S
	SUBD	#1
	STD	,S
	BNE	RT_COPY1
	PULS	D,PC
