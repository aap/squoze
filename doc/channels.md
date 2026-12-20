# Channels: what the transputer does, and what the garden could take

The first half is what the transputer does.  The second half began as
a proposal; the part of it that is built is described at the end, under
"What is there".

## The transputer

Sources: Inmos technical note 21, "The transputer implementation of
occam" (transputer.net/tn/21/tn21.html), technical note 6, and the
Wikipedia article.  Where a detail is marked (m) it is from memory of the
compiler writer's guide and not checked against a text.

**Processes.**  A process is a workspace (a piece of stack) and an
instruction pointer; a process that is not running keeps the pointer in
its own workspace, just below it (m).  The machine has two registers per
priority, to the first and the last process of a list of the ones ready
to run, and links them through another workspace word.  There are two
priorities; a high priority process that can run does.  "A process is
executed until it is unable to proceed because it is waiting to input or
output, or waiting for the timer."  Low priority processes are also
sliced, at jumps and loop ends (m).

**A channel is one word of memory.**  It "holds the identity of a
process, or holds the special value empty".  To communicate, a process
loads "a pointer to a message, the address of a channel, and a count of
the number of bytes" and executes `in` or `out`.  Whoever comes first
puts its own identity into the channel word, leaves the message pointer
in its workspace, and stops running.  When the second one comes, "the
message is copied, the waiting process is added to the scheduling list,
and the channel reset to its initial state."  So: point to point, no
buffer, both sides wait for each other, and nothing is copied twice.

**A link is a channel whose other side is on another chip.**  The same
`in` and `out` are used, on channel words at reserved addresses (m); the
processor "delegates to an autonomous link interface the job of
transferring the message and deschedules the process."  On the wire a
message is "a sequence of single byte communications": a data packet is
"a start bit followed by a one bit followed by the eight data bits
followed by a stop bit", and "each message must be acknowledged" with a
two bit packet before the next byte goes.  The acknowledgement is the
flow control.  There is no length and no framing on the wire: each side
gives its own count to its own instruction.

A program cannot tell a channel from a link.  That is the point: the same
program runs as processes on one transputer or spread over several.

**Alternation.**  To wait for the first of several channels a process
enables each of them, waits, and then disables them in order; the first
one found ready is taken.  A sender that finds a waiting alternation in
the channel wakes it but keeps its message until the receiver comes back
for it with an ordinary input (m).

**Booting.**  A transputer not told to start from ROM waits for a byte on
any link.  "The first byte to be received was the length of the code to
follow", which is loaded and started; the lengths 0 and 1 mean poke and
peek, so a neighbour can look at and change the memory of one that has
not started.  A network is brought up from one end, each machine loading
the next.

## What that looks like from a PDP-10

The transputer has two things under one face: cheap processes inside one
memory, and links between memories.  The garden's unit is the second
kind.  A core is a whole PDP-10 with its own 256K, and what joins cores
is a link.  So the part to take is the link, and the face it shows to
the program.

Processes inside one core are a separate matter and need nothing from
the machine: on a PDP-10 they are a library (a stack per process and a
switch), and can come later or never.

### The calls are already there

`READ fd,pointer,count` and `WRITE fd,pointer,count` are `in` and `out`:
a channel, a message pointer, a count.  The message pointer is a byte
pointer, which is better than what the transputer has, because it says
how wide the things are.

So a file descriptor is the end of a channel, and:

- **A program that stands alone** has its channels 0, 1 and 2 joined to
  the host's files.  This is what `run10 prog` does today.
- **A program in the garden** has the same channels joined to other
  cores.  It is the same program, and it cannot tell.

That is the transputer's point again, moved up one level, and it is also
how Unix pipes and Plan 9 look at it.

### What a link carries

Not bytes of a fixed size: numbers.  `WRITE` takes them out of memory
with the sender's byte pointer, `READ` puts them away with the
receiver's.  A PDP-10 can send 36 bit words, or 7 bit characters; a
PDP-11 core would send 8 or 16 bits; a host file is 8 bits.  A number too
wide for the receiver's bytes loses its top.  This is where machines of
different word sizes meet, and it costs nothing on the PDP-10, where a
byte pointer is the natural way to say it.

