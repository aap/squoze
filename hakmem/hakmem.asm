TITLE HAKMEM

; HAKMEM's programming hacks (MIT AI memo 239, 1972) as a document
; to read in DDT.
;
;	ddt hakmem.sav
;	go$G		the table of contents
;	ones$G		a page: the memo's words and its code
;	$P		run the code of the page, ^N steps through it
;
; Each hack is a "cell": the memo's instructions, unchanged, followed
; by JRST @CONT.  A page prints its text, loads example input into the
; accumulators and halts with the PC at its cell.  Run without DDT
; (run10 hakmem.sav), every cell is checked against the obvious slow
; way over all of its inputs.

A==1
B==2
C==3
D==4
T1==5
T2==6
T3==7
S1==10
S2==11
S3==12
I==13
ERR==14
N==15
P==17

EXIT==0
WRITE==2

; ---- the cells

LIK.:	IMUL A,[XWD 377777,1]
	JRST @CONT

PTR.:	HRLOI A,-1(A)
	EQVI A,ORIGIN
	JRST @CONT

SWAP.:	EXCH A,LOC1
	EXCH A,LOC2
	EXCH A,LOC1
	JRST @CONT

BITS.:	TRCE A,14
	TRCE A,14
	TRCE A,14
	JRST @CONT

ROT3.:	ROTC A,22
	ROT B,-22
	ROTC B,22
	JRST @CONT

EVEN.:	IMUL A,[2010040201]
	AND A,[21042104377]
	IDIVI A,3600
	JRST @CONT

ODD.:	IMUL A,[10040201]
	IOR A,[7555555400]
	IDIVI A,2200
	JRST @CONT

NINE.:	IMUL A,[1001001001]
	AND A,[42104210421]
	IDIVI A,17
	JRST @CONT

REV6.:	IMUL A,[2020202]
	AND A,[104422010]
	IDIVI A,377
	JRST @CONT

REV7.:	IMUL A,[10004002001]
	AND A,[210210210010]
	IDIVI A,377
	JRST @CONT

REV8.:	MUL A,[100200401002]
	AND B,[20420420020]
	ANDI A,41
	DIVI A,1777
	JRST @CONT

ONES.:	LDB B,[XWD 014300,A]
	AND B,[XWD 333333,333333]
	SUB A,B
	LSH B,-1
	AND B,[XWD 333333,333333]
	SUBB A,B
	LSH B,-3
	ADD A,B
	AND A,[XWD 070707,070707]
	IDIVI A,77
	JRST @CONT

NEXT.:	MOVE B,A
	MOVN C,B
	AND C,B
	ADD A,C
	MOVE D,A
	XOR D,B
	LSH D,-2
	IDIVM D,C
	IOR A,C
	JRST @CONT

; argument in A, sine in A
COS.:	FADR A,[201622077325]
SIN.:	PUSHJ P,SIN1
	JRST @CONT
SIN1:	MOVM B,A
	CAMG B,[164544410070]
	POPJ P,
	EXP 175040575200	; FDVRI A,(-3.0)  as6 is a PDP-6 assembler
	PUSHJ P,SIN1
	FMPR B,B
	FSC B,2
	EXP 145100575200	; FADRI B,(-3.0)
	FMPRB A,B
	POPJ P,

; argument in A, logarithm to the base 2 in A
LOG2.:	PUSHJ P,LOG21
	JRST @CONT
LOG21:	LSHC A,-33
	MOVSI C,-201(A)
	TLC C,211000
	MOVEI A,200
LOGL:	LSH B,-11
	FMPR B,B
	FMPR B,B
	FMPR B,B
	FMPR B,B
	FMPR B,B
	FMPR B,B
	FMPR B,B
	LSH B,2
	LSHC A,7
	SOJG A,LOGL
	LSH A,-1
	FADR A,C
	POPJ P,

; DATAI 2 read the data switches; here they are the word SWITCH.
; The low 9 bits of 2 and 3 go to a 64 by 32 screen.
MUNCH.:	PUSHJ P,CLEAR
	SETZB 1,3
	MOVE I,POINTS
