# squoze

A garden of PDP-10 things that run as ordinary programs on a Unix host.

    make            # run10, then everything it runs
    make install    # run10 and ddt go to ~/bin
    ./garden 42
    ddt garden
    make test

`run10` is a user-mode KA10: one flat 256k address space, the
accumulators at 0-17, and system calls (`UUO1 ac,n`) handed to the
host: EXIT, READ, WRITE, OPEN, CLOSE, TIME, MSLEEP, GETARG.  Called as
`ddt`, or with `-d`, it is a DDT with symbols and breakpoints.

A program is a text file: `#!/usr/bin/env run10`, then its words in
octal.  Apart from the C compiler for `run10` itself, everything is
built by PDP-10 programs that `run10` runs.

| | |
|---|---|
| `run10.c`, `ddt/` | the machine and its debugger |
| `as10` | the assembler (`b/as10.b`): MACRO/MIDAS style, several files into one program, no linker |
| `b/` | B: preprocessor, compiler, assembler, runtime; builds itself from `b/boot/` |
| `garden.asm` | a zen garden |
| `hakmem/` | HAKMEM's programming hacks, as a document to read in DDT (`ddt hakmem/hakmem`, then `go$G`) |
| `lambda/` | sectorlambda, a binary lambda calculus machine |

## Where things come from

- `ddt/` is the front end of the PDP-6/KA10 FPGA's DDT.
- `b/` grew out of the B reconstruction at github.com/aap/b; the
  preprocessor follows the one in the Sixth Edition C command.
- `hakmem/` runs the programming hacks of HAKMEM (MIT AI memo 239, 1972)
  and quotes the memo for them.
- `lambda/` is a PDP-10 version of sectorlambda, Justine Tunney's binary
  lambda calculus machine.