### How they wait

As on the link: a `WRITE` of n is done when n have been taken, a `READ`
of m when m have come, and whoever is early waits.  No buffer, no
framing, and the counts of the two sides need not match; three writes of
one can feed one read of three.  A read comes back short only when the
other end has been closed.

The other choice would be Plan 9's, where a read returns one write's
worth.  It is friendlier to protocols and less like a wire.  This is a
decision to make before anything is built.

### What is new

Four calls, about:

- **SPAWN**: make a core.  The caller gets a channel to it.  The new core
  is empty and waits on that channel, as a transputer waits on a link:
  what is written to it first is its program (the octal text `as10`
  writes would do), then it starts, with that same channel as its 0 and
  1.  Loading by the neighbour is read-in mode with a better tape.
- **JOIN**: the parent holds channels to two children and splices them,
  so that one's output is the other's input, and steps out of the way.
  The wiring is done by whoever built the machines, not by the machines.
- **WAIT**: the first of several channels to have something.  The
  transputer's enable, wait and disable in one call, since here the
  system does it and not the program.
- **CLOSE** exists.

Scheduling is the transputer's low priority: every core that can run
gets a turn of so many instructions; a core in `READ` or `WRITE` does not
run.  If nobody can run and nothing outside is pending, that is a
deadlock, and DDT can say who waits on whom.

### What it gives beyond a shell pipeline

`run10 a | run10 b` already joins two PDP-10s with a byte stream.  Inside
one system there is more: numbers of any width; cores made by cores, and
loaded through their links; time that is simulated and can be repeated;
one DDT that can look into every core; and devices that are cores or sit
where a core would, at the end of a link.

### Other machines

A core need not be a PDP-10.  The system is on the host's side: channels,
cores, time, files.  Each kind of machine has its own thin way in (a UUO
on the PDP-10, a trap on the PDP-11) to the same few calls, and a link
does not know what is at its ends.

## What is there

In `run10.c`, and for B in `b/brt.s` and `b/core.b`.

- **A descriptor is the end of a channel.**  Its other end is a file of
  the host's or another core.  `READ` and `WRITE` are the only way
  through either.
- **A link is a wire.**  A `WRITE` of n is done when n have been taken, a
  `READ` of m when m have come or the other end is gone.  The counts of
  the two sides need not match.  Nothing is buffered: what is written
  goes from the writer's memory into the reader's when both are there.
- **What goes over it is numbers**, taken out and put away with each
  side's own byte pointer.  `read` and `write` in B move characters,
  `readw` and `writew` whole words.
- **One channel goes both ways**, as a transputer link does.
- **SPAWN** makes a core and gives a channel to it; over there it is 0
  and 1.  **JOIN** makes two channels one, between whatever is at their
  other ends.  **WAIT** gives the first of several channels that can be
  read without waiting.
- **Every core that can run gets a turn** of 5000 instructions.  When
  nobody can run and nobody waits for the host, `run10` says who waits
  for whom and gives up.

### The calls

How TOPS-10, ITS, TENEX and early Unix make their calls was looked at
before these were settled.  All of them keep the place of a transfer in
the caller's own words (ITS block `.IOT` and `SIOT`, TENEX `SIN` and
`SOUT`), TOPS-10 and ITS put the channel in the accumulator field, which
allows sixteen, and ITS and TOPS-10 can also call by name.  Unix has its
arguments in line behind the call, and a second form that points at
them, because code that is not to be written on cannot hold arguments
that change; on the PDP-10 an argument is an address, which can be
indexed, and the pointing form is enough.

What a core does with its own channels has an instruction each, in the
shape `op ac,E`:

	.IN ac,E	.OUT ac,E	the channel is in ac (so there can be
					more than sixteen); at E the byte pointer
					and the count, which move along
	.INW ac,E	.OUTW ac,E	one word, to or from E itself
	.CLOSE ac,
	.SPAWN ac,			the channel to the new core into ac
	.JOIN ac,E			the channels in ac and at E made one
	.WAIT ac,E			of ac channels listed at E, the first
					that can be read; its place into ac
	.EXIT E

