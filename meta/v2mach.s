TITLE VALGOL II

; The VALGOL II machine of Schorre's META II paper (figure 8), as
; PDP-10 instructions.  What the VALGOL II compiler (valgol2.m2, made
; by META II) writes is assembled with this file into a program.
;
; A thing on the stack, or in a variable, is a number or an address,
; and one word either way.  A number is a whole number of millionths,
; as in VALGOL I, and is kept small enough that its two top bits are
; alike.  An address has them 0 and 1.  The word that ends a
; procedure's arguments has them 1 and 0.
;
; B, HLT, POP, SET and RST are instructions of the PDP-10; the other
; thirty orders are its operations 001 to 036, done below.

; the PDP-10's own, under names the machine's orders leave alone
pop==262000000000
add==270000000000
sub==274000000000
div==234000000000

sp==17		; the stack
one==^D1000000
addr==200000000000	; the mark of an address
width==^D120

B==254000000000		; JRST
HLT==47000000000	; .EXIT 0
POP==262740000050	; POP sp,50: into a word nobody reads
SET==261740000051	; PUSH sp,51: the number 1
RST==261740000052	; PUSH sp,52: the number 0
SP==400000000000	; SP 1: the end of a procedure's arguments

LD==1000000000		; the address, or where it leads
LDL==2000000000		; LDL [ASCIZ /number/]
ST==3000000000		; the register into the address on top
ADS==4000000000		; add the top to where the next points; keep the sum
SST==5000000000		; the top into the register and where the next points
RSR==6000000000		; the register onto the stack
ADD==7000000000
SUB==10000000000
MLT==11000000000
DIV==12000000000
NEG==13000000000
WHL==14000000000	; the whole part
NOT==15000000000
LEQ==16000000000
LES==17000000000
EQU==20000000000
BT==21000000000		; branch if the top is not 0; it stays
BF==22000000000		; branch if it is
BTP==23000000000	; the same, and it goes
BFP==24000000000
CLL==25000000000	; enter the procedure below the flag
LDF==26000000000	; a flag onto the stack
R==27000000000		; return, with the procedure's value
AIA==30000000000	; an address and a number: the address that far on
FLP==31000000000	; the top two change places
EDT==32000000000	; EDT [ASCIZ 'text']
PNT==33000000000
EJT==34000000000
RED==35000000000
WRT==36000000000

t==1		; t and the one after it for MUL and DIV
c==3
d==4		; d and r for dividing
r==5
e==6		; what an order points at
n==7
bp==10
a==11
i==12

	LOC 41
	JSR uuoh
	LOC 51
	one
	0

	LOC 100
go:	MOVE sp,[IOWD 4000,stack]
	JSP 16,clear
	JRST first

uuoh:	0
	LDB t,[POINT 9,40,8]
	HRRZ e,40
	JRST @disp-1(t)
disp:	o.ld
	o.ldl
	o.st
	o.ads
	o.sst
	o.rsr
	o.add
	o.sub
	o.mlt
	o.div
	o.neg
	o.whl
	o.not
	o.leq
	o.les
	o.equ
	o.bt
	o.bf
	o.btp
	o.bfp
	o.cll
	o.ldf
	o.r
	o.aia
	o.flp
	o.edt
	o.pnt
	o.ejt
	o.red
	o.wrt

; the number t is, or leads to
val:	LDB c,[POINT 2,t,1]
	CAIE c,1
	 JRST (16)
	MOVE t,(t)
	JRST val

; the top as a number in t, and gone
popval:	pop sp,t
	JRST val

; the address on top in a, and gone
popad:	pop sp,a
	LDB c,[POINT 2,a,1]
	CAIE c,1
	 JRST noad
	HRRZS a
	JRST (16)

; an address goes on while what is there is an address too
o.ld:	MOVE t,(e)
	LDB c,[POINT 2,t,1]
	CAIE c,1
	 JRST ld1
	HRRZ e,t
	JRST o.ld
ld1:	HRLI e,200000
	PUSH sp,e
	JRST @uuoh

; digits, and after a point up to six more
o.ldl:	MOVE bp,e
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
	CAIE c,56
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

o.st:	JSP 16,popad
	MOVE t,save
	MOVEM t,(a)
	JRST @uuoh

o.sst:	JSP 16,popval
	MOVEM t,save
	JSP 16,popad
	MOVEM t,(a)
	JRST @uuoh

