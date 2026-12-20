# The LDS-1

Evans & Sutherland's Line Drawing System 1 of 1969, as a device of a
core: a display processor that fetches its own instructions and
coordinates from the core's memory, transforms them, clips them, divides
for perspective, and draws lines on a scope.  `ARCHITECTURE.md` is the
machine as the model has it, from the 1970 reference manual.

    lds1/cube                 # a cube turning, on the garden's screen

The first core to speak to device 130 has the display, and the display
works in that core's memory.  The garden's pace is its own: the cores run as fast as
they go, and the display draws thirty-two times quicker than the real
one did, so that a full page stands still.  `run10 -a` is 1970: time
is counted in instructions, 2.5 microseconds each, the display is as
slow as it was, and the whole is held to the host's clock (`-f` lets
that run free; `-T seconds` stops either).  Other cores run alongside
as they did.

What it draws goes to the screen (`../screen.c`), where it glows and
fades.  The pointer is the tablet's stylus: near when it is over the
window, touching with the button down.

| | |
|---|---|
| `lds1.c`, `lds1.h` | the display processor, matrix multiplier, clipping divider and scope |
| `lds1.b`, `lds1b.h` | the host's side in B: instruction words, starting and stopping |
| `cube.b` | a cube turning in perspective, the matrix made in B with `sin` and `cos` |
| `text.b`, `hfont.b`, `hmarks.b` | text: nine-bit characters, A. V. Hershey's Roman and Greek letters to draw them with, and the Greek accents he left out |
| `chars.b` | the same text drawn by the display's own character orders |
| `page.b` | a page of Virgil and Homer (`lds1/page`) |

## Text

    lds1/page

A character is nine bits, four to a word, as a point of colour is.
The first 200 (octal) are ASCII.  A Greek letter is the Latin letter
that Beta Code writes it with, plus 200: `a` is 141 and alpha 341, `q`
161 and theta 361.

The letters are Hershey's of 1967, made for displays that draw lines:
190 characters in 2704 words, each as wide as it is.

The display takes the text apart itself.  Its DOCHAR order reads
characters out of memory, as many bits each as its FONT register says,
and for each does the instruction it finds that far into a table;
ours calls a small display subroutine that draws the letter from where
the beam is and leaves the beam where the next one begins.  `chars.b`
makes that table and the subroutines from Hershey's letters when a
program starts (8393 words), and after that a line of a page is its
text and five instructions: the whole of `lds1/page` is 79 words of
text, and the PDP-10 sleeps while it is shown.  A size is not another
set of letters: the display is told to show more or less of the
letters' space.

`text.b` has the other way as well, the strokes worked out in B and
drawn with one `LINAA`.

Hershey drew no accents, no breathings and no sigma for the end of a
word.  Those are in `hmarks.b`, drawn in his manner by GPT in December
2026.  In text they are Beta Code's signs after the letter, `)` `(`
`/` `\` `=` `+` `|`, and a sigma with no letter after it is made a
final one by itself:

    {mh=nin a)/eide qea\ Phlhi+a/dew A)xilh=os}

An accent is three characters to the display: the beam back to the
middle of its letter, the mark, the beam forward again.  `compose()`
puts those in, since only it knows how wide the letter was.

The iota subscript has been drawn but not yet set under anything.
