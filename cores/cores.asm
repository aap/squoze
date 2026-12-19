	TITLE CORES

; Cores and channels, as a document to read in DDT.
;
;	ddt cores/cores
;	toc$G		the contents
;	spawn$G		a page: what it is about, and then it stops in
;			front of the code
;	^N		steps through the code, $P runs it
;	$$V		lists the cores, 1$J looks at core 1, $J at the next
;
; Each piece of code is a "cell" that ends in JRST @CONT.  Run without
; DDT (cores/cores) the cells are run one after the other and say what
; came out.

A==1		; a call's channel is in an accumulator: here always this one,
B==2		; and its byte pointer and count here,
C==3		; when they are not in memory
S1==5		; the channel for typing, which must leave A alone
T1==10
T2==11
T3==12
P==17

; ---- the cells

; three characters from the keyboard
CALL.:	SETZ A,			; channel 0
	MOVE B,[POINT 7,BUF]	; where they go: 7 bits each
	MOVEI C,3		; how many
	.IN A,B			; the pointer and the count are at B
	 JRST FAIL		; no skip: it did not work
	JRST @CONT

; the first line of a file
NAME.:	.CALL [	SETZ
		SIXBIT /OPEN/
		MOVE FNAME	; a byte pointer to the name
		MOVEI 0		; to read
		SETZM FILE ]	; where the channel goes
	 JRST FAIL
	MOVE A,FILE
	MOVE B,[POINT 7,LINE]
	MOVEI C,15
	.IN A,B
	 JRST FAIL
	MOVEI A,1		; and out to the screen
	MOVE B,[POINT 7,LINE]
	MOVEI C,15
	.OUT A,B
	 JRST FAIL
	JRST @CONT

; a new core
SPAWN.:	.SPAWN A,
	 JRST FAIL
	MOVEM A,CH		; our channel to it
	JRST @CONT

; Our words from KID up to KIDEND go into the same places over there:
; for each one, three instructions down the channel.
BOOT.:	MOVEI T1,KID
BOOT1:	HLRZ T2,(T1)
	HRLI T2,(MOVSI 4,)	; MOVSI 4,left half
	MOVEM T2,INS
	HRRZ T2,(T1)
	HRLI T2,(HRRI 4,)	; HRRI 4,right half
	MOVEM T2,INS+1
	MOVEI T2,(T1)
	HRLI T2,(MOVEM 4,)	; MOVEM 4,where it belongs
	MOVEM T2,INS+2
	MOVE A,CH
	MOVE B,[POINT 36,INS]	; whole words
	MOVEI C,3
	.OUT A,B
	 JRST FAIL
	CAIGE T1,KIDEND-1
	 AOJA T1,BOOT1
	JRST @CONT

; The last instruction for it is a jump, to the address in ENTRY.
RUN.:	MOVE T1,ENTRY
	HRLI T1,(JRST)
	MOVEM T1,INS
	MOVE A,CH
	.OUTW A,INS		; one word, as it stands in INS
	 JRST FAIL
	JRST @CONT

; a number there, and its double back
TALK.:	MOVEI T1,25
	MOVEM T1,W
	MOVE A,CH
	.OUTW A,W		; done when the other side has taken it
	 JRST FAIL
	.INW A,W		; done when the other side has sent it
	 JRST FAIL
	MOVE A,W
	JRST @CONT

; three numbers in one .OUT, for a core that takes one at a time
WIRE.:	MOVE A,CH
	MOVE B,[POINT 36,V]
	MOVEI C,3
	.OUT A,B
	 JRST FAIL
	.INW A,W
	 JRST FAIL
	MOVE A,W
	JRST @CONT

; two channels made one
JOIN.:	MOVE A,CH		; to the core that counts
	.JOIN A,CH+1		; and to the core that adds
	 JRST FAIL
	JRST @CONT

; numbers from two cores, whichever has one, until both are through
WAIT.:	SETZM TOTAL
	MOVEI T1,2		; channels still open, listed at CH
