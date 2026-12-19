# B

    make            # the tools, in lib/, from boot/
    ./bcc prog/queens.b && prog/queens
    make selfhost   # everything compiled with itself three times; the last two must agree
    make reboot     # adopt that as the new seed
    make test

Every step is a PDP-10 program written in B, run by `../run10`:

| | | |
|---|---|---|
| `bp` | `bp.b` | the preprocessor, after dmr's in the Sixth Edition `cc`; for a file that begins with `#` |
| `bc` | `bc.b` | the compiler: B to intermediate code |
| `ba` | `ba.b` | intermediate code to assembly, as threaded code |
| `as10` | `as10.b` | the assembler; it puts the files, the library and the runtime together |

`brt.s` is the runtime, `bi.s` the interpreter of the threaded code,
`math.s` has `sqrt`, `sin` and `cos`, `core.b` has `boot`, which loads
another core through its channel (`spawn`, `join`, `wait`, `readw` and
`writew` are in the runtime; see `../doc/channels.md`).  `boot/` is the seed: `as10` as a
program and the assembly of the tools.

`bcc -n` uses the native code generator in place of `ba`.  It is the
one part not in B (`nat.lisp`, `ba.lisp`; needs `sbcl`) and can be left
out.

This B has, beyond the original: floating point after GCOS B (`1.5`,
`#+ #- #* #/`, `#== #!= #< #<= #> #>=`, `#-x`, `#x`, `##x`, `%f`), and
`&&` and `||`.