o.ads:	JSP 16,popval
	JSP 16,popad
	ADDB t,(a)
	MOVEM t,save
	JRST @uuoh

o.rsr:	PUSH sp,save
	JRST @uuoh

; two numbers: the top in n and gone, the next in t and still there
two:	MOVEM 16,ret
	JSP 16,popval
	MOVE n,t
	MOVE t,(sp)
	JSP 16,val
	JRST @ret

o.add:	JSP 16,two
	ADDM n,t
	JRST put
o.sub:	JSP 16,two
	MOVNS n
	ADDM n,t
	JRST put
o.mlt:	JSP 16,two
	MUL t,n
	div t,[one]
	JRST put
o.div:	JSP 16,two
	JUMPE n,nodiv
	MUL t,[one]
	div t,n
	JRST put
o.neg:	MOVE t,(sp)
	JSP 16,val
	MOVNS t
	JRST put
o.whl:	MOVE t,(sp)
	JSP 16,val
	IDIV t,[one]
	IMUL t,[one]
	JRST put
o.not:	MOVE t,(sp)
	JSP 16,val
	JUMPE t,yes
	JRST no
o.leq:	JSP 16,two
	CAMG t,n
	 JRST yes
	JRST no
o.les:	JSP 16,two
	CAML t,n
	 JRST no
	JRST yes
o.equ:	JSP 16,two
	CAME t,n
	 JRST no
yes:	SKIPA t,[one]
no:	 MOVEI t,0
put:	MOVEM t,(sp)
	JRST @uuoh

o.bt:	MOVE t,(sp)
	JSP 16,val
	JUMPN t,(e)
	JRST @uuoh
o.bf:	MOVE t,(sp)
	JSP 16,val
	JUMPE t,(e)
	JRST @uuoh
o.btp:	JSP 16,popval
	JUMPN t,(e)
	JRST @uuoh
o.bfp:	JSP 16,popval
	JUMPE t,(e)
	JRST @uuoh

; The flag register has the place in the stack of the last flag.  A
; flag is what the register had before.
o.ldf:	PUSH sp,flag
	HRRZM sp,flag
	JRST @uuoh

; Below the flag is the procedure's address, above it the arguments.
; They go to the words after the procedure's first, which must be as
; many; the way back takes the procedure's place on the stack.
o.cll:	MOVE d,flag		; the flag's place in the stack
	MOVE a,-1(d)		; the procedure
	LDB c,[POINT 2,a,1]
	CAIE c,1
	 JRST noproc
	HRRZS a
	HRRZ i,sp
	SUBI i,(d)		; how many arguments
	MOVEI c,1
cll1:	CAMLE c,i
	 JRST cll2
	ADDI a,1
	MOVE t,(a)
	CAMN t,[SP 1]
	 JRST noargs		; it has fewer
	ADDI d,1
	MOVE t,(d)
	MOVEM t,(a)
	AOJA c,cll1
cll2:	ADDI a,1
	MOVE t,(a)
	CAME t,[SP 1]
	 JRST noargs		; it has more
	MOVE d,flag
	MOVE t,(d)
	MOVEM t,flag		; the flag before this one
	ADDI i,1		; the arguments and the flag come off
	HRL i,i
	sub sp,i
	HRRZ t,uuoh
	MOVEM t,(sp)		; the way back, where the procedure was
	JRST 1(a)

; back, with what is in the procedure's first word
o.r:	pop sp,t
	PUSH sp,(e)
	JRST (t)

o.aia:	JSP 16,popval
	IDIV t,[one]
	MOVE n,t
	JSP 16,popad
	ADDM n,a
	HRLI a,200000
	PUSH sp,a
	JRST @uuoh

o.flp:	MOVE t,(sp)
	EXCH t,-1(sp)
	MOVEM t,(sp)
	JRST @uuoh

; the nearest whole number is the place, counted from 1
o.edt:	JSP 16,popval
	MOVE c,[one/2]
	ADDM c,t
	IDIV t,[one]
	MOVE bp,e
	HRLI bp,440700
edt1:	ILDB c,bp
	JUMPE c,@uuoh
	CAIN c,47
	 JRST edt1
	CAIG t,width
	CAIGE t,1
	 JRST .+2
	MOVEM c,line-1(t)
	AOJA t,edt1

o.pnt:	MOVEI n,width
pnt1:	MOVE c,line-1(n)
	CAIN c,40
	 SOJG n,pnt1
	MOVEI d,1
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