WAIT1:	MOVE A,T1
	.WAIT A,CH		; which one can be read?  its place into A
	 JRST FAIL
	MOVE T3,A
	MOVE A,CH(T3)
	.INW A,W
	 JRST WAIT2		; nothing came: that core is through
	MOVE T2,W
	ADDM T2,TOTAL
	JRST WAIT1
WAIT2:	.CLOSE A,
	MOVE T2,CH+1		; the other one takes its place in the list
	MOVEM T2,CH(T3)
	SOJG T1,WAIT1
	MOVE A,TOTAL
	JRST @CONT

; waiting for a core that waits for us
STUCK.:	MOVE A,CH
	.INW A,W
	 JRST FAIL
	JRST @CONT

; ---- what the other cores run.  All of it, with what it needs, lies
; between KID and KIDEND, so that it can be sent as it is.

KID==.
; DOUBLE: a number comes, twice the number goes back, for ever
DOUBLE:	SETZ A,
	.INW A,KW
	 .EXIT 0		; nothing came: the channel is gone
	MOVE T1,KW
	ADDM T1,KW
	MOVEI A,1
	.OUTW A,KW
	 .EXIT 0
	JRST DOUBLE

; ADD3: three numbers come, one at a time, and their sum goes back
ADD3:	SETZM KSUM
	MOVEI T3,3
ADD3A:	SETZ A,
	.INW A,KW
	 .EXIT 0
	MOVE T1,KW
	ADDM T1,KSUM
	SOJG T3,ADD3A
	MOVEI A,1
	.OUTW A,KSUM
	 JFCL
	.EXIT 0

; COUNT: the numbers 1 to 5 go out
COUNT:	MOVEI T3,1
COUNT1:	MOVEM T3,KW
	MOVEI A,1
	.OUTW A,KW
	 .EXIT 0
	CAIGE T3,5
	 AOJA T3,COUNT1
	.EXIT 0

; SUM: add up what comes until no more does, and type the sum in
; octal on channel 2, which every core has
SUM:	SETZM KSUM
SUM1:	SETZ A,
	.INW A,KW
	 JRST SUM2
	MOVE T1,KW
	ADDM T1,KSUM
	JRST SUM1
SUM2:	MOVE T1,KSUM
	IDIVI T1,10
	ADDI T1,60
	MOVEI A,2
	.OUTW A,T1		; a character is a word too
	 JFCL
	ADDI T2,60
	.OUTW A,T2
	 JFCL
	MOVEI T1,12
	.OUTW A,T1
	 JFCL
	.EXIT 0

KW:	0
KSUM:	0
KIDEND==.

; ---- the pages
;
; Each begins JSP T3,ENTER, which sets things up and remembers the
; page: when its cell is through, the machine stops in front of the
; page, and $P shows it again.

TOC:	JSP T3,ENTER
	MOVE T2,[POINT 7,TTOC]
	PUSHJ P,PSTR
	JRST 4,TOC

CALL:	JSP T3,ENTER
	MOVE T2,[POINT 7,TCALL]
	MOVEI T1,CALL.
	JRST PAGEQ

NAME:	JSP T3,ENTER
	MOVE T2,[POINT 7,TNAME]
	MOVEI T1,NAME.
	JRST PAGEQ

SPAWN:	JSP T3,ENTER
	MOVE T2,[POINT 7,TSPAWN]
	MOVEI T1,SPAWN.
	JRST PAGEQ

BOOT:	JSP T3,ENTER
	MOVEI T3,BOOT2
	MOVEM T3,CONT
	JRST SPAWN.
BOOT2:	MOVE T2,[POINT 7,TBOOT]
	MOVEI T1,BOOT.
	JRST PAGEQ

RUN:	JSP T3,ENTER
	MOVEI T3,RUN2
	MOVEM T3,CONT
	JRST SPAWN.
RUN2:	MOVEI T3,RUN3
	MOVEM T3,CONT
	JRST BOOT.
RUN3:	MOVEI T3,DOUBLE
	MOVEM T3,ENTRY
	MOVE T2,[POINT 7,TRUN]
	MOVEI T1,RUN.
	JRST PAGEQ

TALK:	JSP T3,ENTER
	MOVEI A,DOUBLE
	PUSHJ P,MKKID
	MOVE T2,[POINT 7,TTALK]
	MOVEI T1,TALK.
	JRST PAGE

