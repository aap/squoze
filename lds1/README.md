# The LDS-1

Evans & Sutherland's Line Drawing System 1 of 1969, as a device of a
core: a display processor that fetches its own instructions and
coordinates from the core's memory, transforms them, clips them, divides
for perspective, and draws lines on a scope.  `ARCHITECTURE.md` is the
machine as the model has it, from the 1970 reference manual.

    lds1/cube                 # a cube turning, on the garden's screen

The first core to speak to device 130 has the display, and the display
works in that core's memory.  From then on time is counted in
instructions and held to the host's clock, so that the display and its
program see each other at the speed of 1970 (`run10 -f` lets it run
free, `-T seconds` stops it).  Other cores run alongside as they did.

What it draws goes to the screen (`../screen.c`), where it glows and
fades.  The pointer is the tablet's stylus: near when it is over the
window, touching with the button down.

| | |
|---|---|
| `lds1.c`, `lds1.h` | the display processor, matrix multiplier, clipping divider and scope |
| `lds1.b`, `lds1b.h` | the host's side in B: instruction words, starting and stopping |
| `cube.b` | a cube turning in perspective, the matrix made in B with `sin` and `cos` |
