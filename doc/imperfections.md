# Imperfections

What is known to be missing, wrong or awkward, so that it is not
found twice.  When one is mended, take it out.

## Cores and channels

- A core cannot give a channel to another.  A core that was made has
  one channel, to its maker, so anything that joins several cores has
  to have made them all.  (`.JOIN` splices two channels and steps
  out; it does not introduce.)
- A maker cannot end a core it made, short of the core's reading the
  end of its channel and stopping by itself.
- No time in `.WAIT`: a core can sleep, or wait for channels, not
  both.  A clock has to be another core.
- A channel that is gone is always ready to be read (with nothing).
  A loop around `.WAIT` must drop it from its list or it spins.
- Cores have no names.  DDT and `uddt` know them by number or not at
  all.
- Nothing asks for a small core by itself; the shell and the terminal
  give every program a whole one, since a program file does not say
  what it needs.
- A direct call that fails only does not skip; there is no word that
  says why.

## Looking into cores

- Only the maker may look, and looking is all or nothing: there is no
  way to let a core be read and not changed.
- A core that stops does not say why (a break, a halt, memory it has
  not got, an instruction it could not do).

## uddt

- No instructions typed out or in: words are two octal halves.
- Eight stops.  A running program is stopped only by an empty line,
  and only when it is not itself reading.
- Keys typed before it has asked the terminal for single keys arrive
  as lines.
- It does not know the cores its program makes.

## The DDT in run10

- Names defined with `==` are not in the symbol file, so `I/` is not
  known where `12/` is.
- What is typed ahead is lost on the way into DDT with control-Z.
- It follows one core at a time and creates none.

## The screen

- One raster and one LDS-1 at a time, each belonging to one core.
- Lines over a raster are drawn in the middle of the screen whatever
  the raster's size or magnification.
- The LDS-1's knobs and switches have nothing that moves them.
- On a console, SDL's shutdown has been seen not to return; it is
  given two seconds.  The console has been tried on one machine.
- Nothing that draws is tested except through SDL's dummy driver.
- A picture larger than the screen moves with the pointer; there is
  no other way to say where to look.

## The terminal and the shell

- Control characters reach a program only inside a line, or one at a
  time when it has asked for single keys.  Nothing like an interrupt
  key gets through to a program that is not reading.

- One font, no scrolling back, lines of at most 199 characters.
- What is typed while a program writes lands in the middle of it.
- The shell looks for a program only where it is named.

## Names

- One space of names for a whole program.  The runtime's own
  (`open`, `step`, `finish`, ...) collide with a program's, which is
  why the newer ones are spelled oddly (`cexam`, `cstep`).
- META II marks every name from the source with `$` for the same
  reason.

## B

- No `break`, no `for`, no `~`.  `&` and `|` do both sides.
- A vector has no end: writing past it changes its neighbour.
- `a ? b;` without a colon is accepted and compiled into nonsense.
- An error is two letters and a line number.

## as10

- No character constants, no macros, no conditional assembly.

## The machine

- `run10` and the KA10 differ in one known case, `DIVM` of
  -2^35,,-2^35 by zero.  Floating point follows SIMH where SIMH and
  the logic disagree.

## MIDAS and DDT

- The garden's MIDAS is built on ITS; it cannot yet make itself here,
  for want of a STINK.
- The bare machine's teletype (device 120) is the least that DDT
  needs: a flag for a key, nothing for the paper tape or interrupts.
  DDT throws away a key that is already waiting when it starts.
- The original DDT lives in the core it looks at, and nothing puts it
  there beside a program yet.

## META II and VALGOL

- VALGOL II does not notice a variable that was never given a value,
  and a number too large to keep its top bits alike is taken for an
  address.
- A machine file that redefines `ADD` cannot use the PDP-10's own
  under that name.

## The LDS-1

- It never interrupts; device 134 (the memory map) is not there;
  timing is estimated; the clipper computes the right answer and not
  the microcode's.  2D curves, the matrix stack and the stop conditions
  have never been run by anything.
- Its assembly examples have not been brought over.

## Text

- Nine-bit characters exist only in `lds1/text.b`.  Files, the
  terminal and B's strings are seven bits.
- A mark over a Greek capital is put at its upper left by rule of
  thumb.  The iota subscript has not been tried.
- The FONT register has to be loaded again before every DOCHAR, or
  a line begins in the middle of a word of text: so the real display,
  and so the model.

## Lambda

- Only programs of under a hundred bits have been run here.