WIRE:	JSP T3,ENTER
	MOVEI A,ADD3
	PUSHJ P,MKKID
	MOVE T2,[POINT 7,TWIRE]
	MOVEI T1,WIRE.
	JRST PAGE

JOIN:	JSP T3,ENTER
	PUSHJ P,TWO
	MOVE T2,[POINT 7,TJOIN]
	MOVEI T1,JOIN.
	JRST PAGEQ

WAIT:	JSP T3,ENTER
	PUSHJ P,TWOC
	MOVE T2,[POINT 7,TWAIT]
	MOVEI T1,WAIT.
	JRST PAGE

STUCK:	JSP T3,ENTER
	MOVEI A,SUM
	PUSHJ P,MKKID
	MOVE T2,[POINT 7,TSTUCK]
	MOVEI T1,STUCK.
	JRST PAGEQ

; T3 is behind the page's first instruction
ENTER:	MOVE P,[IOWD 100,STACK]
	MOVEI T1,-1(T3)
	MOVEM T1,AGAIN
	MOVEM T3,ENTRET
	PUSHJ P,FRESH
	JRST @ENTRET

; a core that counts on CH and one that adds on CH+1
TWO:	MOVEI A,SUM
	PUSHJ P,MKKID
	MOVE T1,CH
	MOVEM T1,CH+1
	MOVEI A,COUNT
	JRST MKKID

; two cores that count, on CH and CH+1
TWOC:	MOVEI A,COUNT
	PUSHJ P,MKKID
	MOVE T1,CH
	MOVEM T1,CH+1
	MOVEI A,COUNT
	JRST MKKID

; The page's words are typed and the machine stops in front of the cell.
; PAGE is for a cell that leaves something to show in 1.
PAGE:	SKIPA T3,[DONE]
PAGEQ:	 MOVEI T3,DONEQ
	MOVEM T1,CELL
	MOVEM T3,CONT
	PUSHJ P,PSTR
	JRST 4,@CELL

DONEQ:	MOVE T2,[POINT 7,MDONEQ]
	PUSHJ P,PSTR
	JRST 4,@AGAIN

; The cell is through: what is in 1, and stop in front of it again.
DONE:	MOVEM A,SAVA
	MOVE T2,[POINT 7,MDONE]
	PUSHJ P,PSTR
	MOVE T1,SAVA
	PUSHJ P,POCT
	PUSHJ P,CRLF
	MOVE T2,[POINT 7,MAGAIN]
	PUSHJ P,PSTR
	MOVE A,SAVA
	JRST 4,@AGAIN

FAIL:	MOVE T2,[POINT 7,MFAIL]
	PUSHJ P,PSTR
	JRST 4,@AGAIN

; A core running the code at the address in A; the channel is in CH.
; The cells are used for it, each coming back here.
MKKID:	MOVEM A,ENTRY
	MOVE T3,CONT
	MOVEM T3,SAVC
	MOVEI T3,MK1
	MOVEM T3,CONT
	JRST SPAWN.
MK1:	MOVEI T3,MK2
	MOVEM T3,CONT
	JRST BOOT.
MK2:	MOVEI T3,MK3
	MOVEM T3,CONT
	JRST RUN.
MK3:	MOVE T3,SAVC
	MOVEM T3,CONT
	POPJ P,

; Begin again: the channels to the cores of the page before are
; closed, which is the end of those cores.
FRESH:	MOVEI T1,3
FRESH1:	MOVE A,T1
	.CLOSE A,
	CAIGE T1,37
	 AOJA T1,FRESH1
	POPJ P,

; ---- without DDT: every cell in turn

START:	MOVE P,[IOWD 100,STACK]
	MOVE T2,[POINT 7,NNAME]
	PUSHJ P,PSTR
	MOVEI T3,ST0
	MOVEM T3,CONT
	JRST NAME.
ST0:	PUSHJ P,FRESH

	MOVEI A,DOUBLE
	PUSHJ P,MKKID
	MOVEI T3,ST1
	MOVEM T3,CONT
	JRST TALK.
