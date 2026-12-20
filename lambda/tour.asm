TITLE TOUR

; The lambda machine as a document to read in DDT:
;
;	ddt lambda/lambda
;	toc$G
;
; A page types a few words.  One with a program then stops in front
; of the machine, with the program and its input waiting in memory
; where the machine will read them: $P runs it, ^N walks through it.
; This file is assembled in front of lambda.asm, whose memory grows
; upward from its end.

TOC:	MOVEI A,%TTOC
	SETZ T,
	JRST %PAGE
KEYS:	MOVEI A,%TKEYS
	SETZ T,
	JRST %PAGE
WHAT:	MOVEI A,%TWHAT
	SETZ T,
	JRST %PAGE
ONE:	MOVEI A,%TONE
	MOVEI T,[ASCIZ /0010 1101/]
	JRST %PAGE
LIST:	MOVEI A,%TLIST
	SETZ T,
	JRST %PAGE
TWO:	MOVEI A,%TTWO
	MOVEI T,[ASCIZ /0001010000000101101110110000010010100000001011011101100000110000010/]
	JRST %PAGE
INV:	MOVEI A,%TINV
	MOVEI T,[ASCIZ /010001101000000101100000000001011001011111000001000001100101111111011111101110000010 110100/]
	JRST %PAGE
REV:	MOVEI A,%TREV
	MOVEI T,[ASCIZ /0001011001000110100000000001011100111110111100001011011110110000010 1101000/]
	JRST %PAGE
WORDS:	MOVEI A,%TWORDS
	MOVEI T,[ASCIZ /0010 1101/]
	JRST %PAGE
HOW:	MOVEI A,%THOW
	MOVEI T,[ASCIZ /0010 1101/]
	JRST %PAGE
MEM:	MOVEI A,%TMEM
	SETZ T,
	JRST %PAGE
MAP:	MOVEI A,%TMAP
	SETZ T,
	JRST %PAGE
PIC:	MOVEI A,%TPIC
	SETZ T,
	JRST %PAGE

; the words at A; then, if T has a program, stop in front of the
; machine with it; else just stop
%PAGE:	MOVEI P,MEMTOP-2002
	MOVEM T,%SRC
	HRLI A,440700
	MOVEM A,%TXT
%PAGE1:	ILDB A,%TXT
	JUMPE A,%PAGE2
	PUSHJ P,TYO
	JRST %PAGE1
%PAGE2:	SKIPN T,%SRC
	 JRST 4,TOC
	HRLI T,440700
	MOVEM T,SRC
	SETZM EOF
	SETZM INFD
	MOVEI T,TOC
	MOVEM T,PAGE
	JRST 4,RUN
%SRC:	0
%TXT:	0

%TTOC:	ASCIZ ~
THE LAMBDA MACHINE

Binary lambda calculus is John Tromp's way of writing a lambda term
in bits.  This is a machine that runs such terms: sectorlambda, from
jart.dev/lambda, which aap wrote out for the PDP-10.  The tour goes
from what a term is to how the machine works, a page at a time.

  keys    what to type here
  what    a term, in bits
  one     the smallest program, and running it
  list    how a program gets its input and gives its answer
  two     a program that only answers
  inv     every bit the other way
  rev     the input backwards
  words   what the machine makes of the bits
  how     the three things it does
  mem     where it keeps what it knows
  map     a map of lambda.asm
  pic     terms as pictures, and written by a compiler

Begin with keys$G.
~
%TKEYS:	ASCIZ ~
KEYS

$ is the escape key.

  name$G     go to a page, as you just did
  $P         go on.  A page with a program has stopped in front of
             the machine; this runs it.  Afterwards it stops again,
             and $P then shows the contents.
  ^N         one instruction
  name/      look at a word of memory; linefeed for the next,
             return when you have seen enough
  name$B     stop whenever the machine comes to name; $P goes on
  $B         forget that
  ^Z         leave

Next: what$G.
~
%TWHAT:	ASCIZ ~
WHAT

A term is one of three things, and so are its bits:

  00 t       a function: t is what it gives, and inside t a
             variable stands for what it is given
  01 t u     t applied to u
  10         the variable of the nearest function around it
  110        of the next one out; 1110 the one after; and so on

Read 0010: 00 says a function, and what it gives is 10, the thing
it was given.  It gives back what it gets.

Read 0000110: a function that gives a function that gives 110, the
variable two functions out.  It takes two things and gives the
first.  000010 takes two and gives the second.  With these two one
can choose, and that is all a bit needs to do: the first is how a 0
is written here and the second how a 1 is.  (The first is what the
lambda calculus calls true and the second false, so a 0 is true: that
is Tromp's choice, and jart's machine and this one keep it.)

Next: one$G.
~
%TONE:	ASCIZ ~
ONE

  0010              the program: give back what you get
       1101         what it gets

The machine is stopped in front of a program and some input, which
lie in memory where it will read them.  Type $P.  It reads the
program, applies it to the input, and types what comes of it: the
input again.

Then list$G.
~
%TLIST:	ASCIZ ~
LIST

