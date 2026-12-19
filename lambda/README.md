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