MUNCH1:	MOVE 2,SWITCH
	ADDB 1,2
	ROTC 2,-22
	XOR 2,1
	LDB T1,[XWD 030600,2]
	LDB T2,[XWD 040500,3]
	PUSHJ P,PLOT
	SOJG I,MUNCH1
	PUSHJ P,SHOW
	JRST @CONT

; new x = old x - epsilon * old y;  new y = old y + epsilon * new(!) x
; epsilon is 2 to the minus EPS
CIRC.:	PUSHJ P,CLEAR
	MOVN T3,EPS
	SETZ A,
	MOVEI B,7000
	MOVEI I,400
CIRC1:	MOVE C,B
	ASH C,(T3)
	SUB A,C
	MOVE C,A
	ASH C,(T3)
	ADD B,C
	MOVE T1,A
	ASH T1,-7
	ADDI T1,40
	MOVE T2,B
	ASH T2,-10
	ADDI T2,20
	PUSHJ P,PLOT
	SOJG I,CIRC1
	PUSHJ P,SHOW
	JRST @CONT

; things to change from DDT
SWITCH:	1001002
POINTS:	6000
EPS:	4
LOC1:	1
LOC2:	2
ORIGIN:	BLOCK 10

; ---- the pages

GO:	MOVE P,[IOWD 100,STACK]
	MOVE T2,[POINT 7,TGO]
	PUSHJ P,PSTR
	JRST 4,GO

LIK:	MOVE T2,[POINT 7,TLIK]
	MOVE A,[XWD 5,3]
	MOVEI T1,LIK.
	JRST PAGE

PTR:	MOVE T2,[POINT 7,TPTR]
	MOVEI A,10
	MOVEI T1,PTR.
	JRST PAGE

SWAP:	MOVE T2,[POINT 7,TSWAP]
	MOVEI T1,SWAP.
	JRST PAGE

BITS:	MOVE T2,[POINT 7,TBITS]
	MOVEI A,4
	MOVEI T1,BITS.
	JRST PAGE

ROT3:	MOVE T2,[POINT 7,TROT3]
	MOVE A,[XWD 111111,222222]
	MOVE B,[XWD 333333,444444]
	MOVE C,[XWD 555555,666666]
	MOVEI T1,ROT3.
	JRST PAGE

EVEN:	MOVE T2,[POINT 7,TEVEN]
	MOVEI A,103
	MOVEI T1,EVEN.
	JRST PAGE

ODD:	MOVE T2,[POINT 7,TODD]
	MOVEI A,103
	MOVEI T1,ODD.
	JRST PAGE

NINE:	MOVE T2,[POINT 7,TNINE]
	MOVEI A,525
	MOVEI T1,NINE.
	JRST PAGE

REV6:	MOVE T2,[POINT 7,TREV6]
	MOVEI A,13
	MOVEI T1,REV6.
	JRST PAGE

REV7:	MOVE T2,[POINT 7,TREV7]
	MOVEI A,13
	MOVEI T1,REV7.
	JRST PAGE

REV8:	MOVE T2,[POINT 7,TREV8]
	MOVEI A,13
	MOVEI T1,REV8.
	JRST PAGE

ONES:	MOVE T2,[POINT 7,TONES]
	MOVE A,[XWD 707070,123456]
	MOVEI T1,ONES.
	JRST PAGE

NEXT:	MOVE T2,[POINT 7,TNEXT]
	MOVEI A,7
	MOVEI T1,NEXT.
	JRST PAGE

SIN:	MOVE T2,[POINT 7,TSIN]
	MOVE A,[201400000000]
	MOVEI T1,SIN.
	JRST PAGEF

COS:	MOVE T2,[POINT 7,TCOS]
	MOVE A,[201400000000]
	MOVEI T1,COS.
	JRST PAGEF

LOG2:	MOVE T2,[POINT 7,TLOG2]
	MOVE A,[204500000000]
	MOVEI T1,LOG2.
	JRST PAGEF

MUNCH:	MOVE T2,[POINT 7,TMUNCH]
	MOVEI T1,MUNCH.
	JRST PAGE1

CIRC:	MOVE T2,[POINT 7,TCIRC]
	MOVEI T1,CIRC.
	JRST PAGE1

; Type the text at T2 and halt in front of the cell at T1.  When the
; cell is done the accumulators are typed and it is ready again.
PAGEF:	MOVEI T3,DONEF
	JRST PAGE2