o.ejt:	MOVEI d,1
	.OUTW d,[14]
	 JFCL
	JRST @uuoh

clear:	MOVEI c,40
	MOVEI t,width
	MOVEM c,line-1(t)
	SOJG t,.-1
	JRST (16)

; READ(v, n): n numbers from the input, to v and after.  The paper
; read cards; here numbers are as one writes them, with anything
; between them.  When there are no more, the program is over.
o.red:	JSP 16,popval
	IDIV t,[one]
	MOVE i,t
	JSP 16,popad
red1:	SOJL i,@uuoh
	JSP 16,number
	MOVEM n,(a)
	AOJA a,red1

; a number from the input into n
number:	MOVEM 16,ret
	SETZM minus
num1:	JSP 16,getc
	CAIN c,55	; a minus
	 SETOM minus
	CAIG c,71
	CAIGE c,60
	 JRST num1
	SETZ n,
num2:	IMULI n,12
	ADDI n,-60(c)
	JSP 16,getc
	CAIG c,71
	CAIGE c,60
	 JRST .+2
	JRST num2
	IMUL n,[one]
	CAIE c,56
	 JRST num4
	MOVE d,[one/12]
num3:	JSP 16,getc
	CAIG c,71
	CAIGE c,60
	 JRST num4
	SUBI c,60
	IMUL c,d
	ADDM c,n
	IDIVI d,12
	JRST num3
num4:	SKIPE minus
	 MOVNS n
	JRST @ret

getc:	SETZ c,
	.INW c,chr
	 JRST over
	MOVE c,chr
	JRST (16)
over:	.EXIT 0

; WRITE(v, n): a line of n numbers from v on, twelve places each,
; four digits after the point
o.wrt:	JSP 16,popval
	IDIV t,[one]
	MOVE i,t
	JSP 16,popad
wrt1:	SOJL i,wrt9
	MOVE t,(a)
	JSP 16,val
	SETZM minus
	SKIPGE t
	 SETOM minus
	MOVMS t
	ADDI t,^D50
	IDIVI t,^D100		; ten-thousandths
	IDIVI t,^D10000		; t the whole part, the one after it the rest
	MOVE d,2
	MOVE bp,[POINT 7,field+2,13]	; the last of twelve characters
	MOVEI n,4
wrt2:	IDIVI d,12		; the digit in r
	ADDI r,60
	DPB r,bp
	JSP 16,back
	SOJG n,wrt2
	MOVEI r,56
	DPB r,bp
	JSP 16,back
	MOVEI n,7		; places left
wrt3:	IDIVI t,12		; the digit in 2
	MOVEI r,60(2)
	DPB r,bp
	JSP 16,back
	SUBI n,1
	JUMPN t,wrt3
	MOVEI r,55
	SKIPE minus
	 JRST wrt5
wrt4:	MOVEI r,40
wrt5:	JUMPLE n,wrt6
	DPB r,bp
	JSP 16,back
	SOJA n,wrt4
wrt6:	MOVE bp,[POINT 7,field]
	MOVEM bp,iobp
	MOVEI t,^D12
	MOVEM t,iocn
	MOVEI t,1
	.OUT t,iobp
	 JFCL
	AOJA a,wrt1
wrt9:	MOVEI d,1
	.OUTW d,[12]
	 JFCL
	JRST @uuoh

; bp back one character
back:	LDB c,[POINT 6,bp,5]
	ADDI c,7
	CAIGE c,44
	 JRST back1
	MOVEI c,1
	SUBI bp,1
back1:	DPB c,[POINT 6,bp,5]
	JRST (16)

noad:	MOVEI a,[ASCIZ /?not an address
/]
	JRST err
noproc:	MOVEI a,[ASCIZ /?not a procedure
/]
	JRST err
noargs:	MOVEI a,[ASCIZ /?wrong number of arguments
/]
	JRST err
nodiv:	MOVEI a,[ASCIZ /?division by zero
/]
err:	HRLI a,440700
	MOVEI d,2
err1:	ILDB c,a
	JUMPE c,err2
	MOVEM c,chr
	.OUTW d,chr
	 JFCL
	JRST err1
err2:	.EXIT 1

save:	0
flag:	0
ret:	0
minus:	0
chr:	0
iobp:	0
iocn:	0
field:	BLOCK 3
stack:	BLOCK 4000
line:	BLOCK width
	LIT
first:
	END go
