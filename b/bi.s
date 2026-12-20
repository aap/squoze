; The interpreter of B's threaded code, from pdp10_its/bi.1 of github.com/aap/b.
; Every routine is entered by JSP 16, and finds its operand, if it has
; one, in the word behind that.
r1==1
r2==2
r3==3
r4==4
dp==14
sp==15
ip==16
p==17
b.s:
	MOVE sp,dp
	MOVE r1,0(ip)
	HRL r1,r1
	ADD sp,r1
	JRST 0,1(ip)
b.f:
	SKIPE 0,0(sp)
	JRST 0,1(ip)
b.t:
	MOVE ip,0(ip)
	JRST 0,0(ip)
b.y:
	MOVE r1,dp
	ADD r1,0(ip)
	AOS r1
	HRRZM r1,-1(r1)
	JRST 0,1(ip)
b.z:
	MOVE r1,0(sp)
	MOVE r2,0(ip)
	MOVE r3,0(r2)
	AOS r2
b.z1:
	CAMN r1,0(r2)
	JRST b.z2
	ADDI r2,2
	SOJN r3,b.z1
	SKIPA ip,r2
b.z2:
	MOVE ip,1(r2)
	JRST 0,0(ip)
b.c:
	PUSH sp,0(ip)
	JRST 0,1(ip)
b.ic:
	MOVE r1,0(ip)
	MOVEM r1,0(sp)
	JRST 0,1(ip)
b.a:
	MOVE r1,0(ip)
	ADD r1,dp
	PUSH sp,0(r1)
	JRST 0,1(ip)
b.ia:
	MOVE r1,0(ip)
	ADD r1,dp
	MOVE r1,0(r1)
	MOVEM r1,0(sp)
	JRST 0,1(ip)
b.va:
	MOVE r1,0(ip)
	ADD r1,dp
	HRRZS r1
	PUSH sp,r1
	JRST 0,1(ip)
b.iva:
	MOVE r1,0(ip)
	ADD r1,dp
	HRRZM r1,0(sp)
	JRST 0,1(ip)
b.x:
	MOVE r1,0(ip)
	PUSH sp,0(r1)
	JRST 0,1(ip)
b.ix:
	MOVE r1,0(ip)
	MOVE r1,0(r1)
	MOVEM r1,0(sp)
	JRST 0,1(ip)
b.vx:
	MOVE r1,0(ip)
	PUSH sp,r1
	JRST 0,1(ip)
b.ivx:
	MOVE r1,0(ip)
	MOVEM r1,0(sp)
	JRST 0,1(ip)
b.n2:
	PUSH p,sp
	ADD sp,b.lit1
	JRST 0,0(ip)
b.n3:
	POP p,sp
b.n1:
	EXCH dp,0(sp)
	MOVEM ip,1(sp)
	MOVE ip,dp
	MOVE dp,sp
	JRST 0,0(ip)
b.n7:
	MOVE r1,0(sp)
	MOVE sp,dp
	MOVE dp,0(sp)
	MOVE ip,1(sp)
	MOVEM r1,0(sp)
	JRST 0,0(ip)
b.n11:
	MOVE sp,dp
	MOVE dp,0(sp)
	MOVE ip,1(sp)
	JRST 0,0(ip)
b.n4:
	POP sp,r1
	ADD r1,0(sp)
	MOVE r1,0(r1)
	MOVEM r1,0(sp)
	JRST 0,0(ip)
b.n6:
	MOVE ip,0(sp)
	JRST 0,0(ip)
b.u2:
	MOVNS 0,0(sp)
	JRST 0,0(ip)
b.u3:
	POP sp,r1
	PUSH sp,0(r1)
	JRST 0,0(ip)
b.u4:
	SKIPE 0,0(sp)
	SKIPA r1,0
	MOVEI r1,1
	MOVEM r1,0(sp)
	JRST 0,0(ip)
b.u5:
	MOVE r1,0(sp)
	AOS r2,0(r1)
	MOVEM r2,0(sp)
	JRST 0,0(ip)
b.u6:
	MOVE r1,0(sp)
	SOS r2,0(r1)
	MOVEM r2,0(sp)
	JRST 0,0(ip)
b.u7:
	MOVE r1,0(sp)
	MOVE r2,0(r1)
	MOVEM r2,0(sp)
	AOS 0,0(r1)
	JRST 0,0(ip)
b.u10:
	MOVE r1,0(sp)
	MOVE r2,0(r1)
	MOVEM r2,0(sp)
	SOS 0,0(r1)
	JRST 0,0(ip)
b.b1:
	POP sp,r1
	MOVE r2,0(sp)
	MOVEM r1,0(r2)
	MOVEM r1,0(sp)
	JRST 0,0(ip)
b.b2:
	POP sp,r1
	IORM r1,0(sp)
	JRST 0,0(ip)
b.b3:
	POP sp,r1
	ANDM r1,0(sp)
	JRST 0,0(ip)
b.b4:
	POP sp,r1
	CAME r1,0(sp)
	SKIPA r1,0
	MOVEI r1,1
	MOVEM r1,0(sp)
	JRST 0,0(ip)
b.b5:
	POP sp,r1
	CAMN r1,0(sp)
	SKIPA r1,0
	MOVEI r1,1
	MOVEM r1,0(sp)
	JRST 0,0(ip)
b.b6:
	POP sp,r1
	CAMGE r1,0(sp)
	SKIPA r1,0
	MOVEI r1,1
	MOVEM r1,0(sp)
	JRST 0,0(ip)