PAGE:	MOVEI T3,DONE
	JRST PAGE2
PAGE1:	MOVEI T3,DONE1
PAGE2:	MOVE P,[IOWD 100,STACK]
	MOVEM T1,CELL
	MOVEM T3,CONT
	PUSHJ P,PSTR
	JRST 4,@CELL

; a floating point cell: A as a number first
DONEF:	MOVE T2,[POINT 7,MAIS]
	PUSHJ P,PSTR
	MOVE T1,A
	PUSHJ P,PFLT
	PUSHJ P,CRLF
DONE:	MOVEM A,ACS+1
	MOVEM B,ACS+2
	MOVEM C,ACS+3
	MOVEM D,ACS+4
	MOVEI I,1
DONE2:	MOVEI T1,60(I)
	PUSHJ P,OUTCH
	MOVE T2,[POINT 7,MSLASH]
	PUSHJ P,PSTR
	MOVE T1,ACS(I)
	PUSHJ P,POCT
	MOVE T2,[POINT 7,MGAP]
	PUSHJ P,PSTR
	CAIGE I,4
	 AOJA I,DONE2
	PUSHJ P,CRLF
	MOVE A,ACS+1
	MOVE B,ACS+2
	MOVE C,ACS+3
	MOVE D,ACS+4
DONE1:	JRST 4,@CELL

; ---- without DDT: check everything

START:	MOVE P,[IOWD 100,STACK]
	MOVE T2,[POINT 7,MHEAD]
	PUSHJ P,PSTR

	MOVE T2,[POINT 7,MLIK]
	PUSHJ P,PSTR
	MOVEI T1,.+4
	MOVEM T1,CONT
	MOVE A,[XWD 5,3]
	JRST LIK.
	MOVE T1,A
	PUSHJ P,POCTNL

	MOVE T2,[POINT 7,MMIT]
	PUSHJ P,PSTR
	MOVEI T1,.+4
	MOVEM T1,CONT
	MOVEI A,10
	JRST PTR.
	MOVE T1,A
	PUSHJ P,POCT
	MOVE T2,[POINT 7,MAOB]
	PUSHJ P,PSTR
	SETZ T1,
	ADDI T1,1			; count the words it covers
	AOBJN A,.-1
	PUSHJ P,PDEC
	PUSHJ P,CRLF

	MOVE T2,[POINT 7,MEXCH]
	PUSHJ P,PSTR
	MOVEI T1,.+3
	MOVEM T1,CONT
	JRST SWAP.
	MOVE T1,LOC1
	PUSHJ P,PDEC
	MOVEI T1,40
	PUSHJ P,OUTCH
	MOVE T1,LOC2
	PUSHJ P,PDEC
	PUSHJ P,CRLF

	MOVE T2,[POINT 7,MTRCE]
	PUSHJ P,PSTR
	MOVEI T1,.+4
	MOVEM T1,CONT
	MOVEI A,4
	JRST BITS.
	MOVE T1,A
	PUSHJ P,PDEC
	PUSHJ P,CRLF

	MOVE T2,[POINT 7,MROT]
	PUSHJ P,PSTR
	MOVEI T1,.+6
	MOVEM T1,CONT
	MOVE A,[XWD 111111,222222]
	MOVE B,[XWD 333333,444444]
	MOVE C,[XWD 555555,666666]
	JRST ROT3.
	MOVE T1,A
	PUSHJ P,POCT
	MOVEI T1,40
	PUSHJ P,OUTCH
	MOVE T1,B
	PUSHJ P,POCT
	MOVEI T1,40
	PUSHJ P,OUTCH
	MOVE T1,C
	PUSHJ P,POCTNL

	MOVE T2,[POINT 7,MEVEN]
	PUSHJ P,PSTR
	MOVEI T1,EVEN2
	MOVEM T1,CONT
	SETZB I,ERR
EVEN1:	MOVE A,I
	JRST EVEN.
