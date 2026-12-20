# HACK

DDT types an instruction's name, and takes one typed in, from a single
table: a little tree of nine-bit bytes in which a byte is a letter,
the end of a name, a jump to another place in the table, or "look at
these bits of the number and step that many things along".  MOV is
spelled once, and E, N, M and S after it once, and I, M and S after
those once.  In DDT's source the table is written with a macro called
HACK, which is how it comes to be called that.

`hack.b` reads what stands between HACK's brackets and does with it
what DDT does, both ways:

    hack/hack hack/pdp6.hack
    200                       MOVE
    hrrzi                     551
    hack/hack hack/pdp6.hack all     every number with its name

`pdp6.hack` is the table of DDT X40 as it stands there: 332 bytes for
355 names.  Every one of them comes back as the number it was typed
out for, and the 351 the garden's assembler also knows have the same
numbers there.

## Latin

The PDP-6's names are inflected: a stem, then what is done to it,
then where the result goes.  So is Latin, and `latin.hack` is four
verbs in the same notation: eight tenses and moods, six persons, 192
forms in 383 bytes.

    hack/hack hack/latin.hack
    222                       REGET
    regam                     220 620

A form is three octal digits, tense, verb and person, as an operation
is.  A stem is spelled once for each thing done to it; the endings
are spelled once for all the verbs that share them (`-bo -bis -bit`
turns out to be the present of `regere` with a B in front, and the
table says so: `BO: B P3/`).  A form that is two things, like REGAM,
future and subjunctive, comes back as two numbers, where an
instruction's name never does.

## What does not fit

- A name is letters A to Z and nothing else: no space, so nothing of
  two words (AMATUS SUM), and no long vowels.
- The bits looked at are four at most, within the low eleven of the
  number: room for 2048 forms.
- A jump is a byte, so a table is 452 bytes at most.  Four verbs fill
  most of that; a fifth conjugation, the passive and the participles
  would not go in.  DDT's own table has room to spare for what it
  does, and that is the size the hack was cut to.
- There is no coming back from a jump.  A stem that takes several
  sets of endings is written out once for each, which is why AMAV
  stands there three times.

## The notation

    ps^     look at s bits of the number, p bits from its right end,
            and skip that many of the things that follow
    ABC     letters to type
    .       the name is done
    name/   go on at name:
    name:   a place
    ;       a remark, to the end of the line (not HACK's: ours)

What is skipped is counted in dots, jumps and ^s; letters belong to
the next of those.
