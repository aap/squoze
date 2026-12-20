# MIDAS

Not here yet.  This is where the garden's MIDAS will be built from:
the original source, with its input and output done by a small module
of ours, as the source means it to be done.

MIDAS X50 (`~/src/nts/syseng/midas.x50`) says of itself that out of
time-sharing it "assembles into a collection of subroutines; IO is
expected to be handled by other programs".  The interface is a page
long: it calls `TPPB` with a binary word, `TYO` and `TAB` to type,
`RPA` for a character of the source, `TFEED`, and `GO2` when it cannot
go on; and it offers `INIT`, `PS1`, `PLOD`, `PS2` and `PSYMS`.

`gio.midas` is that module for run10.  It has **not been assembled**:
it is MIDAS source and needs a MIDAS, which for the first time means
an ITS.  The plan:

1. On an ITS, assemble `MIDAS X50` (relocatable, TS==0) and
   `gio.midas`, and link the two with STINK, as `build.txt` in
   `~/src/nts/system` does for AIO.
2. Bring the binary here and load it.  How depends on the form it
   comes in; run10 does not yet read what STINK writes.
3. From then on MIDAS assembles itself here, and DDT, and the rest.

## What run10 does for it

- MIDAS reports its errors and types its messages with operations of
  its own (000 and 074 to 077), expecting them at location 41 as on
  the bare machine.  run10 now hands every operation it has no use
  for itself to a program that has put something at 41.
- Nothing else is special: `gio.midas` uses the garden's ordinary
  calls (`ARG`, `OPEN`, `.INW`, `.OUTW`, `.CLOSE`, `.EXIT`).

## Open

- The binary is written one word a line in octal, in whatever format
  the source asks for (RIM, SBLK, relocatable).  Something has to turn
  that into a program run10 loads, and its symbols into a `.sym`.
- A small `a` (141) is the end of input to this MIDAS, so `gio` makes
  it a capital.  Sources in small letters will want a better answer.
- `.INSRT` and everything else about several files is done by the
  time-sharing part of MIDAS, which this leaves out.
- A character a call is slow.  It will want a buffer.