EVEN2:	ANDI B,377			; the character is the low 8 bits
	MOVE T1,I
	PUSHJ P,POPC
	MOVE T2,I
	TRNE T1,1
	 IORI T2,200
	CAME B,T2
	 ADDI ERR,1
	ADDI I,1
	CAIGE I,200
	 JRST EVEN1
	PUSHJ P,REPORT

	MOVE T2,[POINT 7,MODD]
	PUSHJ P,PSTR
	MOVEI T1,ODD2
	MOVEM T1,CONT
	SETZB I,ERR
ODD1:	MOVE A,I
	JRST ODD.
ODD2:	ANDI B,377
	MOVE T1,I
	PUSHJ P,POPC
	MOVE T2,I
	TRNN T1,1
	 IORI T2,200
	CAME B,T2
	 ADDI ERR,1
	ADDI I,1
	CAIGE I,200
	 JRST ODD1
	PUSHJ P,REPORT

	MOVE T2,[POINT 7,MNINE]
	PUSHJ P,PSTR
	MOVEI T1,NINE2
	MOVEM T1,CONT
	SETZB I,ERR
NINE1:	MOVE A,I
	JRST NINE.
NINE2:	MOVE T1,I
	PUSHJ P,POPC
	CAME B,T1
	 ADDI ERR,1
	ADDI I,1
	CAIGE I,1000
	 JRST NINE1
	PUSHJ P,REPORT

	MOVE T2,[POINT 7,MREV6]
	PUSHJ P,PSTR
	MOVEI T1,REV62
	MOVEM T1,CONT
	SETZB I,ERR
REV61:	MOVE A,I
	JRST REV6.
REV62:	MOVE T1,I
	MOVEI T2,6
	PUSHJ P,REV
	CAME B,T1
	 ADDI ERR,1
	ADDI I,1
	CAIGE I,100
	 JRST REV61
	PUSHJ P,REPORT

	MOVE T2,[POINT 7,MREV7]
	PUSHJ P,PSTR
	MOVEI T1,REV72
	MOVEM T1,CONT
	SETZB I,ERR
REV71:	MOVE A,I
	JRST REV7.
REV72:	MOVE T1,I
	MOVEI T2,7
	PUSHJ P,REV
	CAME B,T1
	 ADDI ERR,1
	ADDI I,1
	CAIGE I,200
	 JRST REV71
	PUSHJ P,REPORT

	MOVE T2,[POINT 7,MREV8]
	PUSHJ P,PSTR
	MOVEI T1,REV82
	MOVEM T1,CONT
	SETZB I,ERR
REV81:	MOVE A,I
	JRST REV8.
REV82:	MOVE T1,I
	MOVEI T2,10
	PUSHJ P,REV
	CAME B,T1
	 ADDI ERR,1
	ADDI I,1
	CAIGE I,400
	 JRST REV81
	PUSHJ P,REPORT

	MOVE T2,[POINT 7,MONES]
	PUSHJ P,PSTR
	MOVEI T1,ONES2
	MOVEM T1,CONT
	SETZB I,ERR
	SETZ D,
ONES1:	MOVE A,D
	JRST ONES.
ONES2:	MOVE T1,D
	PUSHJ P,POPC
	CAME B,T1
	 ADDI ERR,1
	ROT D,7				; next test word: some of everything
	ADD D,[XWD 123456,701234]
	TRNN I,37
	 SETCA D,
	ADDI I,1
	CAIGE I,10000
	 JRST ONES1
	PUSHJ P,REPORT

	MOVE T2,[POINT 7,MNEXT]
	PUSHJ P,PSTR
	MOVEI T1,NEXT3
	MOVEM T1,CONT
	SETZB I,ERR
	MOVEI A,7
NEXT1:	MOVE N,A			; the slow way: count up until it fits
NEXT2:	ADDI N,1
	MOVE T1,N
	PUSHJ P,POPC
	CAIE T1,3
	 JRST NEXT2
	JRST NEXT.
NEXT3:	CAME A,N
	 ADDI ERR,1
	CAIL I,14
	 JRST NEXT4
	MOVE T1,A
	PUSHJ P,POCTS
	MOVEI T1,40
	PUSHJ P,OUTCH