b.b7:
	POP sp,r1
	CAMG r1,0(sp)
	SKIPA r1,0
	MOVEI r1,1
	MOVEM r1,0(sp)
	JRST 0,0(ip)
b.b10:
	POP sp,r1
	CAMLE r1,0(sp)
	SKIPA r1,0
	MOVEI r1,1
	MOVEM r1,0(sp)
	JRST 0,0(ip)
b.b11:
	POP sp,r1
	CAML r1,0(sp)
	SKIPA r1,0
	MOVEI r1,1
	MOVEM r1,0(sp)
	JRST 0,0(ip)
b.b12:
	POP sp,r2
	MOVE r1,0(sp)
	MOVNS r2
	ASH r1,0(r2)
	MOVEM r1,0(sp)
	JRST 0,0(ip)
b.b13:
	POP sp,r2
	MOVE r1,0(sp)
	LSH r1,0(r2)
	MOVEM r1,0(sp)
	JRST 0,0(ip)
b.b14:
	POP sp,r1
	ADDM r1,0(sp)
	JRST 0,0(ip)
b.b15:
	POP sp,r1
	MOVNS r1
	ADDM r1,0(sp)
	JRST 0,0(ip)
b.b16:
	POP sp,r1
	MOVE r2,0(sp)
	IDIV r2,r1
	MOVEM r3,0(sp)
	JRST 0,0(ip)
b.b17:
	POP sp,r1
	JFCL 10,.+1
	IMULB r1,0(sp)
	JFCL 10,.+2
	JRST 0,0(ip)
	TLC r1,400000
	MOVEM r1,0(sp)
	JRST 0,0(ip)
b.b20:
	POP sp,r1
	EXCH r1,0(sp)
	IDIVM r1,0(sp)
	JRST 0,0(ip)
b.b102:
	POP sp,r1
	MOVE r2,0(sp)
	IORB r1,0(r2)
	MOVEM r1,0(sp)
	JRST 0,0(ip)
b.b103:
	POP sp,r1
	MOVE r2,0(sp)
	ANDB r1,0(r2)
	MOVEM r1,0(sp)
	JRST 0,0(ip)
b.b112:
	POP sp,r1
	MOVE r2,0(sp)
	MOVE r3,0(r2)
	MOVNS r1
	ASH r3,0(r1)
	MOVEM r3,0(r2)
	MOVEM r3,0(sp)
	JRST 0,0(ip)
b.b113:
	POP sp,r1
	MOVE r2,0(sp)
	MOVE r3,0(r2)
	LSH r3,0(r1)
	MOVEM r3,0(r2)
	MOVEM r3,0(sp)
	JRST 0,0(ip)
b.b114:
	POP sp,r1
	MOVE r2,0(sp)
	ADDB r1,0(r2)
	MOVEM r1,0(sp)
	JRST 0,0(ip)
b.b115:
	POP sp,r1
	MOVE r2,0(sp)
	MOVNS r1
	ADDB r1,0(r2)
	MOVEM r1,0(sp)
	JRST 0,0(ip)
b.b116:
	POP sp,r1
	MOVE r4,0(sp)
	MOVE r2,0(r4)
	IDIV r2,r1
	MOVEM r3,0(r4)
	MOVEM r3,0(sp)
	JRST 0,0(ip)
b.b117:
	POP sp,r1
	JFCL 10,.+1
	MOVE r2,0(sp)
	IMULB r1,0(r2)
	JFCL 10,.+3
	MOVEM r1,0(sp)
	JRST 0,0(ip)
	TLC r1,400000
	MOVEM r1,0(r2)
	MOVEM r1,0(sp)
	JRST 0,0(ip)
b.b120:
	POP sp,r1
	MOVE r4,0(sp)
	MOVE r2,0(r4)
	IDIV r2,r1
	MOVEM r2,0(r4)
	MOVEM r2,0(sp)
	JRST 0,0(ip)
b.lit1:	XWD 1,1

; floating point.  A floating number compares like a fixed one.
b.u11:
	MOVNS 0,0(sp)
	JRST 0,0(ip)
b.u12:
	MOVE r1,0(sp)	; fixed to floating
	IDIVI r1,400
	SKIPE r1
	TLC r1,243000
	TLC r2,233000
	FADR r1,r2
	MOVEM r1,0(sp)
	JRST 0,0(ip)
b.u13:
	MOVE r1,0(sp)	; floating to fixed
	MULI r1,400
	TSC r1,r1
	ASH r2,-243(r1)
	MOVEM r2,0(sp)
	JRST 0,0(ip)
b.b21:
	POP sp,r1
	FADRM r1,0(sp)
	JRST 0,0(ip)
b.b22:
	POP sp,r1
	MOVE r2,0(sp)
	FSBR r2,r1
	MOVEM r2,0(sp)
	JRST 0,0(ip)
b.b23:
	POP sp,r1
	FMPRM r1,0(sp)
	JRST 0,0(ip)
b.b24:
	POP sp,r1
	MOVE r2,0(sp)
	FDVR r2,r1
	MOVEM r2,0(sp)
	JRST 0,0(ip)
b.b25==b.b4
b.b26==b.b5
b.b27==b.b6
b.b30==b.b7
b.b31==b.b10
b.b32==b.b11
; =^
b.b133:
	POP sp,r1
	MOVE r2,0(sp)
	XORB r1,0(r2)
	MOVEM r1,0(sp)
	JRST 0,0(ip)
; ^: one or the other and not both
b.b33:
	POP sp,r1
	XORM r1,0(sp)
	JRST 0,0(ip)