ST1:	MOVE T2,[POINT 7,NTALK]
	PUSHJ P,SAY
	PUSHJ P,FRESH

	MOVEI A,ADD3
	PUSHJ P,MKKID
	MOVEI T3,ST2
	MOVEM T3,CONT
	JRST WIRE.
ST2:	MOVE T2,[POINT 7,NWIRE]
	PUSHJ P,SAY
	PUSHJ P,FRESH

	PUSHJ P,TWOC
	MOVEI T3,ST3
	MOVEM T3,CONT
	JRST WAIT.
ST3:	MOVE T2,[POINT 7,NWAIT]
	PUSHJ P,SAY
	PUSHJ P,FRESH

	MOVE T2,[POINT 7,NJOIN]
	PUSHJ P,PSTR
	PUSHJ P,TWO
	MOVEI T3,ST4
	MOVEM T3,CONT
	JRST JOIN.
ST4:	.EXIT 0			; the two go on without us

; a name and what is in 1
SAY:	MOVEM A,SAVA
	PUSHJ P,PSTR
	MOVE T1,SAVA
	PUSHJ P,POCT
	JRST CRLF

; ---- typing

; the text T2 points at
PSTR:	ILDB T1,T2
	JUMPE T1,PSTR1
	PUSHJ P,OUTCH
	JRST PSTR
PSTR1:	POPJ P,

CRLF:	MOVEI T1,12
OUTCH:	MOVEM T1,CHR
	MOVEI S1,1
	.OUTW S1,CHR
	 JFCL
	POPJ P,

; T1 in octal
POCT:	IDIVI T1,10
	HRLM T2,(P)
	SKIPE T1
	 PUSHJ P,POCT
	HLRZ T1,(P)
	ADDI T1,60
	JRST OUTCH

CH:	0		; our channel to the last core made
	0		; and to the one before it
CELL:	0
CONT:	0
AGAIN:	TOC
ENTRET:	0
ENTRY:	0
SAVA:	0
SAVC:	0
CHR:	0
W:	0
TOTAL:	0
FILE:	0
FNAME:	POINT 7,[ASCIZ ~cores/cores.asm~]
V:	1
	2
	3
INS:	BLOCK 3
BUF:	BLOCK 2
LINE:	BLOCK 4
STACK:	BLOCK 100

MDONE:	ASCIZ ~1/   ~
MDONEQ:	ASCIZ ~done.  $P shows this page again.
~
MAGAIN:	ASCIZ ~$P shows this page again.
~
MFAIL:	ASCIZ ~the call did not skip
~
NNAME:	ASCIZ ~name: this file begins ~
NTALK:	ASCIZ ~talk: twice 25 is ~
NWIRE:	ASCIZ ~wire: 1+2+3 is ~
NWAIT:	ASCIZ ~wait: twice 1 to 5 is ~
NJOIN:	ASCIZ ~join: the sum the adder types is ~

TTOC:	ASCIZ ~
CORES AND CHANNELS

A core is a PDP-10 with a memory of its own.  It can make other
cores, and what joins two cores is a channel.  Each page here is a
few words and a few instructions; name$G shows a page and stops in
front of its instructions, ^N steps through them, $P runs them.

  call    a call, and what waiting is
  name    asking for something by name
  spawn   a new core
  boot    putting a program into it
  run     starting it
  talk    a word there and a word back
  wire    what a channel carries
  join    two cores left to each other
  wait    the first of several
  stuck   everybody waits

$$V lists the cores.  We are core 0.  1$J turns to core 1: what you
examine, step and run from then on is that one, and DDT says 1: in
front of where it stands.  $J alone goes on to the next one, and
0$J comes back.  While you step one core, the others run freely.
~

TCALL:	ASCIZ ~
CALL

A core speaks to the world outside it by channels, which it knows by
small numbers.  0, 1 and 2 are there from the start; for a program
you start yourself they are the keyboard and the screen.

	.IN ac,E	.OUT ac,E

The channel is in the accumulator.  At E are two words: a byte
pointer, which says where the things go and how wide they are, and a
count.  Both move along as the call goes, and it skips when it is
through.  E can be in memory, or two more accumulators as here:

	CALL.:	SETZ A,			channel 0
		MOVE B,[POINT 7,BUF]
		MOVEI C,3		three characters
		.IN A,B

