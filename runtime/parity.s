; RT_PARITY: B = 0FFH if B has an even number of 1 bits, else 0 (PL/M-80
; PARITY, as the 8080's P flag).  Changes A and CC.
	.TEXT
	EXPORT	RT_PARITY
RT_PARITY	CLRA
RT_PAR1	LSRB			; count the bits in A
	ADCA	#0
	TSTB
	BNE	RT_PAR1
	ANDA	#1		; 1 if odd
	DECA			; even: $FF, odd: 0
	TFR	A,B
	RTS
