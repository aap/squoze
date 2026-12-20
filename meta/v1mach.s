TITLE VALGOL I

; The VALGOL I machine of Schorre's META II paper (figure 2), as
; PDP-10 instructions.  What the VALGOL I compiler (valgol1.m2, made
; by META II) writes is assembled with this file into a program:
;
;	as10 parabola meta/v1mach.s parabola.s
;
; The machine has a stack of numbers.  Loading and storing are PUSH
; and POP, branching is JRST and halting is .EXIT; the other orders
; are the unimplemented operations 001 to 011, done below.
;
; The paper's machine counted in decimal, and its example adds 0.1
; until the sum is 3, which in binary fractions it never is.  So a
; number here is a whole number of millionths, and multiplying is a
; MUL and a DIV by a million, as the PDP-10 has them for this.

LD==261740000000	; PUSH sp,: load
ST==262740000000	; POP sp,: store, and pop
B==254000000000		; JRST: branch
HLT==47000000000	; .EXIT 0: halt
BLK==0			; a word for a variable (its 1 is what is in it)
SP==0			; a blank, which nothing looks at

LDL==1000000000		; LDL [ASCIZ /number/]: load the number
ADD==2000000000
SUB==3000000000		; the one below the top, less the top
MLT==4000000000
EQU==5000000000		; 1 if the two are equal, 0 if not
BFP==6000000000		; pop, and branch if it was 0
BTP==7000000000		; pop, and branch if it was not
EDT==10000000000	; EDT [ASCIZ 'text']: pop n; the text goes to place n
PNT==11000000000	; print the line and clear it

; From here on ADD and SUB are the machine's and not the PDP-10's:
; what adds below is ADDM.

t==1		; t and the one after it for MUL and DIV
c==3
d==4		; d and the one after it for dividing
e==6		; what an order points at
n==7
bp==10
sp==17

one==^D1000000
width==^D120

	LOC 41
	JSR uuoh

	LOC 100
go:	MOVE sp,[IOWD 1000,stack]
	JSP 16,clear
	JRST first

uuoh:	0
	LDB t,[POINT 9,40,8]
	HRRZ e,40
	JRST @disp-1(t)
disp:	ldl
	add
	sub
	mlt
	equ
	bfp
	btp
	edt
	pnt

; digits, and after a point up to six more
ldl:	MOVE bp,e
	HRLI bp,440700
	SETZ n,
ldl1:	ILDB c,bp
	CAIG c,71
	CAIGE c,60
	 JRST ldl2
	IMULI n,12
	ADDI n,-60(c)
	JRST ldl1
ldl2:	IMUL n,[one]
	CAIE c,56	; a point
	 JRST ldl4
	MOVE d,[one/12]
ldl3:	ILDB c,bp
	CAIG c,71
	CAIGE c,60
	 JRST ldl4
	SUBI c,60
	IMUL c,d
	ADDM c,n
	IDIVI d,12
	JRST ldl3
ldl4:	PUSH sp,n
	JRST @uuoh

add:	POP sp,t
	ADDM t,(sp)
	JRST @uuoh

sub:	POP sp,t
	MOVNS t
	ADDM t,(sp)
	JRST @uuoh

mlt:	POP sp,t
	MUL t,(sp)
	DIV t,[one]
	MOVEM t,(sp)
	JRST @uuoh

equ:	POP sp,t
	CAME t,(sp)
	 TDZA t,t
	MOVE t,[one]
	MOVEM t,(sp)
	JRST @uuoh

bfp:	POP sp,t
	JUMPE t,(e)
	JRST @uuoh

btp:	POP sp,t
	JUMPN t,(e)
	JRST @uuoh

; the nearest whole number is the place, counted from 1
edt:	POP sp,t
	MOVE c,[one/2]
	ADDM c,t
	IDIV t,[one]
	MOVE bp,e
	HRLI bp,440700
edt1:	ILDB c,bp
	JUMPE c,@uuoh
	CAIN c,47	; the quotes are the assembler's
	 JRST edt1
	CAIG t,width
	CAIGE t,1
	 JRST .+2	; off the paper
	MOVEM c,line-1(t)
	AOJA t,edt1

; the line as far as its last mark, and a new one
pnt:	MOVEI n,width
pnt1:	MOVE c,line-1(n)
	CAIN c,40
	 SOJG n,pnt1
	MOVEI d,1	; the channel
	MOVEI t,1
pnt2:	CAMLE t,n
	 JRST pnt3
	.OUTW d,line-1(t)
	 JFCL
	AOJA t,pnt2
pnt3:	.OUTW d,[12]
	 JFCL
	JSP 16,clear
	JRST @uuoh

clear:	MOVEI c,40
	MOVEI t,width
	MOVEM c,line-1(t)
	SOJG t,.-1
	JRST (16)

stack:	BLOCK 1000
line:	BLOCK width
	LIT
first:
	END go
