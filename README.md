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

# Inspirations

* UNIX, Plan 9, Inferno
* Transputer
* PDP-10

# Things in the garden

Languages:
* PDP-10 machine code simulator with built-in DDT
* B compiler (B)
* PDP-10 assembler (B)
* B PDP-10 native code generator (lisp, external)

Various:
* garden.asm, fable's zen-garden
* interactive HAKMEM
* [sectorlambda]() for PDP10

# Ideas

## Multilingual environment

Various machine languages should be supported,
The rough set and interaction mode inspired by [blincolnlights]() and [rx-0](),
but others welcome too.

Currently:
* PDP-10 (KA10)

Some ideas:
* PDP-11
* PDP-1
* IBM 360
* CDC 1604

## Channel communication

An 18bit PDP10 address space is now considered small.
Could this constraint be a feature to build a neat system?
Take the transputer idea but replace the core with the PDP10.
What can we build with this?
Plan 9/Inferno-like channel communication comes to mind

## Languages

### Native LISP

Sketched a LISP on top of forth on the PDP-1 [flap]().

TODO: Implement this for PDP-10 and turn into a more complete system,
a bit like [mlisp]().

The B code generator could then live in the garden.

### BCPL

idea: implement INTCODE and see how it bootstraps

### XPL

would be nice to have: PL/I-like language for PDP-10

### metaII

already bootstrapped mentally [metaII](https://github.com/aap/metaII)

TODO: put this in the garden

### TMG

pdp-11 assembly source in unix v6. other versions available too

TODO: do something with TMG

## Geometry and Spinors

I think about division algebras, clifford algebras and spinors a lot.
Some p5.js [sketches](https://editor.p5js.org/aap/sketches)
and [dirac-toy](https://aap.github.io/dirac-toy/).

Recently built a funny 40-year spanning 3d pipeline [sgi_ge](not pushed yet).

TODO: think about a vector/quaternion coprocessor,
perhaps inspired by the GE.

## 3D graphics

A simple GL-style interface for actual 3D drawing.
Together with a geometry coprocessor this could be fun.

idea: 3D TRON lightcycle game for PDP10.

## 2D graphics

TODO: A raster display, for all sorts of drawing

ideas: raytracing, GUI

## GUI

Implemented a window system for Plan 9 [lola]().

TODO: experiment with GUIs in the garden.
Other inspiration may be acme, oberon, interlisp, xerox mesa and cedar.

All 2D and 3D drawing probably through something like plan 9's devdraw.

## Others

* Voynich script
