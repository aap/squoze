TITLE GARDEN

; A zen garden.  A few stones are set down in the sand and the
; sand is raked: rings around each stone, straight lines elsewhere.
; Every seed is a different garden.
;
;	run10 garden.sav [seed]

A==1
B==2
C==3
D==4
E==5
X==6
Y==7
I==10
BEST==11
BDX==12
BDY==13
BI==14
BP==15
CNT==16
P==17

W==100		; 64 columns
H==24		; 20 rows

START:	MOVE P,[IOWD 40,STACK]

	; the seed is the first argument, or the time
	.CALL [	SETZ
		SIXBIT /ARG/
		MOVEI 1			; the first argument
		MOVE [POINT 7,LINE]	; goes here
		MOVEI 12		; ten characters of it
		SETZM C ]		; how long it was
	 JRST NOARG
	JUMPE C,NOARG
	MOVE B,[POINT 7,LINE]
	SETZ D,
DIGIT:	ILDB A,B
	CAIL A,60
	CAILE A,71
	 JRST NOARG
	IMULI D,12
	ADDI D,-60(A)
	SOJG C,DIGIT
	JRST SEEDED
NOARG:	.CALL [	SETZ
		SIXBIT /TIME/
		SETZM D ]
	 JFCL
SEEDED:	MOVEM D,SEED

	; set the stones
	MOVEI A,3
	PUSHJ P,RND
	ADDI A,2
	MOVEM A,NST
	SETZ I,
STONE:	MOVEI A,54
	PUSHJ P,RND
	ADDI A,12
	MOVEM A,SX(I)
	MOVEI A,16
	PUSHJ P,RND
	ADDI A,3
	MOVEM A,SY(I)
	MOVEI A,14
	PUSHJ P,RND
	ADDI A,3
	MOVEM A,SR(I)
	MOVEI A,6
	PUSHJ P,RND
	ADDI A,6
	MOVEM A,RR(I)
	ADDI I,1
	CAMGE I,NST
	 JRST STONE

	; rake
	PUSHJ P,BORDER
	SETZ Y,
ROW:	PUSHJ P,LBEGIN
	MOVEI A,174
	PUSHJ P,PUTC
	SETZ X,
COL:	PUSHJ P,CELL
	PUSHJ P,PUTC
	ADDI X,1
	CAIGE X,W
	 JRST COL
	MOVEI A,174
	PUSHJ P,PUTC
	PUSHJ P,LEND
	ADDI Y,1
	CAIGE Y,H
	 JRST ROW
	PUSHJ P,BORDER

	; and sit
	MOVEI A,3
	PUSHJ P,RND
	MOVE B,HTAB(A)
	PUSHJ P,LBEGIN
HAIKU:	ILDB A,B
	JUMPE A,DONE
	PUSHJ P,PUTC
	JRST HAIKU
DONE:	PUSHJ P,LEND
	.EXIT 0

; What is at X,Y?  Returns a character in A.
; Rows are twice as tall as columns are wide, so dy counts double.
CELL:	MOVSI BEST,377777
	SETZ I,
CELL1:	MOVE A,X
	SUB A,SX(I)
	MOVE B,Y
	SUB B,SY(I)
	ASH B,1
	MOVE C,A
	IMUL C,C
	MOVE D,B
	IMUL D,D
	ADD C,D
	CAML C,BEST
	 JRST CELL2
	MOVE BEST,C
	MOVE BDX,A
	MOVE BDY,B
	MOVE BI,I
CELL2:	ADDI I,1
	CAMGE I,NST
	 JRST CELL1

	CAMLE BEST,SR(BI)
	 JRST SAND
	MOVEI A,100		; stone
	POPJ P,

SAND:	MOVE A,BEST
	PUSHJ P,ISQRT
	CAMLE A,RR(BI)
	 JRST RAKE
	IDIVI A,3
	JUMPN B,BLANK
	MOVM C,BDX
	MOVM D,BDY
	CAMGE C,D
	 JRST ARC
	MOVEI A,50		; left of the stone (
	SKIPL BDX
	 MOVEI A,51		; right of it )
	POPJ P,
ARC:	MOVEI A,55
	POPJ P,
BLANK:	MOVEI A,40
	POPJ P,

RAKE:	MOVEI A,40
	TRNN Y,1
	 MOVEI A,176
	POPJ P,

; integer square root of A, by taking away the odd numbers
ISQRT:	SETZ B,
	MOVEI C,1
ISQRT1:	SUB A,C
	JUMPL A,ISQRT2
	ADDI B,1
	ADDI C,2
	JRST ISQRT1
ISQRT2:	MOVE A,B
	POPJ P,

; random number below A
RND:	MOVE D,SEED
	IMUL D,MULT
	ADDI D,30071
	TLZ D,400000
	MOVEM D,SEED
	LSH D,-20
	IDIV D,A
	MOVE A,E
	POPJ P,

LBEGIN:	MOVE BP,[POINT 7,LINE]
	SETZ CNT,
	POPJ P,

PUTC:	IDPB A,BP
	ADDI CNT,1
	POPJ P,

LEND:	MOVEI A,12
	PUSHJ P,PUTC
	MOVEI A,1
	MOVE B,[POINT 7,LINE]
	MOVE C,CNT
	.OUT A,B
	 JFCL
	POPJ P,

BORDER:	PUSHJ P,LBEGIN
	MOVEI A,53
	PUSHJ P,PUTC
	MOVEI D,W
BORD1:	MOVEI A,55
	PUSHJ P,PUTC
	SOJG D,BORD1
	MOVEI A,53
	PUSHJ P,PUTC
	JRST LEND

MULT:	DEC 1103515245
SEED:	0
NST:	0
SX:	BLOCK 4
SY:	BLOCK 4
SR:	BLOCK 4
RR:	BLOCK 4

HTAB:	POINT 7,H0
	POINT 7,H1
	POINT 7,H2

H0:	ASCIZ /
    thirty-six bit sand
    rake moves a word at a time
    carry into stone
/
H1:	ASCIZ /
    accumulators
    sixteen stones in a still pond
    jump, and then return
/
H2:	ASCIZ /
    old core memory
    each ring remembers the hand
    that threaded the wire
/

LINE:	BLOCK 40
STACK:	BLOCK 40

END START
