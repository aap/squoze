# MIDAS

The MIT assembler, running in the garden.

    midas/midas prog.mid prog.bin      # assemble
    run10 prog.bin                     # run what it wrote
    run10 -Y prog.bin > prog.bin.sym   # its symbols, for DDT

This is MIDAS X50, the PDP-6 MIDAS as aap reconstructed it
(`~/src/nts/syseng/midas.x50`), with its input and output done by a
small module of ours, `gio.midas`, as the source means it to be done:
out of time-sharing MIDAS "assembles into a collection of subroutines;
IO is expected to be handled by other programs".  It calls `TPPB` with
a binary word, `TYO` and `TAB` to type, `RPA` for a character of the
source and `GO2` when it cannot go on, and offers `INIT`, `PS1`,
`PLOD`, `PS2` and `PSYMS`.

## Where it comes from

`midas.garden` was assembled and linked on ITS: MIDAS 73 assembled
`gio.midas` and `MIDAS X50`, and STINK joined them.  The ITS was
MIT-AI of aap's simulated ARPANET, the sources went there by FTP and
the program came back the same way:

    cd its/out
    ~/fun/tenex/arpanet-zoo/tools/its-build -s ~/src/squoze/midas -s ~/src/nts/syseng ../garden

`its/garden` is the recipe, the lines one types to ITS.  `midas` is
`midas.garden` with a first line that lets it be run by name.

## What run10 does for it

- It loads programs as ITS writes them: SBLK format, in the file form
  the ITS tools use, or the same words one to a line in octal, which
  is what `gio` writes.
- MIDAS reports its errors and types its messages with operations of
  its own (000 and 074 to 077), expecting them at location 41 as on
  the bare machine; run10 hands every operation it has no use for to a
  program that has put something at 41.

## What it has assembled

From `~/src/nts/syseng`, each in well under a second:

| source | words written | |
|---|---|---|
| `ddt.x40` | 2842 | the same program, word for word, as the `ddt.16k` MIDAS 73 made on ITS; the same 496 symbols in another order |
| `stink.107` | 2084 | no complaints |
| `AIO.R25` | 2014 | no complaints |
| `midas.x50` | 11051 | itself; one complaint, `.SPICL` undefined, a name of ITS's in a line that is there to make the assembly come out as ITS's did |

And the DDT it assembled runs here:

    midas/midas ~/src/nts/syseng/ddt.x40 ddt.bin
    run10 ddt.bin
    200/   0   JRST 100
    200/   JRST 100

That is DDT typing an instruction in and out with its own table.  It
was written for a bare machine and talks to its teletype with I/O
instructions, so run10 has that teletype now: device 120, joined to
what the core reads and types.

## STINK

A program in several files, or one that does not say where it goes, is
assembled into relocatable files (`RELOCATABLE` or `1PASS` after the
title), and the linking loader STINK makes one program of them.  The
original is a program for ITS or the bare machine and loads into its
own memory; `stink.b` is the garden's, written again in B:

    midas/midas one.mid one.rel
    midas/midas two.mid two.rel
    midas/stink onetwo.bin one.rel two.rel
    run10 onetwo.bin

The programs go one behind the other from 100; a name marked `"` in
one is known in the others.  What the files hold is written down in
`stink-format.md`, from STINK 107 and MIDAS X50, with the lines of
both.  It was checked against the real one: the garden's MIDAS, linked
here, is word for word what STINK on ITS made of it, but for two words
(location 20, which the time-sharing STINK fills in when it dumps, and
a literal with `.SPICL` in it, a name MIDAS 73 knows and X50 does
not; it sits in an instruction that does nothing).

So MIDAS is made here now, with no ITS:

    make midas/midas.new

assembles `gio.midas` and MIDAS X50 (from `~/src/nts`, or `NTS=`) with
the garden's MIDAS, links them, and has the new one do the same again
to see that the same files come out.  `midas.garden`, from ITS, stays
as the seed.

The names go along for DDT, behind the program as ITS writes them:
each program's own, what all of them know, and the programs' names.
`run10 -Y onetwo.bin` lists them.  For the garden's MIDAS they are the
ones STINK on ITS wrote, but for some twenty either way.

Not done in `stink.b`, because nothing here asked for it: libraries,
common, and of `.LOP` only the four operations MIDAS uses.  Its tables
are of a fixed size, and all of them must fit the core it runs in.

## Not yet

- DDT is alone in its core.  Putting it beside a program, with the
  program's symbols in its table, is the next thing.
- What it writes begins with a loader for paper tape (38 words that
  run10 skips) whenever the source does not say otherwise.
- A small `a` (141) is the end of input to this MIDAS, so `gio` makes
  it a capital.
- `.INSRT` and all else about several files is in the time-sharing
  part of MIDAS, which this leaves out.
- A character a call, in and out: slow, and it will want a buffer.