A program is a function, and what it is given is its input, all of
it, as a list.  A list is itself a function: asked by someone who
can take two things, it hands over its first bit and the rest of
the list.  The end of a list is 000010, the same term as a 1.

The input is not read before it is wanted.  The rest of the list is
at first a word that says "read a bit" (GRO, in map$G); when the
program asks for it the machine reads one and makes a piece of list
with another such word at its end.

What the program gives back must be a list too.  The machine asks
it for its first bit, types 0 or 1 (WR0, WR1), and asks the rest
for the next, until the end.

Next: two$G.
~
%TTWO:	ASCIZ ~
TWO

  \ [[pair false] [[pair true] nil]]

in jart's notation: \ is a function, brackets apply.  A function
that does not look at its input and gives a list of two bits made
with pair, which is \\\ [[0 2] 1]: given two things and then an
asker, hand the asker both.  67 bits.

$P and it types 10, whatever the input.

Next: inv$G.
~
%TINV:	ASCIZ ~
INV

  Y \\ [[[if 0] \\\ [[pair [not 2]] [4 1]]] nil]

Take the input list (0).  Ask it for its first bit and its rest.
Give a list whose first bit is the other one (not 2) and whose rest
is this same program (4, which Y makes stand for the whole) applied
to the rest (1).  At the end of the input, give the end.

84 bits, and the input here is 110100.  $P.

Next: rev$G.
~
%TREV:	ASCIZ ~
REV

  \ [[0 [w \\\\ [[1 [3 3]] \ [[0 3] 1]]]] nil]

Here w is \ [0 0], a thing applied to itself, which does what Y did:
3 is the worker itself.  Going along the list it does not give bits
at once.  It builds a function that will put each bit in front of
whatever has been collected, and at the end of the list that
function is given the empty list: so the first bit read is the
last one out.

67 bits, input 1101000.  $P.

Next: words$G.
~
%TWORDS:	ASCIZ ~
WORDS

Before running a term the machine turns its bits into words, one
word for each 00, 01 and variable (PARSE):

  0,,ABS    a function.  ABS is the address of the instructions
            that do a function.
  n,,APP    an application.  Its first part follows; its second
            part begins n words on.
  n,,VAR    a variable, n functions out

The program on this page is 0010 again.  Type $P to run it, then

  MAIN/     and linefeed for the next word

MAIN is where the words begin.  DDT shows such a word by the name
in its right half, with the number in front if there is one: you
will see ABS and VAR, and after them the list the machine made of
the input, bit by bit.
In front of MAIN, at CODE, is a small term of the machine's own:
it applies your program to the input and types the answer.

Next: how$G.
~
%THOW:	ASCIZ ~
HOW

Three accumulators are the machine:

  I  (12)   where it is in the term
  E  (14)   what the variables around it stand for
  C  (13)   the things waiting to be given to functions

and each kind of word does one thing:

  APP   put the second part, with E as it is now, on C, and go on
        with the first part
  ABS   take the first thing off C and put it on E: the function
        has been given it
  VAR   count n along E, and go on with what is found there, in
        the E it was put aside with

That is all.  NEXT is the two instructions between them: step I,
jump to the word's right half.

To watch: NEXT$B, then $P again and again; 12/ shows where it is
(DDT knows the accumulators by their numbers), and ^N walks through
APP, ABS or VAR one instruction at a time.
$B when you have seen enough, then $P.

Next: mem$G.
~
%TMEM:	ASCIZ ~
MEM

What is put on C and E are pairs of words:

  E,,next       the E it was put aside with, and the next in the list
  term,,refs    where its term is, and how many still point at it

Pairs come from the top of memory downward (S) and words of terms
grow upward from MAIN (CP), toward each other.

A pair nobody points at goes on a list of free ones (F) and is used
again; GC does that, counting down and following what it frees.
APP takes from F before it takes from the top.

Next: map$G.
~
%TMAP:	ASCIZ ~
MAP

lambda.asm from top to bottom:

  GO      once: the stack, and the first file named
  RUN     for each program: PARSE it, then run it from CODE
  GC      give a pair back
  VAR ABS NEXT APP    the machine
  BIT     a bit of input, or no skip at the end
  PARSE PVAR PAPP     bits into words
  WR0 WR1 type a bit and ask for the rest
  GRO     read a bit and grow the input list by one piece
  TYI TYO a character in and out
  NEXTF   the next file on the command line becomes the input
  GET     the piece of list GRO copies
  CODE    the term around every program
  MAIN    where programs go

It is aap's lam10.1 (the machine is as he wrote it).  What was added
is around it: characters come and go through run10's calls; programs
can be files named on the command line; and for this tour, input
that lies in memory (SRC) and a stop where the end was (PAGE).

Next: pic$G.
~
%TPIC:	ASCIZ ~
PIC

Outside DDT:

  lambda/diagram lambda/reverse.blc

draws a term on the screen in the manner of Tromp's lambda diagrams:
a function is a line across what is under it, a variable a line
down from its function, an application a line joining its two parts
below them.

  cd meta; ./mc blc.m2; ../run10 blc < reverse.l

turns a term written with \ and brackets into bits.  That compiler
is twenty lines of META II (meta/README.md).

That is the tour.  toc$G for the contents.
~
