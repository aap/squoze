# A raster

The simplest picture there is: a stretch of a core's own memory, one
bit a point, shown by the system sixty times a second.

    raster/sketch             # a fan of lines; the pointer draws, the right button clears

A word holds 32 points, the leftmost in its top bit; the low four bits
are not points.  Every line begins a new word, so a 512 by 512 raster
is 8192 words and 1024 by 768 is 24576, a tenth of a core.

    .CALL [SETZ ? SIXBIT /RASTER/ ? MOVEI FB ? MOVEI 512. ? SETZI 512.]
    .CALL [SETZ ? SIXBIT /MOUSE/ ? MOVEM X ? MOVEM Y ? SETZM BUTTONS]

`raster.b` has `rasinit`, `rasclear`, `plot` and `line` for B.

## Keys, the pointer, and letters

    raster/type               # a glass teletype: type; the left button moves the cursor, the right clears
    raster/type 1920 1080     # as large as a screen; 64800 words

The keys and the pointer are things to open and read, so a core waits
for them like for anything else, and for both at once with `.WAIT`:

    KBD:      a character a key
              (alt with a key is altmode, 033, and then the key; return is 015)
    MOUSE:    five a happening: the buttons, then x and y, each as two of six bits

A happening is a button going down or up, or the pointer moving while
one is down.  `.CALL MOUSE` still says where the pointer is now.

`font.b` is the 6 by 13 of the X Window System's misc-fixed, which is
in the public domain: three words a character, thirteen bytes of six
bits, each a line of six points.  `rchar` and `rtext` beside it draw
with it.

## A terminal

    raster/term garden 7      # any program, its typing and typeout on the raster
    SQUOZE_ZOOM=3 raster/term 640 360 sh    # a small terminal, shown large
    raster/term hakmem/hakmem

`term` is a core that has the raster and the keys.  It starts the
program in a core of its own, whose only channel comes back to it:
what the program writes is drawn, and what is typed is sent to it a
line at a time when it asks.  The program knows nothing of this; the
garden and HAKMEM run in it as they are, with their arguments.

Three things it needed, all of general use:

- a core can wait for the moment a channel can be written (an entry of
  `.WAIT`'s list with the sign bit), so the terminal never stands
  waiting for a program that is busy writing to it;
- `.CALL SHIFT` gives the cores made from then on the rest of the
  arguments as their own;
- scrolling is one `BLT`.

Control-D at the beginning of a line says that the typing is over,
for now (`.CALL END`, see `doc/channels.md`): `wc` in the terminal
counts until then.  The terminal is 1024 by 768 unless a width and a
height come before the program's name, and gives whole lines only.

With the shell it is a place to work:

    raster/term sh
    @garden 7
    @b/prog/wc     (needs building: cd b && ./bcc prog/wc.b)
    @exit

`sh` (`b/prog/sh.b`) gives every line a core of its own with the line
as its arguments, and stands between it and the typing as the terminal
stands between the shell and the keys.  It is the same outside the
terminal: `./sh`.

## Colour, and the core image

A depth as a fourth argument chooses what a word is:

| depth | a word is | |
|---|---|---|
| 1 | 32 points of one bit, four bits to spare | `sketch` |
| 9 | 4 points of colour: three bits each of red, green and blue | `image` |
| 3 | a block of 3 by 3 points: two colours in the left half, and in the right two bits a point that choose one of them or one of the two between | `blocks` |

At depth 9 a point is three octal digits, so a word typed in octal is
its four points, and the first point of an instruction is its
operation.  A whole core is then exactly a picture of 1024 by 1024,
400 words to a line:

    raster/image              # a program that is the top of its own picture
    run10 -i prog             # any program's core, while it runs
    ddt prog   then  :image   # the core DDT is looking at; :image again takes it away

The window's title says which word the pointer is on.  In DDT the
picture follows `n$J`, and a deposit is a change to the picture: on
`raster/image`, `200000/` and `700700,,700700` sets four red points.

## The screen

`../screen.c` is the one place that knows about the host's screen.  It
uses SDL, so the same `run10` opens a window under X or Wayland and
takes the whole console where there is neither:

    SDL_VIDEODRIVER=kmsdrm raster/type 1920 1080

A point of a picture is a whole number of points of the screen each
way, so it stays square and sharp: one, in a window, and on a console
as many as fit.  `SQUOZE_ZOOM=3` says how many, and control-alt with
page up and page down changes it while it runs.  Where the screen is
larger the picture is in the middle with a line around it; where the
picture is larger it moves under the pointer, so that all of it can
be reached: that is the way to read a core image closely.

Leaving: closing the window, control-alt-backspace, escape (held down,
if a program reads the keys), or a signal.  On a console the terminal
keeps its keyboard, so control-C and the keys that change consoles go
on working; what was typed is thrown away at the end.  Until the
console has been seen to behave on a machine, try it with a limit:

    SQUOZE_LIFE=10 SDL_VIDEODRIVER=kmsdrm raster/type

which ends the program after ten seconds whatever it is doing.
If it has to be killed from elsewhere, `kill -9` gives the console back.

Without SDL at build time, or with `run10 -n`, nothing is shown and what
is drawn is only counted.  For a machine with no screen:
`SQUOZE_SHOT=file.bmp` keeps the picture as it was after a second
(`SQUOZE_SHOT_AT=n` after n sixtieths), and `SQUOZE_KEYS=text` types.