NEXT4:	ADDI I,1
	CAIGE I,1000
	 JRST NEXT1
	MOVE T2,[POINT 7,MDOTS]
	PUSHJ P,PSTR
	PUSHJ P,REPORT

	; sines, cosines and a logarithm, to compare with a table
	MOVE T2,[POINT 7,MSIN]
	PUSHJ P,PSTR
	MOVEI T1,SIN2
	MOVEM T1,CONT
	SETZ I,
SIN3:	MOVE A,ARGS(I)
	JRST SIN.
SIN2:	MOVE T1,A
	PUSHJ P,PFLT
	MOVEI T1,40
	PUSHJ P,OUTCH
	ADDI I,1
	CAIGE I,4
	 JRST SIN3
	MOVE T2,[POINT 7,MCOS]
	PUSHJ P,PSTR
	MOVEI T1,.+4
	MOVEM T1,CONT
	MOVE A,ARGS+1
	JRST COS.
	MOVE T1,A
	PUSHJ P,PFLT
	MOVE T2,[POINT 7,MLOG]
	PUSHJ P,PSTR
	MOVEI T1,.+4
	MOVEM T1,CONT
	MOVE A,[204500000000]
	JRST LOG2.
	MOVE T1,A
	PUSHJ P,PFLT
	PUSHJ P,CRLF

	MOVE T2,[POINT 7,MMUNCH]
	PUSHJ P,PSTR
	MOVEI T1,.+3
	MOVEM T1,CONT
	JRST MUNCH.
	MOVE T2,[POINT 7,MCIRC]
	PUSHJ P,PSTR
	MOVEI T1,.+3
	MOVEM T1,CONT
	JRST CIRC.
	SETZ S1,
	UUO1 S1,EXIT

; ---- the slow ways

; number of ones in T1
POPC:	SETZ T3,
POPC1:	JUMPE T1,POPC2
	TRNE T1,1
	 ADDI T3,1
	LSH T1,-1
	JRST POPC1
POPC2:	MOVE T1,T3
	POPJ P,

; reverse the low T2 bits of T1
REV:	SETZ T3,
REV1:	LSH T3,1
	TRNE T1,1
	 IORI T3,1
	LSH T1,-1
	SOJG T2,REV1
	MOVE T1,T3
	POPJ P,

; ---- the screen

CLEAR:	MOVE T1,[XWD SCREEN,SCREEN+1]
	SETZM SCREEN
	BLT T1,SCREEN+3777
	POPJ P,

; set the point x=T1 (0-77), y=T2 (0-37), if it is on the screen
PLOT:	TRNN T1,777700
	TRNE T2,777740
	 POPJ P,
	LSH T2,6
	ADD T2,T1
	SETOM SCREEN(T2)
	POPJ P,

SHOW:	SETZ T2,
SHOW1:	MOVEI T1,40
	SKIPE SCREEN(T2)
	 MOVEI T1,43
	PUSHJ P,OUTCH
	ADDI T2,1
	TRNE T2,77
	 JRST SHOW1
	PUSHJ P,CRLF
	CAIGE T2,4000
	 JRST SHOW1
	POPJ P,

; ---- typing

REPORT:	MOVE T1,I
	PUSHJ P,PDEC
	MOVE T2,[POINT 7,MCASES]
	PUSHJ P,PSTR
	MOVE T1,ERR
	PUSHJ P,PDEC
	MOVE T2,[POINT 7,MWRONG]
	JRST PSTR

OUTCH:	MOVEM T1,CHBUF
	MOVEI S1,1
	MOVE S2,[XWD 070700,CHBUF]
	MOVEI S3,1
	UUO1 S1,WRITE
	 JFCL
	POPJ P,

CRLF:	MOVEI T1,12
	JRST OUTCH

PSTR:	ILDB T1,T2
	JUMPE T1,PSTR1
	PUSHJ P,OUTCH
	JRST PSTR
PSTR1:	POPJ P,

; T1 in decimal
PDEC:	IDIVI T1,12
	PUSH P,T2
	SKIPE T1
	 PUSHJ P,PDEC
	POP P,T1
	ADDI T1,60
	JRST OUTCH

; T1, a floating point number, with six decimals
PFLT:	JUMPGE T1,PFLT1
	MOVNS T1
	PUSH P,T1
	MOVEI T1,55
	PUSHJ P,OUTCH
	POP P,T1
