# Squoze garden

I like the concept of zen-gardening
and over the years I have tended to various things
that would do well in a computational zen garden.
So this is it. Most of what one finds in here are
things i enjoy and have played with or would like to play with more,
conceptually brought together and expanded
with the help of Claude Fable (and others to come).
This means some code in the repo may be mine,
some adapted by Claude from older sketches of mine,
some written from scratch,
hopefully kept simple.

See [Claude's readme](README_claude.md) for more technical details,
in particular how to run things.

# Inspirations

* UNIX, Plan 9, Inferno
* [Transputer](https://transputer.net/)
* PDP-10
* many others

# Things in the garden

TODO: this is kind of a duplicate of "Ideas"

Languages:
* PDP-10 machine code simulator with built-in DDT
* a self-hosted B system
	* B compiler
	* PDP-10 assembler
* B PDP-10 native code generator (lisp, external)
* a simple shell

Various:
* garden.asm, fable's zen-garden
* interactive HAKMEM
* [sectorlambda](https://jart.dev/lambda/) for PDP10
* metaII

# Ideas

This is a collection of ideas that I have for the garden.
Some of them are implemented,
others can be done without a lot of work (perhaps because of existing work),
others will need more.

## Multilingual environment

Various machine languages should be supported,
The rough set and interaction mode inspired by [blincolnlights](https://github.com/aap/blincolnlights) and [rx-0](https://github.com/aap/rx-0/),
but others welcome too.

Currently:
* PDP-10 (KA10)

Some ideas:
* PDP-11
* PDP-1
* IBM 360
* CDC 1604

## Channel communication

An 18 bit PDP-10 address space is now considered small.
Could this constraint be a feature to build a neat system?
Take the transputer idea but replace the core with the PDP10.
What can we build with this?
Plan 9/Inferno-like channel communication comes to mind

## Languages

### B ✓

B is a very simple untyped language for a word-addressed machine.
Famous (if at all) for being the predecessor of C.
As such it is a perfect match for the PDP-10 and this project.

It is our first first-class language,
it builds itself and various programs are written in it.

### Native LISP

Sketched a LISP on top of forth on the PDP-1 [flap](https://github.com/obsolescence/pidp1/tree/main/tapes/flap).

TODO: Implement this for PDP-10 and turn into a more complete system,
a bit like [mlisp](http://shithub.us/aap/mlisp/HEAD/info.html).

The B code generator could then live in the garden.

### BCPL

idea: implement INTCODE and see how it bootstraps

### XPL

would be nice to have: PL/I-like language for PDP-10

### metaII ✓

Originally bootstrapped mentally [metaII](https://github.com/aap/metaII).
Runs in the garde, together with Valgol I and II from Schorre's paper.

### TMG

pdp-11 assembly source in unix v6. other versions available too

TODO: do something with TMG

### ML

idea: SML is a neat language, would like to have it in the garden

TODO: check out [Concurrent ML](https://en.wikipedia.org/wiki/Concurrent_ML)?

### Inspiration

* occam (SEQ, PAR, ALT)

## Geometry and Spinors

I think about division algebras, clifford algebras and spinors a lot.
Some p5.js [sketches](https://editor.p5js.org/aap/sketches)
and [dirac-toy](https://aap.github.io/dirac-toy/).

Recently built a funny 40-year spanning 3d pipeline [sgi_ge](not pushed yet).

TODO: think about a vector/quaternion coprocessor,
perhaps inspired by the GE.

## Graphics

### 2D

idea: take the term "core image" literally: a picture to look at.
There are various ways to do this. Currently an RGB333 format for 4 pixels per word,
giving a 1024x1024 framebuffer.
Or bitmapped for running 1920x1080 fullscreen.

Uses SDL2 and supports the linux fb with `SDL_VIDEODRIVER=kmsdrm` (be careful with the latter though).

ideas: raytracing, GUI

### 3D

A simple GL-style interface for actual 3D drawing.
Together with a geometry coprocessor this could be fun.

idea: 3D TRON lightcycle game for PDP10.

### E&S LDS-1

We currently have a simulation of the E&S LDS-1, including bindings for B.

TODO: do more with this

## GUI

### Overlapped-window system

The approach popularized by smalltalk.

Implemented a window system for Plan 9 [lola](http://shithub.us/aap/lola/HEAD/info.html).

TODO: experiment with GUIs in the garden.
Other inspiration may be acme, oberon, interlisp, xerox mesa and cedar.

All 2D and 3D drawing probably through something like plan 9's devdraw.

### GRAIL

idea: implement a new take on the GRAIL system based on a RAND tablet
and a display for IBM 360.

Could use the LDS-1?

[video](https://www.youtube.com/watch?v=2Cq8S3jzJiQ)
[GRAIL](https://www.rand.org/content/dam/rand/pubs/research_memoranda/2005/RM5999.pdf)
[usage](https://www.rand.org/content/dam/rand/pubs/research_memoranda/2006/RM6001.pdf)
[implementation](https://www.rand.org/content/dam/rand/pubs/research_memoranda/2006/RM6002.pdf)

## Others

* Voynich script