They skip when they have done it.  E may be two accumulators, so that a
call can be written with everything in registers, or two words of
memory, so that it uses none.

Everything else is asked for by name, in ITS's form:

	.CALL [	SETZ
		SIXBIT /OPEN/
		MOVE FNAME	; an argument: the word at FNAME
		MOVEI 0		; an argument: 0 itself
		SETZM FILE ]	; a result, and the last one

`OPEN`, `TIME`, `SLEEP` and `ARG` are there.  The thought is that these
are the calls that need not be answered where the core runs: a call by
name is a message, and can become one.

`.INW` skips if a word came.  A single word has no count to keep its
place in, so the core that completes such a transfer puts the waiting
one behind its call itself.

There was an earlier form, `SYS ac,n` with everything in ac, ac+1 and
ac+2.  It is gone.

### A call that waits has not begun

A core that has to wait in a call is put back in front of the call and
stopped.  When there is reason to think it can go on, it executes the
call again.  Its byte pointer and its count say how far it got.  So a core is never
inside a call.  Stop one in DDT while it waits for the keyboard, and it
stands at the `.IN`, about to make it; continue, and it makes it.  ITS
calls this PC lusering.

It also makes the rest simple.  The other side of a channel serves
itself out of a waiting core's memory, moves that core's accumulators
along, and wakes it; the woken core runs into its own call again and
finds there is nothing left to do.  Waking a core for no reason is
harmless.

### Booting

At MIT a PDP-6 with nothing in it was loaded from paper tape by a loader
of eight words that did one thing: read a word and execute it.  The
tape was instructions, mostly ones that put a word into memory, and at
the end a jump.

A new core is that.  It starts in such a loader, six words at 20,

	20	SETZ 1,
	21	.INW 1,23	a word from channel 0, into 23
	22	 .EXIT 0
	23	0		and it is executed where it lies
	24	JRST 20
	25	JRST 20

with its channel for the tape.  Whoever made it
sends instructions; `boot(ch, file)` in B sends a program as three
instructions a word (`MOVSI 4,` `HRRI 4,` `MOVEM 4,addr`) and a `JRST`.
Since the instructions can be anything, this is also the transputer's
peek and poke: a core that has not been started can be asked for the
contents of its memory with a `WRITE`.

### Time

`.CALL [SETZ ? SIXBIT /SLEEP/ ? SETZ T]` waits T thousandths of a second.
Like every call it can be made again: the word at T becomes minus the
time to wake up at, which is how ITS does it.  Only the core that
sleeps waits.  Time is the host's, until a core takes the display
(`lds1/`); then it is counted in instructions and everything is held to
that pace.

### Waiting to write

`.WAIT`'s list may hold a channel with the sign bit set: that one
counts when it can be written, which is when the core at the other
end waits to read.  The transputer has no such thing, since across a
real link nobody can know; here one program runs all the cores and
does know.  It is what lets one core stand between a keyboard and a
program without a third to hold the typing (`raster/term.b`).

### Looking into another core

A core may look into the cores it made, each through the channel it
got when it made it, and into no other: not into its maker, and not
into a core it was joined to.  The channel, held from that end, is
the right.

    .CALL [SETZ ? SIXBIT /PEEK/ ? MOVE CH ? MOVE ADDR ? SETZM WORD]
    .CALL [SETZ ? SIXBIT /POKE/ ? MOVE CH ? MOVE ADDR ? SETZ WORD]
    .CALL [SETZ ? SIXBIT /HOLD/ ? SETZ CH]      stop it where it is
    .CALL [SETZ ? SIXBIT /FREE/ ? SETZ CH]      let it go
    .CALL [SETZ ? SIXBIT /STEP/ ? SETZ CH]      one instruction of it, now
    .CALL [SETZ ? SIXBIT /STATE/ ? MOVE CH ? MOVEM S ? SETZM PC]

Addresses go on beyond the memory: 1000000 is where the core is, and
1000001 its flags.  Putting a core somewhere else takes it out of a
call it was waiting in; that is safe because a waiting core is always
in front of its call.  STATE says 0 for running, 1 for waiting in a
call, 2 for gone, 3 for held.

