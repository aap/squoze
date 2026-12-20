TITLE META

; The META II machine of Val Schorre (1964), as PDP-10 instructions.
;
; A compiler written in META II is a list of orders for a machine made
; to recognize text and write text.  Here the orders are instructions:
; the few that only jump are the PDP-10's own, and the rest are its
; unimplemented operations 001 to 016, which trap to location 41 and
; are done below.  So what a META II compiler writes is assembled by
; as10 as it stands, together with this file:
;
;	as10 valgol1 meta/m2mach.s valgol1.s
;
; and the result is a compiler that reads its language from the
; standard input and writes orders for whatever machine its language
; was described for.
;
; The compiled orders come last, after `first'; their first word is
; where to begin (ADR).
;
; An identifier copied to the output gets a $ in front.  The names of
; rules, and the names in the programs a compiler translates, are
; then never those of the assembler's own instructions, whatever a
; syntax or a program calls its things: BLOCK, EXP, ADD.

; the orders that are instructions already
B==254000000000		; JRST: branch
BT==326040000000	; JUMPN sw,: branch if true
BF==322040000000	; JUMPE sw,: branch if false
SET==201040000001	; MOVEI sw,1: true
ADR==0			; the address alone

; and those done here
TST==1000000000		; TST [ASCIZ 'text']: the text, after blanks
ID==2000000000		; an identifier
NUM==3000000000		; a number
SR==4000000000		; a string in quotes
CLL==5000000000		; call a rule
R==6000000000		; return from one
BE==7000000000		; false here is an error
CL==10000000000		; CL [ASCIZ 'text']: copy it to the output
CI==11000000000		; copy what was last recognized
GN1==12000000000	; the rule's first label, made when first wanted
GN2==13000000000	; and its second
LB==14000000000		; what follows is a label
OUT==15000000000	; the line is done

sw==1		; the switch: true or false
t==2
c==3
d==4
e==5		; what an order points at
ip==6		; the input: a byte pointer to before the next character
op==7		; the output line
st==10		; the stack: two labels and the way back, for every call

	LOC 41
	JSR uuoh

	LOC 100
go:	MOVE t,[POINT 7,inbuf]	; all of the input, and a zero after it
	MOVEM t,iobp
	MOVEI t,insize*5-1
	MOVEM t,iocn
	SETZ t,
	.IN t,iobp
	 JFCL
	SETZ t,
	IDPB t,iobp
	MOVE ip,[POINT 7,inbuf]
	MOVE op,[POINT 7,obuf,6]
	MOVEI st,stack
	SETZM 0(st)
	SETZM 1(st)
	MOVEI t,done
	MOVEM t,2(st)
	MOVEI sw,0
	JRST @first

done:	.EXIT 0

uuoh:	0
	LDB t,[POINT 9,40,8]
	HRRZ e,40
	JRST @disp-1(t)
disp:	tst
	id
	num
	sr
	cll
	ret
	be
	cl
	ci
	gn1
	gn2
	lb
	out

tst:	JSP 16,sk
	HRLI e,440700
	MOVE t,ip
tst1:	ILDB c,e
	JUMPE c,yes
	ILDB d,t
	CAMN c,d
	 JRST tst1
no:	MOVEI sw,0
	JRST @uuoh
yes:	MOVE ip,t
	MOVEI sw,1
	JRST @uuoh

;  blanks do not count
sk:	MOVE t,ip
	ILDB c,t
	CAIN c,40
	 JRST sk1
	CAIN c,11
	 JRST sk1
	CAIN c,12
	 JRST sk1
	CAIE c,15
	 JRST (16)
sk1:	MOVE ip,t
	JRST sk

; is c a letter (skips), is it a digit (skips)
letter:	CAIG c,132	; Z
	CAIGE c,101	; A
	 JRST .+2
	JRST 1(16)
	CAIG c,172	; z
	CAIGE c,141	; a
	 JRST (16)
	JRST 1(16)
digit:	CAIG c,71	; 9
	CAIGE c,60	; 0
	 JRST (16)
	JRST 1(16)

id:	JSP 16,sk
	MOVE t,ip
	ILDB c,t
	JSP 16,letter
	 JRST no
	MOVE d,[POINT 7,token]
	MOVEI e,44	; the $ that marks a name
	IDPB e,d
id1:	IDPB c,d
	MOVE ip,t
	ILDB c,t
	JSP 16,letter
	 JRST .+2
	JRST id1
	JSP 16,digit
	 JRST tokend
	JRST id1
tokend:	SETZ c,
	IDPB c,d
	MOVEI sw,1
	JRST @uuoh

num:	JSP 16,sk
	MOVE t,ip
	ILDB c,t
	JSP 16,digit
	 JRST no
	MOVE d,[POINT 7,token]
num1:	IDPB c,d
	MOVE ip,t
	ILDB c,t
	JSP 16,digit
	 JRST num2
	JRST num1
; a point belongs to the number if a digit comes after it
num2:	CAIE c,56
	 JRST tokend
	MOVE e,t
	ILDB e,e
	CAIG e,71
	CAIGE e,60
	 JRST tokend
	JRST num1

; a string keeps its quotes, for the assembler wants them too
sr:	JSP 16,sk
	MOVE t,ip
	ILDB c,t
	CAIE c,47
	 JRST no
	MOVE d,[POINT 7,token]
sr1:	IDPB c,d
	ILDB c,t
	JUMPE c,no
	CAIE c,47
	 JRST sr1
	IDPB c,d
	MOVE ip,t
	JRST tokend

cll:	ADDI st,3
	SETZM 0(st)
	SETZM 1(st)
	HRRZ t,uuoh
	MOVEM t,2(st)
	JRST (e)

ret:	MOVE t,2(st)
	SUBI st,3
	JRST (t)

be:	JUMPN sw,@uuoh
	MOVEI d,2
	.OUT d,errm
	 JFCL
	; what is left of the line it stopped in
	MOVEI d,2
be1:	ILDB c,ip
	JUMPE c,be2
	CAIN c,12
	 JRST be2
	MOVEM c,chr
	.OUTW d,chr
	 JFCL
	JRST be1
be2:	MOVEI c,12
	MOVEM c,chr
	.OUTW d,chr
	 JFCL
	.EXIT 1
errm:	POINT 7,[ASCIZ /?syntax, before: /]
	21

cl:	HRLI e,440700
cl1:	ILDB c,e
	JUMPE c,@uuoh
	IDPB c,op
	JRST cl1

ci:	MOVE e,[POINT 7,token]
	JRST cl1

gn1:	JSP 16,gn
	JRST @uuoh
gn2:	ADDI st,1	; the second label is the first of the next word
	JSP 16,gn
	SUBI st,1
	JRST @uuoh
; the label of the cell at (st), made now if there is none: %n
gn:	SKIPE t,0(st)
	 JRST gn4
	AOS t,labels
	MOVEM t,0(st)
gn4:	MOVEI c,45	; %
	IDPB c,op
	MOVEI e,0	; the digits, the last first
gn5:	IDIVI t,12
	ADDI c,60
	LSH e,7
	IOR e,c
	JUMPN t,gn5
gn6:	LDB c,[POINT 7,e,35]
	IDPB c,op
	LSH e,-7
	JUMPN e,gn6
	JRST (16)

lb:	SETOM label
	JRST @uuoh

; a line: a label from the margin and with a colon, or an order after
; a tab
out:	MOVE t,[POINT 7,obuf]
	SKIPN label
	 JRST out1
	MOVEI c,72	; a colon
	IDPB c,op
	MOVE t,[POINT 7,obuf,6]
out1:	MOVEI c,12
	IDPB c,op
	MOVEM t,iobp
	; how many: from t to op
	SETZ d,
out2:	CAMN t,op
	 JRST out3
	IBP t
	AOJA d,out2
out3:	MOVEM d,iocn
	MOVEI t,1
	.OUT t,iobp
	 JFCL
	SETZM label
	MOVE op,[POINT 7,obuf,6]
	JRST @uuoh

insize==20000
label:	0
labels:	0
chr:	0
iobp:	0
iocn:	0
obuf:	ASCII /	/
	BLOCK 100
token:	BLOCK 100
stack:	BLOCK 3000
inbuf:	BLOCK insize
	LIT
first:
	END go
