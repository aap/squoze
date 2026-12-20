# sectorlambda on the PDP-10

The binary lambda calculus machine of https://jart.dev/lambda/, in
PDP-10 assembly.

    lambda [file ...]

It reads a program, then the program's input, and types the output; all
three are 0s and 1s.  Files named on the command line are read first,
then the standard input.

    $ echo 1101000 | ./lambda reverse.blc
    0001011
    $ echo 110100 | ./lambda invert.blc
    001011
    $ echo 00100101 | ./lambda            # the identity, 0010, then 0101
    0101

A program is a lambda term with de Bruijn indices: `00` is an
abstraction, `01` an application, and `1...10` a variable (as many 1s
as its index, counting from one).  `id.blc` is λ 0.  The page above has
many more, and tools to write them.

## To read in DDT

    ddt lambda/lambda
    toc$G

The machine comes with a tour of a dozen pages, each ending with the
name of the next: what a term is in bits, how a program gets its input
and gives its answer, four programs to run, what the machine makes of
the bits, the three things it does, where it keeps what it knows, and
a map of `lambda.asm`.  A page with a program stops in front of the
machine with the program and some input already waiting; `$P` runs it,
`^N` walks through it.  The pages are `tour.asm`.

## As a picture

    lambda/diagram lambda/reverse.blc

draws the term on the screen in the manner of John Tromp's lambda
diagrams: a lambda is a line across what it binds, a variable a line
down from its lambda, an application a line joining its two parts
below them.

## Written, not counted

`meta/blc.m2` is a compiler from terms written with backslashes and
brackets to bits, in twenty lines of META II; see `meta/README.md`.
