; B runtime for run10, after pdp10_its/brt.2 of github.com/aap/b, with the ITS
; calls replaced by run10's system calls.  bi.s (the interpreter, from
; bi.1) is assembled right behind this.
;
; A native routine finds its arguments at 2(sp), 3(sp), ... and
; leaves through reta (value in A), reterr (-1) or b.n11 (no value).

a==1
b==2
c==3
d==4
e==5
s1==6
s2==7
s3==10	; system call arguments

b.start:
	MOVE p,pdlxp
	MOVE dp,pdlp
; argv: a vector, argv[0] the count, then pointers to the strings
	SETZM argc
argloop:
	MOVE s1,argc
	MOVE s2,argp
	MOVEI s3,1000
	UUO1 s1,7	; GETARG
	JRST argdone
	MOVE b,argc
	HRRZ a,argp
	MOVEM a,argvec+1(b)
	MOVEI a,2(s2)	; next free word, leaving a zero word
	HRLI a,440700
	MOVEM a,argp
	AOS argc
	JRST argloop
argdone:
	MOVE a,argc
	MOVEM a,argvec
	JSP 16,b.s
	2
	JSP 16,b.ix
	_main
	JSP 16,b.n1
	MOVEI a,0
	UUO1 a,0	; EXIT

_argv:	argvec
_fin:	0
_fout:	1

; putchar(c): up to five characters in a word, nulls skipped
_putchar:	.+1
	MOVE d,2(sp)
	MOVE b,chptr5
	MOVEI c,5
putch1:
	ILDB a,b
	JUMPE a,putch2
	MOVEM a,chbuf
	MOVE s1,_fout
	MOVE s2,chptr
	MOVEI s3,1
	UUO1 s1,2	; WRITE
	JFCL 0,0
putch2:
	SOJG c,putch1
	JRST b.n11

; getchar(): 0 at end of file
_getchar:	.+1
	MOVE s1,_fin
	MOVE s2,chptr
	MOVEI s3,1
	UUO1 s1,1	; READ
	SETZ s1,0
	MOVE a,chbuf
	SKIPG s1
	MOVEI a,0
reta:
	ADD sp,b.lit1
	PUSH sp,a
	JRST b.n7
reterr:
	SETO a,0
	JRST reta

_exit:	.+1
	MOVE a,2(sp)
	UUO1 a,0

; time(): seconds since 1970
_time:	.+1
	UUO1 s1,5
	JFCL 0,0
	MOVE a,s1
	JRST reta

; open(name, mode)  creat(name, perm)
_open:	.+1
	MOVE e,3(sp)
	JRST open1
_creat:	.+1
	MOVEI e,1
	MOVE a,3(sp)	; the mode: only whether it can be run
	TRNE a,100
	MOVEI e,5
open1:
	MOVE b,2(sp)
	HRLI b,440700
	MOVE c,pathp
open2:
	ILDB a,b
	CAIN a,4	; old compilers end strings with 4
	MOVEI a,0
	IDPB a,c
	JUMPN a,open2
	MOVE s1,pathp
	MOVE s2,e
	UUO1 s1,3	; OPEN
	JRST reterr
	MOVE a,s1
	JRST reta

_close:	.+1
	MOVE s1,2(sp)
	UUO1 s1,4
	JRST reterr
	MOVE a,s1
	JRST reta

; read(fd, buf, n)  write(fd, buf, n)   n in characters
_read:	.+1
	MOVE d,rdsys
	JRST rdwr
_write:	.+1
	MOVE d,wrsys
rdwr:
	MOVE s1,2(sp)
	MOVE s2,3(sp)
	HRLI s2,440700
	MOVE s3,4(sp)
	XCT d
	JRST reterr
	MOVE a,s1
	JRST reta
rdsys:	UUO1 s1,1
wrsys:	UUO1 s1,2

; xct(inst, x): execute any one instruction, with x in accumulator 1,
; and give what is in accumulator 1 afterwards.  For what B has no
; word for: xct(0712140000000 + &w) is DATAO TTY,w.
_xct:	.+1
	MOVE a,3(sp)
	XCT 2(sp)
	JFCL
	JRST reta

; char(s, i)  lchar(s, i, c)
cptab:
	XWD 350700,0
	XWD 260700,0
	XWD 170700,0
	XWD 100700,0
	XWD 010700,0
cptr:
	MOVE b,3(sp)
	IDIVI b,5
	ADD b,2(sp)
	HLL b,cptab(c)
	JRST 0,0(d)
_char:	.+1
	JSP d,cptr
	LDB a,b
	JRST reta
_lchar:	.+1
	JSP d,cptr
	MOVE a,4(sp)
	DPB a,b
	JRST reta

chptr5:	XWD 430700,d
chptr:	XWD 070700,chbuf
chbuf:	0
pathp:	POINT 7,pathbuf
pathbuf:	BLOCK 100
argc:	0
argp:	POINT 7,argbuf
argvec:	BLOCK 40
argbuf:	BLOCK 400
pdlxp:	IOWD 1000,pdlx
pdlp:	IOWD 20000,pdl
pdlx:	BLOCK 1000
pdl:	BLOCK 20000

	END b.start
