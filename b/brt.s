; B runtime for run10, after pdp10_its/brt.2 of github.com/aap/b, with the ITS
; calls replaced by the garden's.  bi.s (the interpreter, from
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
s3==10	; for the calls

go:
b.start:
	MOVE p,pdlxp
	MOVE dp,pdlp
; argv: a vector, argv[0] the count, then pointers to the strings
	SETZM argc
argloop:
	HRRZ a,argp
	MOVEM a,argstr	; where this one will begin
	.CALL [	SETZ
		SIXBIT /ARG/
		MOVE argc	; which
		MOVE argp	; where to; it moves along
		MOVEI 1000
		SETZM arglen ]
	JRST argdone
	MOVE b,argc
	MOVE a,argstr
	MOVEM a,argvec+1(b)
	HRRZ a,argp
	ADDI a,2	; next free word, leaving a zero word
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
	.EXIT 0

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
	.OUTW s1,chbuf
	JFCL 0,0
putch2:
	SOJG c,putch1
	JRST b.n11

; getchar(): 0 at end of file
_getchar:	.+1
	MOVE s1,_fin
	.INW s1,chbuf
	TDZA a,a	; nothing came
	MOVE a,chbuf
reta:
	ADD sp,b.lit1
	PUSH sp,a
	JRST b.n7
reterr:
	SETO a,0
	JRST reta

_exit:	.+1
	MOVE a,2(sp)
	.EXIT (a)

; time(): seconds since 1970
_time:	.+1
	.CALL [	SETZ
		SIXBIT /TIME/
		SETZM callv ]
	JFCL 0,0
	MOVE a,callv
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
	MOVEM e,omode
	.CALL [	SETZ
		SIXBIT /OPEN/
		MOVE pathp	; a byte pointer to the name
		MOVE omode
		SETZM callv ]	; the channel
	JRST reterr
	MOVE a,callv
	JRST reta

_close:	.+1
	MOVE s1,2(sp)
	.CLOSE s1,
	MOVEI a,0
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
	MOVE a,4(sp)
	SUB a,s3	; how many were moved
	JRST reta
rdsys:	.IN s1,s2
wrsys:	.OUT s1,s2

; msleep(n): wait n thousandths of a second.  The call keeps its place
; in our argument, so it can be made again.
_msleep:	.+1
	.CALL [	SETZ
		SIXBIT /SLEEP/
		SETZ 2(sp) ]
	JFCL 0,0
	JRST b.n11

; raster(v, w, h, d): the w by h points at v are the screen, of depth d:
; 1 a bit a point, 9 a colour a point, 3 blocks of 3 by 3.
_raster:	.+1
	.CALL [	SETZ
		SIXBIT /RASTER/
		MOVE 2(sp)
		MOVE 3(sp)
		MOVE 4(sp)
		SETZ 5(sp) ]
	JFCL 0,0
	JRST b.n11

; mouse(v): where the pointer is, v[0] across and v[1] down, and its
; buttons in v[2].
_mouse:	.+1
	MOVE a,2(sp)
	.CALL [	SETZ
		SIXBIT /MOUSE/
		MOVEM 0(a)
		MOVEM 1(a)
		SETZM 2(a) ]
	JFCL 0,0
	JRST b.n11

; shift(n): the first n arguments belong to us; a program we start
; sees the rest as its own.
_shift:	.+1
	.CALL [	SETZ
		SIXBIT /SHIFT/
		SETZ 2(sp) ]
	JFCL 0,0
	JRST b.n11

; spawnw(n): a core of n words, and our channel to it.  spawn() makes
; a whole one.
_spawnw:	.+1
	MOVE b,2(sp)
	.SPAWN a,(b)
	JRST reterr
	JRST reta

; finish(ch): that is all we have to say on ch for now.  The other end's
; next read finds nothing, as at the end of a file.
_finish:	.+1
	.CALL [	SETZ
		SIXBIT /END/
		SETZ 2(sp) ]
	JFCL 0,0
	JRST b.n11

; args(s): the line s is the arguments of the cores we make from now
; on, the first word the program's name.
_args:	.+1
	MOVE b,2(sp)
	HRLI b,440700
	MOVE c,pathp
args1:	ILDB a,b
	CAIN a,4
	MOVEI a,0
	IDPB a,c
	JUMPN a,args1
	.CALL [	SETZ
		SIXBIT /ARGS/
		SETZ pathp ]
	JFCL 0,0
	JRST b.n11

; Looking into the core at the other end of a channel.
;   cexam(ch, a)  the word at a; 1000000 is where it is, 1000001 its flags
;   cdepo(ch, a, w)
;   chold(ch)  stop it     cfree(ch)  let it go     cstep(ch)  one instruction
;   cstate(ch, v)  0 it runs, 1 it waits, 2 it is gone, 3 it is held;
;                 v[0] gets where it is
_cexam:	.+1
	.CALL [	SETZ
		SIXBIT /PEEK/
		MOVE 2(sp)
		MOVE 3(sp)
		SETZM callv ]
	JRST reterr
	MOVE a,callv
	JRST reta
_cdepo:	.+1
	.CALL [	SETZ
		SIXBIT /POKE/
		MOVE 2(sp)
		MOVE 3(sp)
		SETZ 4(sp) ]
	JRST reterr
	JRST b.n11
_chold:	.+1
	.CALL [	SETZ
		SIXBIT /HOLD/
		SETZ 2(sp) ]
	JRST reterr
	JRST b.n11
_cfree:	.+1
	.CALL [	SETZ
		SIXBIT /FREE/
		SETZ 2(sp) ]
	JRST reterr
	JRST b.n11
_cstep:	.+1
	.CALL [	SETZ
		SIXBIT /STEP/
		SETZ 2(sp) ]
	JRST reterr
	JRST b.n11
_cstate:	.+1
	MOVE b,3(sp)
	.CALL [	SETZ
		SIXBIT /STATE/
		MOVE 2(sp)
		MOVEM callv
		SETZM 0(b) ]
	JRST reterr
	MOVE a,callv
	JRST reta

; Cores and channels.
; spawn(): a new core; the channel to it.  join(a, b): the channels a
; and b made one, between whatever is at their other ends.  wait(v, n):
; which of the n channels listed in v can be read without waiting.
_spawn:	.+1
	.SPAWN a,
	JRST reterr
	JRST reta
_join:	.+1
	MOVE s1,2(sp)
	.JOIN s1,3(sp)
	JRST reterr
	MOVEI a,0
	JRST reta
_wait:	.+1
	MOVE a,3(sp)	; how many
	MOVE s2,2(sp)	; the list
	.WAIT a,(s2)
	JRST reterr
	JRST reta

; readw(fd, v, n)  writew(fd, v, n): whole words, where read and write
; move characters
_readw:	.+1
	MOVE d,rdsys
	JRST rdwrw
_writew: .+1
	MOVE d,wrsys
rdwrw:	MOVE s1,2(sp)
	MOVE s2,3(sp)
	HRLI s2,444400
	MOVE s3,4(sp)
	XCT d
	JRST reterr
	MOVE a,4(sp)
	SUB a,s3
	JRST reta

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
chbuf:	0
argstr:	0
arglen:	0
omode:	0
callv:	0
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

	END go
