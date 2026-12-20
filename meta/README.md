# META II

Val Schorre's compiler-writing language of 1964: a compiler is a
description of its language with the output written between the
syntax, and META II, described in itself, compiles such descriptions.

    make meta/meta2
    ./run10 meta/meta2 < meta/meta2.m2 | cmp - meta/meta2.s     # it writes itself

    cd meta
    ./vc parabola.v1 && ./parabola                        # VALGOL I: the paper's figure 4
    ./vc determinant.v2 && ./determinant < determinant.in # VALGOL II: its figure 9

`mc name.m2` makes a compiler from a description.  `vc prog.v1` or
`vc prog.v2` compiles a VALGOL program with the compiler for it,
making that first if need be.

## The orders are instructions

A META II compiler is a list of orders for a machine that recognizes
text and writes text (`TST 'text'`, `ID`, `CLL rule`, `BF label`,
`CL 'text'`, `OUT`, ...).  The question with every META II is how
that list becomes something that runs.  Here nothing is done to it:
the orders are PDP-10 instructions, and the assembler assembles what
the compiler wrote.

`m2mach.s` gives the names their values.  The orders that only jump
are the PDP-10's own (`B` is `JRST`, `BT` and `BF` are `JUMPN` and
`JUMPE` on the switch, `SET` is a `MOVEI`).  The others are the
operations 001 to 015, which the PDP-10 leaves to the program: they
trap to location 41, and the machine is the two hundred lines that
answer there.  A compiler is that file and its orders, assembled
together.

The same again one level down.  `valgol1.m2` is the VALGOL I compiler
of the paper's figure 1, and what it writes are orders for the
VALGOL I machine of figure 2, `v1mach.s`: `LD` and `ST` are `PUSH` and
`POP`, `B` is `JRST`, `HLT` is `.EXIT`, and the arithmetic is
operations 001 to 011.  `parabola.v1` is figure 3 and its output
figure 4.

## VALGOL II

`valgol2.m2` is figure 7 and `v2mach.s` the machine of figure 8, which
is more of a machine: procedures with arguments, arrays, a `.FOR`.
What is on its stack is a number or an address, and the PDP-10 has
room for both in a word: a number is kept small enough that its two
top bits are alike, an address has them 0 and 1, and the word that
ends a procedure's arguments has them 1 and 0.  An argument that is a
variable arrives as its address and one that is an expression as its
value, and loading follows addresses until it comes to a number, as
the paper says.

`B`, `HLT`, `POP`, `SET` and `RST` are single PDP-10 instructions; the
other thirty orders are the operations 001 to 036, one short of all
there are.  The machine redefines `ADD`, `SUB`, `DIV` and `POP`, so
inside it the PDP-10's own are spelled small.

`determinant.v2` is the paper's example as it stands.  `READ` takes
numbers as one writes them where the paper read cards, and the
program ends when there are no more.

## Lambda terms

`blc.m2` is a third compiler, twenty lines: it reads a lambda term in
the notation of jart.dev/lambda, with `\` for the lambda, brackets for
application, a digit for a variable and a few names (`$nil`, `$true`,
`$pair`, `$Y`, ...), and writes it as binary lambda calculus, which
`lambda/lambda` runs:

    ./mc blc.m2
    ../run10 blc < reverse.l > reverse.blc
    echo 1101000 | ../lambda/lambda reverse.blc

`invert.l` and `reverse.l` are the terms from that page, as written
there.

## What is not Schorre's

- A string is written as the assembler wants it, `TST [ASCIZ 'text']`,
  so the descriptions say `.OUT('TST [ASCIZ ' * ']')` where the paper
  has `.OUT('TST' *)`.
- A name copied to the output gets a `$` in front.  Otherwise a rule
  called `BLOCK` or a variable called `ADD` would be the assembler's.
- Generated labels are `%1`, `%2`, ..., which the assembler keeps
  to the file they are in.
- VALGOL I numbers are whole millionths, not floating point: the
  example adds 0.1 until the sum is 3, which the paper's decimal
  machine could do and binary fractions cannot.  Multiplying is a
  `MUL` and a `DIV` by a million.

## Where it began

`meta2.s` is the compiler in its own orders, and is what the garden
builds from.  It came from aap's `meta2.code`, which he made by running
META II through itself in his head (github.com/aap/metaII); that
compiled `meta2.m2`, and the result has compiled itself to the same
text ever since.  After changing `meta2.m2`, make the new `meta2.s`
with the old compiler and check that the new one writes it again.

A machine file must not be named like a description: `mc name.m2`
writes `name.s`.
