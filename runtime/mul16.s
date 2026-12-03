; RT_MUL16: D = low 16 bits of X * D (unsigned).
;   Lh:Ll * Rh:Rl = Ll*Rl + ((Ll*Rh + Lh*Rl) << 8)  (mod 2^16)
; Like every runtime routine, it preserves U and Y, and changes at most
; D, X and CC.
	.TEXT
	EXPORT	RT_MUL16
RT_MUL16	PSHS	D,X		; 0,S=Rh 1,S=Rl 2,S=Lh 3,S=Ll
	LDA	3,S
	LDB	1,S
	MUL			; D = Ll*Rl
	PSHS	D		; 0,S=Ph 1,S=Pl 2,S=Rh 3,S=Rl 4,S=Lh 5,S=Ll
	LDA	5,S
	LDB	2,S
	MUL			; low byte of Ll*Rh goes into the high byte
	ADDB	,S
	STB	,S
	LDA	4,S
	LDB	3,S
	MUL			; low byte of Lh*Rl goes into the high byte
	ADDB	,S
	TFR	B,A
	LDB	1,S
	LEAS	6,S
	RTS
