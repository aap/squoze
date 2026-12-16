; Square root, sine and cosine for B, in floating point.
;
; sqrt is Newton's: the first guess has half the exponent, and five
; rounds of g = (g + x/g)/2 are more than the 27 bits need.
;
; sin takes the nearest multiple of pi off, which leaves r between
; -pi/2 and pi/2 and a sign, and sums the series
;	r - r^3/3! + r^5/5! - ... + r^13/13!
; from the inside out.  cos(x) is sin(x + pi/2).
;
; The names with % are this file's own.

_sqrt:	.+1
	MOVE a,2(sp)
	JUMPLE a,%sqrt0
	MOVE b,a
	LSH b,-33		; the exponent
	SUBI b,201
	ASH b,-1
	ADDI b,201
	LSH b,33
	TLO b,400		; a half, times two to the half exponent
	MOVEI c,5
%sqrt1:	MOVE d,a
	FDVR d,b
	FADR b,d
	FSC b,-1
	SOJG c,%sqrt1
	MOVE a,b
	JRST reta
%sqrt0:	SETZ a,
	JRST reta

_cos:	.+1
	MOVE a,2(sp)
	FADR a,%halfpi
	JRST %sin1
_sin:	.+1
	MOVE a,2(sp)
%sin1:	SETZ e,			; e: the sign is to be turned
	JUMPGE a,%sin2
	MOVN a,a
	SETO e,
%sin2:	MOVE b,a
	FDVR b,%pi
	FADR b,%half
	MULI b,400		; to fixed: the nearest multiple of pi
	TSC b,b
	ASH c,-243(b)
	TRNE c,1
	SETCA e,		; an odd one turns the sign
	FSC c,233		; and back to floating
	FMPR c,%pi
	FSBR a,c		; r
	MOVE b,a
	FMPR b,b		; r squared
	MOVE c,%s13
	FMPR c,b
	FADR c,%s11
	FMPR c,b
	FADR c,%s9
	FMPR c,b
	FADR c,%s7
	FMPR c,b
	FADR c,%s5
	FMPR c,b
	FADR c,%s3
	FMPR c,b
	FADR c,%one
	FMPR a,c
	SKIPE e
	MOVN a,a
	JRST reta

%pi:	3.14159265
%halfpi:	1.57079633
%half:	0.5
%one:	1.0
%s3:	-0.166666667
%s5:	8.33333333E-3
%s7:	-1.98412698E-4
%s9:	2.75573192E-6
%s11:	-2.50521084E-8
%s13:	1.60590438E-10