PFLT1:	FMPR T1,[224750220000]		; a million
	FADR T1,[200400000000]		; and a half
	MULI T1,400			; the classic way to fix:
	TSC T1,T1			; exponent in T1, fraction in T2
	ASH T2,-243(T1)
	MOVE T1,T2
	IDIV T1,[3641100]
	PUSH P,T2
	PUSHJ P,PDEC
	MOVEI T1,56
	PUSHJ P,OUTCH
	POP P,T1
	MOVE T3,[303240]
PFLT2:	IDIV T1,T3
	ADDI T1,60
	PUSHJ P,OUTCH
	MOVE T1,T2
	IDIVI T3,12
	JUMPN T3,PFLT2
	POPJ P,

; T1 as left,,right in octal
POCTNL:	PUSHJ P,POCT
	JRST CRLF
POCT:	MOVE T2,T1
	MOVEI T3,14
POCT1:	SETZ T1,
	LSHC T1,3
	ADDI T1,60
	PUSHJ P,OUTCH
	CAIE T3,7
	 JRST POCT2
	MOVEI T1,54
	PUSHJ P,OUTCH
	PUSHJ P,OUTCH
POCT2:	SOJG T3,POCT1
	POPJ P,

; T1 in octal, no leading zeros
POCTS:	IDIVI T1,10
	PUSH P,T2
	SKIPE T1
	 PUSHJ P,POCTS
	POP P,T1
	ADDI T1,60
	JRST OUTCH

ARGS:	200400000000			; .5
	201400000000			; 1
	202400000000			; 2
	202600000000			; 3
CELL:	EXP GO
CONT:	EXP DONE1
ACS:	BLOCK 5
CHBUF:	0

MHEAD:	ASCIZ \HAKMEM programming hacks on a PDP-10

\
MLIK:	ASCIZ \5,,3 with the right half taken from the left: \
MMIT:	ASCIZ \AOBJN pointer for 8 words: \
MAOB:	ASCIZ \, which counts \
MEXCH:	ASCIZ \1 and 2 exchanged: \
MTRCE:	ASCIZ \4 with bits 4 and 10 swapped: \
MROT:	ASCIZ \three ACs rotated 18: \
MEVEN:	ASCIZ \even parity on 7 bits: \
MODD:	ASCIZ \odd parity on 7 bits: \
MNINE:	ASCIZ \ones in 9 bits: \
MREV6:	ASCIZ \reverse 6 bits: \
MREV7:	ASCIZ \reverse 7 bits: \
MREV8:	ASCIZ \reverse 8 bits: \
MONES:	ASCIZ \ones in a word: \
MNEXT:	ASCIZ \next with as many ones, from 7: \
MDOTS:	ASCIZ \...
  \
MCASES:	ASCIZ \ cases, \
MWRONG:	ASCIZ \ wrong
\
MMUNCH:	ASCIZ \
munching squares, switches 1001002, after 3072 points
\
MCIRC:	ASCIZ \
Minsky's circle, epsilon 1/16
\
MSIN:	ASCIZ \sin .5 1 2 3: \
MCOS:	ASCIZ \
cos 1: \
MLOG:	ASCIZ \  log2 10: \
MAIS:	ASCIZ \A = \
MSLASH:	ASCIZ \/   \
MGAP:	ASCIZ \    \

TGO:	ASCIZ \
HAKMEM
MIT AI memo 239, February 1972: PROGRAMMING HACKS

"Numbers in this section are octal (and occasionally binary)
unless followed by a decimal point."

Each page shows an item and stops in front of its code.
  page$G   show a page          $P   run its code
  ^N       step through it      1/   look at A (B is 2, C 3, D 4)
Change the accumulators and $P again as often as you like.

  lik    subtract the right half from the left     Liknaitzky
  ptr    make an AOBJN pointer                     Mitchell
  swap   swap two locations                        Gosper
  bits   swap two bits                             Gosper
  rot3   rotate three accumulators                 Gosper, Liknaitzky
  even   even parity on 7 bits                     Gosper, Freiberg
  odd    odd parity on 7 bits                      Schroeppel
  nine   count the ones in 9 bits                  Schroeppel
  rev6   reverse 6 bits                            Schroeppel
  rev7   reverse 7 bits                            Schroeppel
  rev8   reverse 8 bits                            Schroeppel
  ones   count the ones in a word                  Gosper, Mann, Lenard, Root
  next   next number with as many one bits         Gosper
  sin    a miniature recursive sine                Gosper, Salamin, Schroeppel
  cos    and the cosine with it
  log2   logarithm to the base 2                   Gosper
  munch  munching squares                          Jackson Wright, Cohen
  circ   the circle algorithm                      Minsky

  start$G  checks every one of them against the slow way.