`.BREAK` (operation 052) holds the core that executes it, in front of
the instruction: a debugger puts it where it wants to look.  A core
that stops itself says so as the end of input is said: the next read
at the other end of each of its channels comes back with nothing,
once, and whoever reads there can ask for its state.
A core that has been looked into is held, not ended, where it would
have halted or done something impossible.

`uddt` (`b/prog/uddt.b`) is a DDT made of these, in B: `./uddt prog`,
or `raster/term uddt prog`.  It loads the program into a core through
the loader every new core has, holds it, and then opens locations,
sets stops, steps and proceeds, key by key as DDT does; while the
program runs it stands between it and the typing as the shell does.
The DDT that is part of `run10` stays as the way in from outside, for
when the garden itself is what is broken.

A program that wants keys as they come, unechoed, types the character
021 at its terminal, and 023 to have lines again.  Both terminals
know this: the one in the raster, and `run10` for the host's.

What is still wrong or missing is kept in `doc/imperfections.md`.

### The end, for now

A channel goes both ways and closing it ends both.  To say only "that
is all from me":

    .CALL [SETZ ? SIXBIT /END/ ? SETZ CH]

The other end's next read comes back with nothing, as at the end of a
file (`.INW` does not skip, `.IN` skips with its count left), and after
that the channel is as it was.  It is the empty write of Plan 9 and
the control-D of a terminal, and like them it can be said again: a
shell passes the end of the typing to the program it runs and goes on
reading afterwards.

### Arguments

`.CALL ARG` gives a core its arguments.  For the first core they are
the host's.  A core that starts others can give them theirs:
`.CALL [SETZ ? SIXBIT /ARGS/ ? SETZ PTR]` takes a line of words for
the cores made from then on, and `.CALL SHIFT` passes on its own
without the first n.

### Smaller cores

`.SPAWN ac,n` makes a core of n words, in pages of 1000; `.SPAWN ac,`
a whole moby as before.  The words beyond are not there: a reference
to them ends the core, with a word on the terminal saying where, or
stops it under DDT.  The host only ever spends real memory on what a
core has touched, so this is not about saving any; it is a limit a
program can rely on, and it gives a core a size to be seen at
(`:image` in DDT shows a smaller core as a lower picture).

### Pictures

Two things can be on the screen (`screen.c`), and neither is a channel
yet.  A core can have the LDS-1 (`lds1/`), which draws lines out of
that core's memory; and a core can name a stretch of its memory as a
raster of one bit a point (`.CALL RASTER`, `raster/`).  The pointer is
read with `.CALL MOUSE`, or is the LDS-1's tablet.  The keys and the
pointer's events are opened as `KBD:` and `MOUSE:` and read like
files, so a core waits for them (`raster/README.md`).  Open: pictures
from more than one core; who has the keys when several want them.

### DDT

`n$J` turns DDT to core n, `$J` to the next one, and `$$V` lists them:
`R` can run, `<n` and `>n` wait to read from or write to core n, `<`
waits for something from outside, `?` for the first of several, `H`
halted, `-` done.  What is examined, stepped and run is the core DDT
is turned to; the others run freely meanwhile.  `cores/cores.asm` is
all of this as a document to step through.

### Programs

`b/prog/sieve.b` and `sift.b`: the primes below 100, one core to a
prime, each core made and loaded by the one before it.  `chan.b` and
`chanc.b`: a conversation, waiting for the first of two, and joining
two cores to each other.  `stuck.b`: two cores waiting for each other.

### Not there

- Counts are 18 bits.
- Processes inside one core.

## Open

- Wire or message: reads do not see the boundaries of writes now.  Is
  that right for everything that will sit at the end of a link?
- One channel carries both directions, so one side cannot say "that was
  all from me" and still listen.
- Is a device (the LDS-1, a raster, a terminal) a core, or something the
  system offers at the end of a link without being one?  And when is it
  right for a program to have the device itself, through IOTs, as a
  coprocessor?
- Timers.  The transputer's alternation can wait for a time as well.
- Peek and poke before the start, which is half of a debugger.
