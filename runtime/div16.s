; RT_DIV16: unsigned X / D.  Returns quotient in D, remainder in X.
;   Division by zero gives quotient $FFFF and remainder = dividend.
; Preserves U and Y.
	.TEXT
	EXPORT	RT_DIV16
RT_DIV16	PSHS	D,X		; 0,S=divisor 2,S=dividend, shifted into quotient
	LDB	#16
	PSHS	B		; 0,S=count 1,S=divisor 3,S=quotient
	CLRA
	CLRB			; D = partial remainder
RT_DIV1	LSL	4,S		; next dividend bit into C, 0 into quotient bit
	ROL	3,S
	ROLB
	ROLA			; no carry out: remainder <= dividend prefix < $8000
	CMPD	1,S
	BLO	RT_DIV3
	SUBD	1,S
	INC	4,S		; quotient bit = 1
RT_DIV3	DEC	,S
	BNE	RT_DIV1
	TFR	D,X
	LDD	3,S
	LEAS	5,S
	RTS