Do $P and then, before you type anything, ^Z.  You are back here and
the machine stands at the .IN: not in it.  A call that has to wait
has not begun.  3/ says 3.  $P again, type one letter and return,
^Z: now 3/ says 1 (the return was the second) and the pointer in 2
has moved on.  $P and one more letter and return finish it.

If the other end of a channel is gone, .IN skips all the same and
the count says what is missing.

For one thing at a time there is a shorter pair,

	.INW ac,E	.OUTW ac,E

which move the word at E itself and need no pointer.  .INW skips if
a word came.  Most of the pages after this one use them.
~

TNAME:	ASCIZ ~
NAME

.IN and .OUT, and the few like them that you will meet on the next
pages, are what a core does with its own channels.  Everything else
it asks for, by name, and the asking has one form:

	NAME.:	.CALL [	SETZ
			SIXBIT /OPEN/
			MOVE FNAME	a byte pointer to the name
			MOVEI 0		to read
			SETZM FILE ]	where the channel goes

This is how ITS does it.  Each word after the name is an argument,
written as an instruction so that it reads well: MOVE x is the value
at x, MOVEI n is n itself, MOVEM x is a place for a result, and the
last one has SETZ where the others have MOVE.  It skips if it
worked.  What OPEN gives is a channel like any other, and the cell
goes on to read thirteen characters from it and type them.

OPEN, TIME, SLEEP and ARG are there now.  A call by name need not be
answered by the machine the core runs on.
~

TSPAWN:	ASCIZ ~
SPAWN

	SPAWN.:	.SPAWN A,
		MOVEM A,CH

makes a core and puts a channel to it in A.

  ^N          over the .SPAWN
  $$V         there are two cores now; 1 says <0, it waits to read
              from core 0, which is us
  1$J         look at it
  20/  ^J ^J  it is empty but for six words:

	20	SETZ 1,		channel 0, which is us
	21	.INW 1,23	a word from there, into 23
	22	 .EXIT 0	(nothing came)
	23	0		the word: it is executed where it lies
	24	JRST 20
	25	JRST 20		(if it skipped)

  0$J         back to us

It reads a word and executes it, over and over.  This is how a
PDP-6 with nothing in it was loaded from paper tape at MIT.  What we
send it is instructions.
~

TBOOT:	ASCIZ ~
BOOT

There is a new core at the other end of CH, waiting for words to
execute.  To put a word into its memory we send three:

	MOVSI 4,left half
	HRRI 4,right half
	MOVEM 4,address

and the cell does that for every word from KID to KIDEND, which is
the code the other cores of this document run:

	BOOT.:	MOVEI T1,KID
	BOOT1:	HLRZ T2,(T1)
		HRLI T2,(MOVSI 4,)
		MOVEM T2,INS
		...
		MOVE A,CH
		MOVE B,[POINT 36,INS]	whole words
		MOVEI C,3
		.OUT A,B
		CAIGE T1,KIDEND-1
		 AOJA T1,BOOT1

  ^N          until you stand at the .OUT, and once more: the first
              three instructions have gone out
  1$J  4/     the other core has executed them: the word is in 4
  DOUBLE/     and in its place
  ^N          you can step that core too: .INW, then what came
  0$J  $P     back to us, and the rest goes out
  1$J  DOUBLE/   the same words as DOUBLE/ here
  0$J

The loader over there is still waiting for more.  Mind which core
you are looking at when you ask for a page: name$G starts the core
you are looking at, and the pages are ours, core 0's.
~

TRUN:	ASCIZ ~
RUN

The code is over there now.  The last thing to send is a jump:

	RUN.:	MOVE T1,ENTRY		the address, DOUBLE
		HRLI T1,(JRST)
		MOVEM T1,INS
		MOVE A,CH
		.OUTW A,INS

  $$V    core 1 is at 21, in the loader
  $P
  $$V    now it is in DOUBLE, waiting to read from us, on the same
         channel its program came down