\

TLIK:	ASCIZ \
ITEM (Liknaitzky):
To subtract the right half of an accumulator from the left
(as in restarting an AOBJN counter):   IMUL A,[377777,,1]

A is 5,,3.
\

TPTR:	ASCIZ \
ITEM (Mitchell):
To make an AOBJN pointer when the origin is fixed
and the length is a variable in A:
	HRLOI A,-1(A)
	EQVI A,ORIGIN

A is 10.
\

TSWAP:	ASCIZ \
ITEM (Gosper):
To swap the contents of two locations in memory:
	EXCH A,LOC1
	EXCH A,LOC2
	EXCH A,LOC1
Note: LOC1 must not equal LOC2!  If this can happen,
use MOVE-EXCH-MOVEM, clobbering A.

Look at loc1/ and loc2/ before and after.
\

TBITS:	ASCIZ \
ITEM (Gosper):
To swap two bits in an accumulator:
	TRCE A,BITS
	TRCE A,BITS
	TRCE A,BITS
Note (Nelson): last TRCE never skips, and used to be
a TRC, but TRCE is less forgettable.  Also, use TLCE
or TDCE if the bits are not in the right half.

BITS is 14 here and A is 4.
\

TROT3:	ASCIZ \
ITEM (Gosper, Liknaitzky):
To rotate three consecutive accumulators N < 37. places:
	ROTC A,N
	ROT B,-N
	ROTC B,N
Thus M AC's can be ROTC'ed in 2M-3 instructions.

N is 22 here; A, B and C hold 111111,,222222 to 555555,,666666.
\

TEVEN:	ASCIZ \
ITEM (Gosper, Freiberg):
;B gets 7 bit character in A with even parity
	IMUL A,[2010040201]	;5 adjacent copies
	AND A,[21042104377]	;every 4th bit of left 4 copies + right copy
	IDIVI A,17_7		;casting out 15.'s in hexadecimal shifted 7

A is 103, the letter C.  The character is the low 8 bits of B.
\

TODD:	ASCIZ \
;odd parity on 7 bits (Schroeppel)
	IMUL A,[10040201]	;4 adjacent copies
	IOR A,[7555555400]	;leaves every 3rd bit+offset+right copy
	IDIVI A,9_7		;powers of 2^3 are +-1 mod 9
;changing 7555555400 to 27555555400 gives even parity

A is 103.  The character is the low 8 bits of B.
\

TNINE:	ASCIZ \
;if A is a 9 bit quantity, B gets number of 1's (Schroeppel)
	IMUL A,[1001001001]	;4 copies
	AND A,[42104210421]	;every 4th bit
	IDIVI A,17		;casting out 15.'s in hexadecimal

A is 525.
\

TREV6:	ASCIZ \
;if A is 6 bit quantity, B gets 6 bits reversed (Schroeppel)
	IMUL A,[2020202]	;4 copies shifted
	AND A,[104422010]	;where bits coincide with reverse repeated base 2^8
	IDIVI A,377		;casting out 2^8-1's

A is 13.
\

TREV7:	ASCIZ \
;reverse 7 bits (Schroeppel)
	IMUL A,[10004002001]	;4 copies sep by 000's base 2 (may set arith. o'flow)
	AND A,[210210210010]	;where bits coincide with reverse repeated base 2^8
	IDIVI A,377		;casting out 377's

A is 13.
\

TREV8:	ASCIZ \
;reverse 8 bits (Schroeppel)
	MUL A,[100200401002]	;5 copies in A and B
	AND B,[20420420020]	;where bits coincide with reverse repeated base 2^12
	ANDI A,41		;"
	DIVI A,1777		;casting out 2^12-1's

A is 13.
\

