# squoze

A garden of PDP-10 things that run as ordinary programs on a Unix host.

    make            # run10, then everything it runs
    make install    # run10 and ddt go to ~/bin
    ./garden 42
    ddt garden
    make test

`run10` is a user-mode KA10: one flat 256k address space, the
accumulators at 0-17, and calls handed to the host: `.IN`, `.OUT`,
`.CLOSE` on channels, `.SPAWN`, `.JOIN` and `.WAIT` for more than one
such machine at a time (cores with channels between them, after the
transputer), and `.CALL` for what is asked for by name, as on ITS.
`doc/channels.md` has all of it.  Called as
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
| `hakmem/` | HAKMEM's programming hacks, as a document to read in DDT (`ddt hakmem/hakmem`, then `toc$G`) |
| `cores/` | cores and channels, as a document to read in DDT (`ddt cores/cores`, then `toc$G`); `doc/channels.md` is the long form |
| `lds1/` | the Evans & Sutherland LDS-1, a line drawing display of 1969, as a device a core can have; a cube in B (`lds1/cube`), and Latin and Greek in Hershey's letters (`lds1/page`) |
| `raster/` | pictures in a core's memory: one bit a point (`raster/sketch`, the pointer draws), colour (`raster/image`), blocks, letters and keys (`raster/type`), a terminal that runs any program, and a shell to run in it (`raster/term sh`); and the core itself as a picture (`run10 -i`, DDT's `:image`) |
| `screen.c` | the host's screen, on SDL: a window, or the bare console with `SDL_VIDEODRIVER=kmsdrm` |
| `uddt` | DDT as a program in the garden (`b/prog/uddt.b`): `./uddt sh`, then `run$B`, `$G` |
| `doc/imperfections.md` | what is known to be missing, wrong or awkward |
| `hack/` | DDT's table of instruction names by itself, working both ways; four Latin verbs written in it; and both again in MIDAS with DDT's own macros, as documents for DDT (`hack/latin`, `hack/pdp6`) |
| `tops10/` | TOPS-10's calls as a program in the top of the core (`run10 -p`), after TENEX's PA1050; with it DEC's MACRO-10 runs here and assembles itself (`tops10/macro`) |
| `its/` | a few of ITS's calls the same way, enough for the original loader: STINK 121T from the public ITS runs here unchanged (`its/stink`) and links what it links there |
| `midas/` | MIDAS, the MIT assembler: X50 with input and output of our own, first assembled on ITS over the ARPANET (`midas/midas prog.mid prog.bin`); and STINK, its linking loader, done again in B, with which MIDAS is made here (`make midas/midas.new`) |
| `meta/` | META II, the compiler of compilers, compiled by itself, its orders being PDP-10 instructions; VALGOL I from the same paper; a compiler from lambda notation to bits |
| `bench.asm` | a place to sit: `./bench` |
| `lambda/` | sectorlambda, a binary lambda calculus machine (`echo 1101000 \| lambda/lambda lambda/reverse.blc`) |

## Where things come from

- `ddt/` is the front end of the PDP-6/KA10 FPGA's DDT.
- `b/` grew out of the B reconstruction at github.com/aap/b; the
  preprocessor follows the one in the Sixth Edition C command.
- `hakmem/` runs the programming hacks of HAKMEM (MIT AI memo 239, 1972)
  and quotes the memo for them.
- `lambda/` is a PDP-10 version of sectorlambda, the binary lambda
  calculus machine of jart.dev/lambda.

## Where a program begins

Every program begins at `go` (`GO` in the sources written in capitals),
so in DDT `go$G` starts any of them.  A document to read in DDT has
its contents at `toc`.