Since what we send is any instruction at all, a core that has not
been started can also be looked at and changed from outside: send it
an .OUTW and it sends back a word of its memory.
~

TTALK:	ASCIZ ~
TALK

Core 1 runs DOUBLE:

	DOUBLE:	SETZ A,
		.INW A,KW	a number from us
		 .EXIT 0
		MOVE T1,KW
		ADDM T1,KW	twice that
		MOVEI A,1
		.OUTW A,KW	back to us
		 .EXIT 0
		JRST DOUBLE

and this is us:

	TALK.:	MOVEI T1,25
		MOVEM T1,W
		MOVE A,CH
		.OUTW A,W
		.INW A,W

There is no buffer anywhere.  The .OUTW is done when the other core
has taken the word, out of our memory into its own, and the .INW
when it has sent one.  Whoever is first waits for the other.

  $P     1/ should say 52

To see the waiting, take the other core's place before you do $P:
1$J, and ^N.  It stands at its .INW however often you step it.
0$J, and ^N until our .OUTW is behind us; 1$J again, and ^N now
goes on.  (Core 0, which you are no longer holding, finishes the
cell meanwhile and types its 52.)  Come back with 0$J.
~

TWIRE:	ASCIZ ~
WIRE

A channel is a wire and not a mail box.  An .OUT of three is done
when three have been taken; an .INW takes one.  The two sides need
not agree on how they cut it up.

Core 1 runs ADD3: three times it reads one number, then it writes
their sum.  We write all three at once:

	WIRE.:	MOVE A,CH
		MOVE B,[POINT 36,V]	V: 1, 2, 3
		MOVEI C,3
		.OUT A,B
		.INW A,W

  ^N four times    to the .OUT and once into it
  3/               the count has gone down from 3 as the other core
                   took them; at 0 the .OUT is through
  $P               1/ should say 6

What goes over the wire is numbers.  Each side says with its byte
pointer how wide they are, so a core could send characters to one
that reads words.
~

TJOIN:	ASCIZ ~
JOIN

There are three cores now.  $$V shows them:

  core 1  runs SUM: it reads numbers until no more come, then types
          their sum.  It waits to read from us (<0).
  core 2  runs COUNT: it writes the numbers 1 to 5.  It waits to
          write to us (>0).

We hold a channel to each: CH goes to the one that counts, CH+1 to
the one that adds.  We could read from the one and write to the
other.  Or:

	JOIN.:	MOVE A,CH
		.JOIN A,CH+1

which makes one channel of the two.  Its ends are the far ends of
the two we had, so core 2 now writes to core 1, and we are out of it.

  $P     the adder types 17, which is fifteen
  $$V    both are done (-)
~

TWAIT:	ASCIZ ~
WAIT

Cores 1 and 2 both run COUNT: each wants to write 1 to 5 to us, on
CH and CH+1.  If we read from one, the other waits; and we do not
know which one will have something first.

	WAIT1:	MOVE A,T1	how many channels: 2 at first
		.WAIT A,CH	the list of them begins at CH
		MOVE T3,A	it says which one: 0 or 1
		MOVE A,CH(T3)
		.INW A,W

.WAIT looks at a list of channels and puts into A the place of the
first one that can be read without waiting.  If none can, it waits.
A channel whose other end is gone counts as one that can be read:
the .INW then does not skip, and the cell drops it from the list.

  ^N   step through the loop once or twice and watch 1/ after .WAIT
  $P   to the end: 1/ should say 36, twice 1+2+3+4+5
~

TSTUCK:	ASCIZ ~
STUCK

Core 1 runs SUM: it reads from us until we close the channel.  And
we read from it:

	STUCK.:	MOVE A,CH
		.INW A,W

  $P     DDT says that everybody waits
  $$V    core 0 has <1 and core 1 has <0: each waits to read from
         the other, and each stands in front of its call

Nothing is lost.  To get out, close our end.  Accumulator 1 still
has the channel, so

  .CLOSE 1,$X    executes that instruction here
  $P             and core 1, which has waited for this, goes on:
                 it types its sum, 00, and is done.  Our own .INW
                 does not skip, its channel being gone.
~

	END START