TONES:	ASCIZ \
ITEM (in order of one-ups-manship:
Gosper, Mann, Lenard, [Root and Mann]):
To count the ones in a PDP-6/10 word:

	LDB B,[014300,,A]	;or MOVE B,A then LSH B,-1
	AND B,[333333,,333333]
	SUB A,B
	LSH B,-1
	AND B,[333333,,333333]
	SUBB A,B   ;each octal digit is replaced by number of 1's in it
	LSH B,-3
	ADD A,B
	AND A,[070707,,070707]
	IDIVI A,77	;casting out 63.'s

These ten instructions, with constants extended, would work
on word lengths up to 62.; eleven suffice up to 254..

A is 707070,,123456.  The count comes out in B.
\

TNEXT:	ASCIZ \
ITEM (Gosper):
To get the next higher number (in A) with the same number
of 1 bits: (A, B, C, D do not have to be consecutive)
	MOVE B,A
	MOVN C,B
	AND C,B
	ADD A,C
	MOVE D,A
	XOR D,B
	LSH D,-2
	IDIVM D,C
	IOR A,C

A is 7.  Keep typing $P.
\

TSIN:	ASCIZ \
ITEM (Gosper, Salamin, Schroeppel):
A miniature (recursive) sine and cosine routine:
COS:	FADR A,[1.57079632679]	;pi/2
SIN:	MOVM B,A	;argument in A
	CAMG B,[.00017]	;<= (CUBEROOT 3) / 2^13
	POPJ P,		;sin X = X, within 27. bits
	FDVRI A,(-3.0)
	PUSHJ P,SIN	;sin -X/3
	FMPR B,B
	FSC B,2
	FADRI B,(-3.0)
	FMPRB A,B	;sin X = 4(sin -X/3)^3-3(sin -X/3)
	POPJ P,		;sin in A, sin or ABS(sin) in B

A is 1.0, which is 201400,,0.  2.0 is 202400,,0, pi is 202622,,077325.
In DDT, ; types a word as a number.
\

TCOS:	ASCIZ \
The cosine is the sine a quarter turn on:
COS:	FADR A,[1.57079632679]	;pi/2
and then SIN, on the page before.

A is 1.0.
\

TLOG2:	ASCIZ \
ITEM (Gosper):
Here is a way to get log base 2.  A and B are consecutive.
Call by PUSHJ P,LOG2 with a floating point argument in A.

LOG2:	LSHC A,-33
	MOVSI C,-201(A)
	TLC C,211000	;Speciner's bum
	MOVEI A,200	;exponent and sign sentinel
LOGL:	LSH B,-9
REPEAT 7, FMPR B,B	;moby flunderflo
	LSH B,2
	LSHC A,7
	SOJG A,LOGL	;fails on 4th try
	LSH A,-1
	FADR A,C
	POPJ P,		;answer in A

Basically, you just square seven times and use the low seven
bits of the exponent as the next seven bits of the log.

A is 10.0, which is 204500,,0.
\

TMUNCH:	ASCIZ \
ITEM (Cohen):
Another simple display program:  ("munching squares")
It is thought that this was discovered by
Jackson Wright on the RLE PDP-1 circa 1962.
	DATAI 2
	ADDB 1,2
	ROTC 2,-22
	XOR 2,1
	JRST .-4
2=X, 3=Y.  Try things like 1001002 in data switches.  This also
does interesting things with operations other than XOR,
and rotations other than -22.

The data switches are the word at switch/ and the screen shows
the first points/ points.  Change them, or the code, and $P.
\

TCIRC:	ASCIZ \
ITEM (Minsky):
Here is an elegant way to draw almost circles on
a point-plotting display.  CIRCLE ALGORITHM:
	NEW X = OLD X - EPSILON * OLD Y
	NEW Y = OLD Y + EPSILON * NEW(!) X
This makes a very round ellipse centered at the origin with its
size determined by the initial point.  EPSILON determines the
angular velocity of the circulating point, and slightly affects
the eccentricity.  If EPSILON is a power of 2, then we don't even
need multiplication, let alone square roots, sines, and cosines!

EPSILON is 2 to the minus eps/ (4 to begin with).
\

STACK:	BLOCK 100
SCREEN:	BLOCK 4000

	END START
