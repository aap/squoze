# TOPS-10's calls

A program written for TOPS-10 asks its monitor for things with the
operations 040 to 077, which is where the garden's own calls are.
TENEX had the same trouble and the answer is taken from there: its
PA1050 was a program put into the top of the TOPS-10 program's own
address space, at 700000, which got every such operation and did it
with TENEX's calls.  `uuo.midas` is that for the garden.

    run10 -p tops10/uuo.bin prog.sav

With `-p`, run10 loads the package too, and gives every operation 040
to 077 that is done below 700000 to it: the operation at 700000, where
it came from at 700001, and on at 700002.  From 700000 up the same
operations are the garden's, and the package does its work with them.
That is all run10 knows of TOPS-10.

    $ run10 -p tops10/uuo.bin tops10/hello.sav
    HELLO FROM THE GARDEN

    $ cd tops10/test; echo 'HELLO,HELLO_HELLO' | ../macro
    *
    NO ERRORS DETECTED
    PROGRAM BREAK IS 000010

`macro.sav` is MACRO 50(334)-1, DEC's MACRO-10 with BBN's changes for
TENEX, built from its source of 1975 on TENEX over the simulated
ARPANET (`tools/tenex-build` of arpanet-zoo); `hello.sav` was assembled
and loaded there too.  Here MACRO assembles its own source in a second,
and what comes out is word for word the file it made on TENEX.

## What there is

Two devices.  `TTY` is what the core reads and types.  `DSK` (and
`SYS`, `UNV`, `HLP`, `REL`) is the directory we are in: `FOO.MAC` there
is `foo.mac` here.  A file of characters is a file of characters, with
lines ending as ours do; a file of words is the words, twelve octal
digits to a line, as the garden's MIDAS writes them.

The calls: INIT, OPEN, LOOKUP, ENTER, INBUF, OUTBUF, IN, INPUT, OUT,
OUTPUT, CLOSE, RELEAS, GETSTS, SETSTS, STATO, STATZ; of CALLI: RESET,
DEVCHR, CORE, EXIT, DATE, MSTIME, RUNTIM, PJOB; of TTCALL: INCHRW,
INCHWL, OUTCHR, OUTSTR.  RENAME, MTAPE, UTPCLR, APRENB and TMPCOR
return as if nothing were to do.  Anything else stops the program with
`?TOPS-10 CALL NOT DONE` and the call.

## Not yet

- The year: TOPS-10 counts days from 1964 in a way MACRO prints with
  two digits, so a listing is dated `21-DEC-<6`.
- No traps (APRENB), no RUN, no directories or project-programmer
  numbers, no dump mode, no deleting or renaming.
- When the terminal has no more to give, the program is over.
- A character a call, as with MIDAS: slow, though MACRO does not
  notice.
- A program that is to be started by its name needs a script around
  it, as `macro` is; `-p` cannot be said in a file's first line.
