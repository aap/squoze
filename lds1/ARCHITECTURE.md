# Evans & Sutherland LDS-1 on a PDP-10/PDP-6 host: architecture reference for a behavioural simulator

This document distils four scanned Evans & Sutherland documents into a single
reference precise enough to write a behavioural simulator of the LDS-1 (Line
Drawing System 1) attached to a PDP-10 (or PDP-6) memory port and I/O bus.
Every statement carries a page reference; where the sources disagree, or a scan
could not be read, this is said explicitly rather than guessed.

Sources and the abbreviations used for page references:

| Abbrev | Document | Pages |
|---|---|---|
| SRM | *LDS-1 System Reference Manual*, January 1970 (`LDS-1_System_Reference_Man_Jan70.pdf`) | 74 pdf pages; cited as `SRM II-3 (pdf 25)` |
| REF | *U0800-1-1 Line Drawing System 1 Reference*, November 1970 (`U0800-1-1_Line_Drawing_System_1_Reference_Nov70.pdf`) | 260 pdf pages; cited as `REF 7-25 (pdf 99)` |
| CDM | *LDS-1 Clipping Divider Maintenance Manual*, 17 February 1970 (`LDS-1_Clipping_Divider_Maintenance_Feb70.pdf`) | 190 pdf pages; chapter 3 (algorithm), 4 (back panel), 5-8, 12-16 (cards) and appendix 19 read |
| BRO | *LDS-1/PDP-10 Display System* brochure (`LDS-1_Brochure.pdf`) | 16 pdf pages |

The Jan 1970 SRM and the Nov 1970 REF describe the same machine ten months
apart; where they differ (notably the DIR register and the ABS/REL
specification codes) both are given, and the Nov 1970 reading is the one a
simulator should prefer because the worked examples in REF are assembled
against it (see section 11).

Octal is used throughout for opcodes, register numbers and bit masks, as the
manuals do. PDP-10 bit numbering is used: bit 0 is the most significant bit of
the 36-bit word, bit 35 the least; "left half" is bits 0-17, "right half" bits
18-35.

---

## 1. System overview

The LDS-1 is an autonomous stored-program display processor that fetches its
own instructions and data from PDP-10 memory on a cycle-stealing basis through
a memory port (or memory port multiplexor) and is started, stopped and
inspected by the PDP-10 through the I/O bus (REF 1-1, pdf 7; REF 6-1, pdf 71).
It is an asynchronous pipeline of up to five units (REF 1-2, pdf 9; BRO p.4,
pdf 4):

1. **Channel Control** (also "display processor", "processor"): fetches
   instructions and coordinate data, keeps the stacks and counters, and sends
   commands plus data to the next unit.
2. **Character String Interpreter** ("character bubble", optional): unpacks
   character codes and dispatches through a table (REF 2-15, pdf 35).
3. **Matrix Multiplier** (optional): multiplies each 1x4 vector by a 4x4
   matrix; also iterates difference equations for curves and surfaces
   (REF 3-1, pdf 38).
4. **Clipping Divider** ("clipper"): clips each line or dot against a window
   (2D) or pyramid of vision (3D), performs the perspective division and the
   window-to-viewport mapping, keeps the current point, does hit testing,
   and does the "box" (symbol instancing) computation (REF 4-1, pdf 55).
5. **Line Generator and Display Scope(s)** (Adage DAC and vector generator):
   12-bit X, Y, Z-intensity, up to four scopes (REF 5-1, pdf 69).

Each unit works on a different line: while the scope paints one line the
clipper is working on the next, the matrix multiplier on the one after, and
the channel control is fetching yet another (BRO p.4, pdf 4). Coordinates are
stored in memory as pure numbers separate from the display code; the code
refers to them by address (BRO p.4).

Performance figures from the brochure (BRO p.2-3, pdf 2-3; p.5, pdf 5): up to
100,000 lines/s, matrix multiply 5 us (300 ns per multiplication), clipping
2-9 us per line, perspective division under 6 us, line generator 5-50 us per
line depending on length, 2500-3000 lines flicker-free, 12-bit DACs on a 10 by
10 inch area with 0.020 inch spot, scope up to 50 feet from the generator.
First LDS-1 delivered August 1969 (BRO p.12).

---

## 2. Word and number formats

### 2.1 Coordinates in memory

| Form | Word 0 | Word 1 | Source |
|---|---|---|---|
| 2D point | X in bits 0-17, Y in bits 18-35 | - | SRM I-2 (pdf 6); REF Fig 1.5 (pdf 14) |
| 3D point, no MM or MM inactive | X, Y | Zx (0-17), Zy (18-35) | REF Fig 1.5 (pdf 14) |
| 3D point, MM active | X, Y | Z (0-17), W (18-35) | REF Fig 1.5 (pdf 14) |

Each halfword is an 18-bit two's complement integer. The "page" (definition
space) runs from 400000 (most negative, lower left) to 377777 (upper right) on
each axis, centred on zero (SRM I-3, pdf 7; REF 1-4, pdf 16). When the
clipper is in 3D it fetches two contiguous words through RAR for *every* data
item, whether coordinates, parameters or register contents (REF 2-3, pdf 22).

A 3D point is interpreted by the clipper as [X, Y, Zx, Zy]: Zx is the Z
distance to use for X, Zy the one for Y, normally Zx = Zy = Z (REF AIII-2/3,
pdf 251-252). The matrix multiplier, by contrast, treats its input as the
homogeneous vector [X, Y, Z, W] (REF 3-1, pdf 38); the last column of the
transformation matrix is normally duplicated from the third so that the output
is [X', Y', Z', Z'] in the form the clipper expects (REF 9-23, pdf 204; REF
AIII-3, Fig AIII.1, pdf 252, 255).

Data forms (REF 1-4, pdf 16; REF 7-48/49, pdf 122, 124):

* **absolute**: data taken as is;
* **relative**: data added to the current point (for MM: added to the old
  matrix element);
* **size absolute**: two points, -D and +D (rectangle centred on the origin);
* **size relative**: two points, current - D and current + D. The current
  point is never altered by size forms, and the draw/move is between the two
  new points.

### 2.2 Clipper internal numbers

Clipper registers hold 20-bit two's complement components; an 18-bit halfword
is sign-extended into 20 bits when loaded, and the two-component registers are
40 bits, four-component registers 80 bits (SRM I-10, pdf 14; REF 8-24/25,
pdf 161-162). The hardware is built for up to 24 bits per component in groups
of 4 bits; in an 18-bit system one Ratio-and-Proportion card and one Register
card per section are omitted, giving a 20-bit field whose two high-order bits
are sign extension (CDM 4-3/4-4, pdf 56-57). The worst-case clipping time
figures are given both for 18-bit and 20-bit data (SRM A1-1, pdf 74).

Scope coordinates are 12 bits, -3777 to +3777 (REF 4-2, pdf 57; REF 12-1,
pdf 222). Only the 12 low-order significant bits drive the scope; the
viewport should lie within 774000..003777 or the picture wraps around (SRM
I-3, pdf 7). Only the upper 12 bits of the 20-bit X,Y answers reach the Adage
interface, the low 3 of the Adage's 15 input bits being grounded (CDM 4-10,
pdf 63); the DAC receives the high 15 bits of X, Y and Z (CDM 18-2, pdf 161).

### 2.3 Matrix multiplier numbers

Matrix elements are 18-bit two's complement signed fractions, binary point
immediately right of the sign bit: range +1-2^-17 ("01...1", written "1" in
the examples) to -1 (REF 3-4, pdf 47; REF AIII-2, pdf 251). The vector
components are whatever the user wants (integers or fractions, Fig 3.6 shows a
vector of three integers and one fraction against a matrix of fraction rows
with an integer bottom row; REF 3-5, pdf 49). Multiplication is fractional:
the 17 low-order bits of each product are lost and used for rounding (REF
3-4/3-5, pdf 47-49). Results sent to the clipper carry two extra high-order
bits (20 bits, sign-extended; range +4-2^-17 to -4) because an output component
is the sum of up to four products; these extra bits are lost when the result is
written to memory or back into matrix storage (REF 3-4, pdf 47). Note from
REF 3-5 (pdf 49): (-1)x(-1) is +1 in the extended form but -1 if truncated to
18 bits, so a sum of four such products is -4 (wrong) in 18 bits while three
are fine.

Homogeneous conventions (REF AIII-1, pdf 250): W is the scale factor, usually
1 for an absolute point; W = 1/2 means a point twice as far away; W = 0 is a
relative vector ([X,Y,Z,1] - [X',Y',Z',1] = [dX,dY,dZ,0]).

---

## 3. Channel Control

### 3.1 Registers

The Channel Control has sixteen 18-bit registers in a 16x18 fast register
memory plus three 36-bit buffers: MBR (memory buffer, with parity), RBR (read
buffer: data to external units, prefetched), WBR (write buffer: data from
external units to memory) (SRM II-1, pdf 23). Registers are 18 bits, labelled
bits 18-35 (REF 2-7, pdf 26). There is no register-to-register transfer:
processor registers can be stored only by pushing them (as LI instructions)
onto the marked stack, loaded only by load-immediate, and no path exists from
an external register to a processor register (SRM II-1, pdf 23).

| Addr (octal) | Name | Purpose |
|---|---|---|
| 0 | RAR | Read Address Register: pointer for data fetches, LOAD/STORE, and instruction fetch in EXECUTE mode; incremented after every use (once per 2D item, twice per 3D item). SRM II-3 (pdf 25); REF 2-8 (pdf 28) |
| 1 | WAR | Write Address Register: address for words written by the clipper (and tablet); incremented after each word. SRM II-3; REF 2-10 (pdf 30) |
| 2 | PC | Program Counter: instruction fetch in PROGRAM mode, incremented after fetch. SRM II-2 (pdf 24) |
| 3 | SP | Stack Pointer: points at the last *filled* location (stack grows toward lower addresses): decremented before a push, incremented after a peel. SRM II-2; REF 2-5 (pdf 24) |
| 4 | P1 | Temporary: left half of an indirect pointer word; character address in the CSI (not incremented there). REF 2-8 (pdf 28) |
| 5 | P2 | Temporary: right half of an indirect pointer word; also the holding register in every push, so `LIPSH P2,DATA` pushes the *new* data. SRM II-3 (pdf 25); REF 2-9 (pdf 29); REF 8-5 (pdf 142) |
| 6 | DSP | Data Sink Pointer: points at the first *unused* location (sink grows toward higher addresses): write then increment on SINK, decrement then read on RETRIEVE. SRM II-2; REF 2-5 |
| 7 | UR | Unassigned ("name") register, 18 bits, free for the program; saved/restored in context switches. SRM II-3 |
| 10 | RCR | Read Count Register: bit 18 sign, 19-35 count. Loaded with -(number of items) for REPEAT; incremented per item; repeat ends when it becomes positive (see 3.3 for the exact count). SRM II-3; REF 2-11 (pdf 31) |
| 11 | WCR | Write Count Register: counts words written to memory; when it goes positive the processor stops fetching but the pipeline drains, so up to 34 (REF 2-6, pdf 25; SRM says "9 or so", II-3) extra words may be written. |
| 12 | DIR | Directive register: modal bits; loaded with J/K pairs (set/clear/complement), holds the *status* of the functions, not the value loaded. REF 2-12 (pdf 32) |
| 13 | RSR | Repeat Status Register: copy of instruction bits 1-8 (plus 9-17) of the drawing instruction being repeated; `LI RSR,(RPTM)` can itself start a repeat. SRM II-3; REF 2-14 (pdf 34) |
| 14 | SR | Status Register: program flags and testable conditions (section 3.9). REF 2-13 (pdf 33) |
| 15 | MAR | Memory Address Register: cannot be loaded; may be pushed (records SP-1). SRM II-3; REF 2-10 |
| 17 | NEXT | Character String Interpreter: next 8-bit character code in bits 18-25. REF 2-7 (pdf 26); REF 2-16 (pdf 36) |

Assembler names and numbers: `RAR=0 WAR=1 PC=2 SP=3 P1=4 P2=5 DSP=6 UR=7 RCR=10
WCR=11 DIR=12 RSR=13 SR=14 NEXT=17` (REF AII-6, pdf 243; SRM Table 4.3, pdf 48).

### 3.2 DIR, the directive register

**November 1970 layout** (REF 2-12, pdf 32; values REF AII-7, pdf 244). Each
function has a J (set) and K (clear) bit; J=K=1 complements, J=K=0 leaves the
function unchanged:

| Bit | Name | Function |
|---|---|---|
| 18-19 | - | unused |
| 20 / 21 | JMMA / KMMA (100000 / 40000) | Matrix Multiplier Active. MMA=0 makes the MM transparent to drawing data (loads/stores still work). REF 3-5 (pdf 49) |
| 22 / 23 | JNO / KNO (20000 / 10000) | "No overlap" (not explained anywhere in the manuals; cleared at start-up) |
| 24 / 25 | J3D / K3D (4000 / 2000) | 3D: two words per data item everywhere (REF 2-3, pdf 22) |
| 26 / 27 | JDT / KDT (1000 / 400) | DO TWICE (raise the clipper input flag twice per memory access, second time with SWAP). Cleared automatically if 3D is set (REF 2-12) |
| 28 / 29 | - | J/K CDA "clipper active" - not implemented (REF 2-12) |
| 30-31 | - | unused |
| 32 / 33 | JSOH / KSOH (10 / 4) | Stop on HIT |
| 34 / 35 | JSOWCR / KSOWCR (2 / 1) | Stop on WCR positive |

Examples that assemble against this layout: `LI DIR,104000` = "3D, MM active"
(REF 9-20, pdf 201); `LI DIR,2000` = "2D directive" and `LI DIR,4000` = 3D
(REF 9-25, pdf 206; REF 9-18, pdf 199); `LI DIR,2400` = "2D, clear DO TWICE",
`LI DIR,1000` = "DO TWICE" (REF 9-32, pdf 213); `LI DIR,52405(PROGM)` in the
start-up routine clears MMA, NO, 3D, DT, SOH and SOWCR (REF 9-1, pdf 182).

**January 1970 layout** (SRM Table 4.5, IV-9/10, pdf 52-53) is a plain bit
vector and includes the clipper output modes which in the Nov 1970 machine
moved into the clipper's own CDIR register (section 5.3):

| Bit | Name |
|---|---|
| 18 | MM active |
| 19 | STOS scaled output to scope |
| 20 | STOM scaled output to memory |
| 21 | ZTOS Z to scope (depth cueing) |
| 22 | PTOM clipped page coordinates to memory |
| 23 | ATOM name to memory on hit |
| 24 | 3D |
| 25 | CURVE (lines in the negative-Z pyramid also displayed) |
| 26 | Surface mode (MM only) |
| 27 | MEF minimum effort (stop as soon as a visible point is found) |
| 28 | SELFX (X taken from INSTANCE) |
| 29 | SELFY |
| 30 | Dotted line (done by the scope) |
| 31 | Matrix output to memory |
| 32 | Matrix output to clipper |
| 33 | DO TWICE |
| 34 | Stop on WCR+ |
| 35 | Stop on HIT |

`LI DIR,244000` in the Jan 1970 3D example (STOS + ZTOS + 3D; SRM V-4, pdf
61) and `LI DIR,200200` / `200104` in the SELF example (SRM V-8, pdf 65) are
consistent only with this older layout. A simulator of a specific software
base must pick the matching layout; this document assumes Nov 1970 unless
stated.

### 3.3 Operating modes and instruction fetch

Four modes: PROGRAM, PEEL, EXECUTE, REPEAT (REF 2-2, pdf 19). Priority when
several are set: Repeat, then Execute (self-clearing, applies to one
instruction), then Program/Peel (mutually exclusive) (REF 7-3, pdf 77).
A mode change requested by an instruction takes effect *after* the instruction,
except REPEAT which applies to the instruction itself (REF 2-2, pdf 19; REF
7-48, pdf 122). Flow per mode (REF Fig 2.1, pdf 20-21):

* **PROGRAM**: fetch from PC, PC++; data accesses through RAR (RAR++ per word);
  then the mode change.
* **PEEL**: fetch from SP, SP++; otherwise as PROGRAM. PEEL continues until a
  peeled instruction marked PROGM (or any other mode) is executed (REF 8-4,
  pdf 141).
* **EXECUTE**: fetch from RAR, RAR++; data through RAR; then revert to the
  previous mode unless the executed instruction is itself marked XQTM (chaining)
  (REF 2-6, pdf 25; REF 8-7/8-8, pdf 144-145).
* **REPEAT**: re-execute the instruction held in RSR: data through RAR, RAR++
  (twice in 3D), RCR++ and SR sign updated after each item; drop back to the
  previous mode when RCR is positive (REF Fig 2.1, pdf 21; SRM II-3, pdf 25).
  A pause request is also tested after each item (SRM III-13, pdf 40).
  Entering REPEAT from a group 4-7 instruction increments RCR once before the
  first item (REF 7-48, pdf 122). The net effect, confirmed by every listed
  example, is: **load RCR with minus the number of items**, where an item is a
  data point (one word in 2D, two in 3D), a pointer word (group 5), or one
  dataless operation (group 6); a POLAA's setpoint counts as an item and LINAA
  with three lines needs -6 (REF 8-17, 8-19, pdf 154, 156; REF 9-3, 9-7, 9-18,
  pdf 184, 188, 199). The one exception, `N1=T1-L+1` in REF 9-5 (pdf 186) with
  the text "one greater than the number of data items", gives -4 for five
  words and appears to be a slip in the example.
* **Group 3** multiple transfers behave like a built-in repeat: register
  count SC-- per transfer, RAR++ (load/store), DSP++ (sink) or DSP-- (retrieve)
  (REF Fig 2.1, pdf 21).

The CPU may interrupt the LDS-1 at the end of any instruction and *during* a
repeat or multiple LOAD/STORE/SINK/RETRIEVE, because the state is in RSR; the
longest uninterruptible unit is one indirect 3D item, at most 6 memory cycles
(SRM I-18, pdf 22; REF 6-1/6-2, pdf 71-72).

### 3.4 Instruction word format

All instructions are one 36-bit word (REF 7-1, pdf 75; SRM III-1, pdf 28):

| Bits | Field | Meaning |
|---|---|---|
| 0-2 | group | 0 register load/push/mode; 1 reserved; 2 conditional load; 3 external register transmission; 4 draw direct; 5 draw indirect; 6 draw internal (MM curves); 7 character string interpreter |
| 3-8 | variant | group-dependent (below) |
| 9-12 | A | Channel Control register address (REG) |
| 13 | I | "indirect"/inhibit: do not load the immediate into REG; in group 2 inverts the condition; in group 3 "use RAR/DSP as is" |
| 14-17 | X | mode change (groups 0,3-7), condition number (group 2), register count (group 3) |
| 18-35 | immediate | data / address |

Assembler syntax `LABEL: OPCODE A,@DATA(X)`; `@` sets bit 13 (REF 7-1, pdf 75).
Every instruction (except group 2 when the condition fails) begins by loading
the immediate field into register A unless I=1 (SRM III-1, pdf 28). The
opcode octal digits are: first digit = group, next two digits = bits 3-8 as
two octal digits (e.g. `462` = group 4, bits 3-5 = 110, bits 6-8 = 010).

Mode-change field (X, bits 14-17) for groups 0 and 3-7 (REF 7-3, pdf 77; SRM
III-2, pdf 29):

| X | Effect |
|---|---|
| 0000 | nothing |
| 0001 | PROG mode, clear EXEQ and REPT |
| 0010 | PEEL mode, clear EXEQ and REPT |
| 0011 | clear EXEQ and REPT |
| 01xx | REPT mode, clear EXEQ (xx as above) |
| 10xx | EXEQ mode, clear REPT |
| 11xx | EXEQ and REPT |

Mnemonic values: `XQTM=10, RPTM=4, PEELM=2, PROGM=1` (REF AII-6, pdf 243).

### 3.5 Group 0: load immediate, push, mode

Bit 3 = P (push), bit 4 = M (mark), bits 5-8 unused (REF 7-2, pdf 76; SRM
III-5, pdf 32). Sequence:

1. The register addressed by A is copied into P2.
2. If I=0 the immediate is placed in register A.
3. If P=1, SP is decremented and the instruction `LI A,OLDDATA` is written at
   the location SP now addresses, where OLDDATA is the value held in P2 (so a
   push of P2 pushes the new value, and a push of SP uses the *new* SP as the
   push pointer, REF 8-5, pdf 142). If M=1 as well, the pushed word is
   `LI A,OLDDATA(OLDMODE)` with the current mode in its X field ("marked").
4. If X is non-zero it sets the mode of the next fetch.

The pushed word is thus an executable instruction; peeling means fetching
instructions from SP (REF 8-3, pdf 140). Only an I/O-bus DATAO or the
character interpreter can push EXECUTE mode as the marked mode (REF 2-5,
pdf 24). Stack entry layout: left half = `LI A,` opcode and register, right
half = old data (SRM I-13, pdf 17).

| Mnemonic | Definition | Function (REF 7-4..7-11, pdf 78-85; AII-8, pdf 245) |
|---|---|---|
| LI | `000 REG,DATA(MODE)` | load immediate |
| LIPSH | `040 REG,DATA(MODE)` | push old value, then load |
| LIPSHM | `060 REG,DATA(MODE)` | push old value marked, then load |
| PSH | `LIPSH ,@0` | push, register unchanged |
| PSHM | `LIPSHM ,@0` | push marked |
| NOP | `LI ,@0` | no-op (mode change only) |
| JMP | `LI PC,ADDR(MODE)` | jump |
| JMPPSH | `LIPSHM PC,ADDR(MODE)` | subroutine call: pushes `JMP return(PROGM)`; return with PEEL (REF 8-6/8-7, pdf 143-144) |
| NWSTK | `LIPSH SP,ADDR` | new stack at ADDR, old SP pushed on it (unmarked) |
| NWSTKM | `LIPSHM SP,ADDR` | same, marked |
| XQTA | `LI RAR,ADDR(XQTM)` | execute the instruction at ADDR (RAR then points past it, convenient for a repeat instruction whose data follows it, REF 8-8, pdf 145) |
| XQT | `NOP (XQTM)` | execute the instruction at RAR |
| RPT, PEEL, PROG | `NOP (RPTM/PEELM/PROGM)` | enter the mode |
| LIS (option) | `020 REG,DATA(MODE)` | LI, and (address of this instruction)+1 -> RAR (REF AV-1, pdf 258-259) |
| RJMP (option) | `LIS PC,ADDR(MODE)` | jump and point RAR past the RJMP: chains of non-contiguous repeat tables (`RJMP N1(XQTM)`) |

### 3.6 Group 2: conditional load / condition modification

Bits 3 = A "always", 4 = J, 5 = K, 6-8 unused, 9-12 REG, 13 I, 14-17 COND (REF
7-12, pdf 86; SRM III-7, pdf 34). First the load decision:

| A | I | COND | load? |
|---|---|---|---|
| 1 | 0 | - | always |
| 1 | 1 | - | never |
| 0 | 0 | 1 / 0 | yes / no (load if condition holds) |
| 0 | 1 | 0 / 1 | yes / no (load if condition does not hold) |

Then, *after* the test, J,K modify the condition: 00 none, 01 clear, 10 set,
11 complement (REF 7-12). Group 2 instructions wait until the pipeline is
clear because the condition may be produced by a later unit; LAL is therefore
slower than LI and is the right way to load WAR (REF 7-12, pdf 86; REF 8-1,
pdf 138).

Opcodes (REF 7-13..7-24, pdf 87-98; AII-9, pdf 246): `LIF=200, LIFCL=210,
LIFST=220, LIFCM=230, LAL=240, LALCL=250, LALST=260, LALCM=270`; `JIF..` =
same with REG=PC; `JAL..` = `LAL.. PC`; `CL=LALCL ,@0`, `ST=LALST ,@0`,
`CM=LALCM ,@0`; `STOP = ST (STOPF)` = `260` with I=1, X=17; `JIFDED = JIF
,(STOPF)`; `IJNRCR = JIFST ,(RCRN)` (jump if RCR < -1 then increment RCR,
equivalent to "increment then jump if still negative"), `IJNWCR` likewise
with WCRN, `IJPRCR = IJNRCR @0` (jump if RCR >= -1, then increment), `IJPWCR`.
Indirect bit effects (REF AII-1, pdf 237): LIF/JIF/IJ reverse the decision,
JAL with @ never jumps, NWSTK with @ does not change SP.

### 3.7 Conditions and the status register SR

Condition numbers (REF AII-6, pdf 243; REF 8-11, pdf 148) and their SR bits
(REF 2-13, pdf 33):

| Cond | Name | SR bit | Meaning |
|---|---|---|---|
| 0-3 | PF0-PF3 | 18-21 | program flags, free |
| 4 | PF4 | 22 | tablet control / read signal |
| 5, 6 | PF5, PF6 | 23-24 | tablet Z values |
| 7 | PF7 | 25 | lorgnette clock (valid when 0) |
| 10 | RCRN | 26 | RCR < -1 (set whenever RCR is altered; clearing it is a no-op, setting or complementing it *increments RCR*) |
| 11 | WCRN | 27 | WCR < -1, same rules |
| 12 | HITF | 28 | hit flag: a setpoint, dot or any part of a line fell within the window. Cleared by `CL (HITF)`, CONO bit 29, or LI SR |
| 13 | AICF | 29 | area in common (section 5.8) |
| 14-16 | PF14-16 | 30-32 | lorgnette colour code phases 0-2 |
| 17 | STOPF | 33 | program stop flag; set -> processor stops |

The Jan 1970 SR had bits 22-25 and 30-32 missing (SRM Table 4.9, pdf 55).
The SR as a whole may be loaded (`LI SR,0`) and pushed, but unit-driven bits
are overwritten by the units (REF 8-12/8-13, pdf 149-150).

### 3.8 Group 3: external device register transmission

Format (REF 7-25, pdf 99): bits 3-4 = 00 LOAD, 01 STORE, 10 RETRIEVE, 11
SINK; bits 5-8 = DEV (device and manner); 9-12 = REG (first external
register); 13 = I; 14-17 = COUNT (0 means 16); 18-35 = ADDRESS. These
instructions wait for the pipeline to settle. Algorithm:

1. If I=0: ADDRESS -> RAR (load/store) or DSP (sink/retrieve). The
   sink/retrieve mnemonics are defined with I=1 so DSP is not disturbed.
2. Transfer one register: LOAD reads memory[RAR] (two words in 3D) into the
   register; STORE writes it to memory[RAR]; SINK writes it to memory[DSP]
   then DSP++; RETRIEVE does DSP-- then reads memory[DSP] into the register.
3. REG++ (load, store, sink) or REG-- (retrieve: so registers come back in
   the reverse order they were sunk; REF 8-28, pdf 165); RAR++ / DSP as above;
   COUNT--; repeat while COUNT != 0.

DEV field (REF 7-26/7-27, pdf 100-101):

| DEV | Load / retrieve manner | Abbrev |
|---|---|---|
| 0 | Clipper absolute: copy | CLA |
| 1 | Clipper relative: SAVE + data | CLR |
| 2 | Clipper size absolute: data -> second two components, -data -> first two (2D, registers 14-17 only) | CLSA |
| 3 | Clipper size relative: SAVE+data -> second half, SAVE-data -> first half (2D, 14-17 only) | CLSR |
| 4 | Matrix Multiplier absolute | MM |
| 5 | MM relative (element-by-element add); in STORE position: NORMALIZE; in SINK/RETRIEVE position: "and slide" | MMR |
| 6 | MM product: vector x matrix (not A) -> row of A; in STORE position: PUSHMM; in RETRIEVE position: POPMM | MMP |
| 7 | MM directive register | MDIR |
| 14 | Character bubble | CB |
| 16 | SBKL (switches, buttons, knobs, lights) | SBKL |
| 17 | additional SBKL registers | - |

Legal DEV for STORE and SINK: 0, 4, 7, 14, 16, 17 (plus the special meanings
of 5 and 6); all load DEVs are legal for RETRIEVE (REF 7-27, pdf 101).

Complete opcode list (REF AII-10, pdf 247; structures REF 7-28..7-46, pdf
102-120):

| Mnemonic | Opcode | Function |
|---|---|---|
| LOCLA | `300 REG,ADDR(N)` | load N clipper registers absolute |
| LOCLR | `301` | relative |
| LOCLSA | `302` | size absolute (REG = 14-17) |
| LOCLSR | `303` | size relative (REG = 14-17) |
| LOMM | `304 ROW,ADDR(N)` | load N matrix rows |
| LOMMR | `305` | add to N rows |
| LOMMP | `306 ROW,ADDR(N)` | multiply N vectors from memory by the matrix containing ROW, results into the corresponding rows of A (ROW: high 2 bits = matrix, low 2 bits = first result row; N <= 4) |
| LOMDIR | `307 ,ADDR(1)` | load MM directive |
| LOCB | `314` | load character bubble registers |
| LOSBKL | `316` | load SBKL; `LOLITS = LOSBKL 6,ADDR(1)` |
| STCL | `320 REG,ADDR(N)` | store clipper registers |
| STMM | `324` | store matrix rows |
| NOMM | `325 ,@0(MAXSHIFT)` | normalize A (shift left until some element >= 1/2 in magnitude or MAXSHIFT shifts; 0 = 16); ignored in 2D (a22 is taken as 1); REF 7-35 (pdf 109), 8-38 (pdf 175) |
| PUSHMM / POPMM | `326` and `366 ROW,(N)` | copy rows of A into N rows from ROW / copy N rows from ROW into A. *The sources disagree about which opcode is which; see section 11.* |
| STMDIR | `327 ,ADDR(1)` | store MM directive |
| STCB | `334` | store character bubble |
| STSBKL | `336`; `STKNOB = STSBKL NUM,ADDR(N)`; `STSWCH = STSBKL 4,ADDR(1)` | store SBKL |
| RTCLA | `340 REG,@(N)` | retrieve N clipper registers counting backwards from REG |
| RTCLR / RTCLSA / RTCLSR | `341 / 342 / 343` | retrieve relative / size absolute / size relative (2D only) |
| RTMM | `344 ROW,@(N)` | retrieve matrix rows backwards |
| RTMMS | `345` | retrieve and slide: before each load copy the old row into the same row of A |
| RTMDIR | `347 ,@0(1)` | retrieve MM directive |
| RTCB / RTSBKL | `354 / 356` | |
| SKCL | `360 REG,@(N)` | sink clipper registers |
| SKMM | `364` | sink matrix rows |
| SKMMS | `365` | sink and slide: after each store replace the sunk row with the same row of A (with N=4 the data sink + matrix B + matrix A form a push-down stack of matrices, REF 8-36, pdf 173) |
| SKMDIR | `367 ,@0(1)` | sink MM directive |
| SKCB / SKSBKL | `374 / 376` | |

2D/3D rules for the clipper (REF 7-27, pdf 101; REF 8-25, pdf 162): in 2D
one memory word loads one two-component register (left half -> first
component, right half -> second); in 3D two words load one four-component
register, and the *only* legal manner is absolute. A four-component register
loaded in 2D with manner absolute or relative gets its first two components
(L,B) from SAVE and the data word (absolute) or SAVE+data (relative) in the
second two (R,T); with size manners it gets [-D,+D] or [SAVE-D, SAVE+D].
Example `LOCLR WIND,[dX,dY](1)` with SAVE = [X1,X1,Y1,Y1] gives WINDOW =
[X1, X1+dX, Y1, Y1+dY] (REF 9-14, pdf 195). Two-component registers cannot be
transmitted at all in 3D; switch to 2D first (REF 8-30, pdf 167).

### 3.9 Groups 4-7: drawing instructions

Format (REF 7-47, pdf 121; SRM III-12, pdf 39): bits 0-2 group; 3-5 DS
(drawing sequence); 6-8 SS (specification sequence); 9-12 REG (usually RAR =
0); 13 I (do not load RAR); 14-17 MODE; 18-35 immediate (usually the data
address). Execution:

1. immediate -> REG unless I;
2. instruction bits 1-8 (type, DS, SS) copied into RSR bits 18-26, bits 9-17
   into RSR 27-35 (REF 2-14, pdf 34; SRM Table 4.8, pdf 55);
3. the MODE field is examined; if it asks for REPEAT, RCR is incremented
   (REF 7-48, pdf 122);
4. group 4 (DD, "draw direct", 400): fetch one word (2D) or two (3D) from
   memory[RAR], RAR++ per word; interpret per SS; send to the next unit per DS;
5. group 5 (DI, "draw indirect", 500): fetch the pointer word at RAR (RAR++),
   left half -> P1, right half -> P2; fetch the item at P1 (1 or 2 words) and
   draw it, then the item at P2 and draw it; P1 and P2 are incremented as used.
   One pointer word therefore yields *two* drawing operations, and RCR counts
   pointer words (REF 7-47; REF 8-21, pdf 158);
6. group 6 (DN, "draw internal", 600): no memory data; the matrix multiplier
   iterates its difference equation and supplies the point (REF 7-47);
7. group 7 (DOCHAR, 700): character interpretation (section 3.12);
8. in REPEAT mode, after each item RCR++ and the sign is tested; the DS and SS
   state machines advance one state per item.

The DS field is a two-state machine: the value written in the instruction is
the *starting* state and the machine steps per item (REF Fig 7.1, pdf 123;
SRM Fig III.2, pdf 42). Bits 3-5 (octal digit of the opcode's second digit):

| Name | DS | Sequence |
|---|---|---|
| LS | 60 (110) | set, draw to, set, draw to, ... (LINes) |
| LT | 70 (111) | draw to, set, draw to, set, ... |
| PO | 30 (011) | set, draw to, draw to, ... (POLygon) |
| TO | 20 (010) | draw to, draw to, ... |
| SS | 40 (100) | set, draw from, draw from, ... (STAR) |
| FR | 50 (101) | draw from, draw from, ... |
| DT | 10 (001) | dot, dot, ... |
| BX | 00 (000) | box, box, ... |

The SS field similarly (REF 7-49, pdf 124; REF AII-11, pdf 248):

| Name | SS Nov70 | SS Jan70 (SRM IV-7, pdf 50) | Sequence |
|---|---|---|---|
| RX | 7 | 6 | relative, absolute, relative, absolute, ... |
| AX | 6 | 7 | absolute, relative, absolute, ... |
| RA | 3 | 3 | relative, then absolute, absolute, ... |
| AB | 2 | 2 | absolute, absolute, ... |
| AR | 4 | 4 | absolute, then relative, relative, ... |
| RE | 5 | 5 | relative, relative, ... |
| SL | 1 | 1 | size relative, ... |
| SA | 0 | 0 | size absolute, ... |

Note the RX/AX swap between the two manuals (section 11). The meaning of the
five drawing types (REF 7-48, pdf 122; SRM I-8, pdf 12):

* **set** (SETPT): move to the point without drawing; it becomes the current
  point (clipper SAVE); HIT is set if it lies in the window.
* **draw to**: draw from the current point to the new point; the new point
  becomes current.
* **draw from**: draw from the current point to the new point; current point
  unchanged.
* **dot**: move to the point and intensify it; it becomes current.
* **box**: the box operation (section 5.8); draws nothing.

Named instructions (REF 7-51..7-62, pdf 126-137; REF AII-12, pdf 249):

| Mnemonic | Opcode | Definition and use |
|---|---|---|
| SETPTA / SETPTR | 462 / 465 | `DD+LS+AB` / `DD+LS+RE`: set point absolute / relative |
| DRAWTA / DRAWTR | 422 / 425 | `DD+TO+AB/RE`: draw to; with RPTM and RCR=-N draws N connected lines |
| DRAWFA / DRAWFR | 452 / 455 | `DD+FR+AB/RE`: draw from (current point unchanged) |
| LINAA / LINAR / LINRA / LINRR | 462 / 466 / 467 / 465 | `DD+LS+AB/AX/RX/RE`: unconnected lines; RCR = -(setpoints + draws) |
| LINIAA / LINIAR / LINIRA / LINIRR | 562 / 566 / 567 / 565 | indirect lines: each pointer word gives both endpoints; RCR = -(pointer words) |
| POLAA / POLAR / POLRA / POLRR | 432 / 434 / 433 / 435 | `DD+PO+AB/AR/RA/RE`: setpoint then draw-to's; RCR counts the setpoint too |
| POLIAA / POLIAR / POLIRA / POLIRR | 532 / 534 / 533 / 535 | indirect polygon |
| STARAA / STARAR / STARRA / STARRR | 442 / 444 / 443 / 445 | setpoint then draw-from's |
| DOTSAA / DOTSAR / DOTSRA / DOTSRR | 412 / 414 / 413 / 415 | dots |
| BOXA / BOXR / BOXSA / BOXSR | 402 / 405 / 400 / 401 | box: master LB = current point and RT = data (A); RT = current + data (R); master = [-D, +D] (SA); [cur - D, cur + D] (SR) |
| SETCRV / DRACRV / POLCRV / DOTCRV / NEWCRV | 662 / 622 / 632 / 612 / 602 | `DN+LS/TO/PO/DT/BX+AB ,@0` curve instructions (section 4.5) |
| DOCHAR | 700 | characters |
| THRURR, LISR (user OPDEFs in examples) | 421 | `DD+TO+SL`: draw-to size-relative, a line from cur-D to cur+D |

Any CC register may be loaded by the REG field of a drawing instruction
(`SETPTA DIR,004000` = `LI DIR,004000; SETPTA @`), and the usual forms are
`CMD ADDR`, `CMD @` (RAR already correct), `CMD ADDR(RPTM)` and `CMD @(RPTM)`
(REF 8-14/8-15, pdf 151-152). The assembler supplies indirect forms only for
LINES and POLYGON and no size-absolute/relative line mnemonics, but any
`GN+DS+SS` combination is a legal instruction (REF 8-23, pdf 160; REF 7-49).

### 3.10 What a drawing instruction sends to the next unit

For each item the Channel Control raises the clipper (or matrix multiplier)
input flag with the data word(s) on the 36-bit IN bus and a *command* word
(SRM Table 4.7, IV-11, pdf 54):

| COMMAND bit | Meaning |
|---|---|
| 0 | fetch/load matrix multiplier (group 3 addressed to the MM) |
| 1 | fetch/load clipper (group 3 addressed to the clipper) |
| 2-3 | drawing type: line (draw), setpoint, box, dot |
| 4-5 | 00 retrieve, 01 load, 10 sink, 11 store |
| 6 | size |
| 7 | relative |
| 8 | from |
| 9-12 | external register address |
| 13 | privileged (set when the instruction came by DATAO; permits loading the scope PERMIT bits) |
| 14-17 | missing |
| 18-33 | copies of DIR |

The clipper's own view of this word (its 16-bit "directive", CDM 16-1..16-5,
pdf 139-144, Fig 16.1 pdf 143) decodes as: bits 1-4 drawing/transmission
command (`000x` LINE, `001x` SETPOINT, `010x` BOX, `011x` DOT, `1xx0` LOAD,
`1xx1` FETCH, where FETCH is a clipper-to-memory transfer); bits 5-8 register
address and length (LONG = double word = four-component register, ODD = single
word into registers 1 and 3, i.e. the left/bottom halves, EVEN = into
registers 2 and 4, the right/top halves; plus a 3-bit storage register code
0 SAVE, 1 VIEWPORT, 2 WINDOW, 3 INSTANCE, 4 NAME, codes > 4 address the counters
and the select/intensity latches); bit 9 SIZE; bit 10 FROM; bit 11
ABSOLUTE/RELATIVE (1 = relative); bit 12 MORE (a second data word with Z,Z
follows); bits 13-15 poke inhibit / SELF; bit 16 WIDE (72-96 bit loads, MM
systems only). Bits 17-26 of the directive cable carry the scope select
"privileged" line and the CDIR output-mode bits STOS, STOM, ZTOS, PTOM, NTOM,
3D, CURVE, MEF to the Adage interface (CDM 4-11..4-13, pdf 64-66; CDM 18-6,
pdf 165). The clipper answers with MD(1) (= FETCH) and MD(2) (= bit 13): both
high -> the processor uses DSP as the memory address for the words the
clipper sends (sink); MD(1) only -> RAR (store); MD(1) low during clipper
output -> WAR (drawing output to memory) (CDM 16-5/16-6, pdf 144-145).

Per instruction, what is sent and what the clipper does with it (data D = the
1-word 2D or 2-word 3D item, S = the clipper's SAVE register before the item;
derived from the DATA/SIZR/SIZA/DOTT/ENDR/ENDN steps, CDM 3-7..3-14, pdf 17-24,
and REF 8-15..8-20, pdf 152-157):

| Instruction item | Command sent | Clipper result |
|---|---|---|
| SETPT absolute | setpoint, absolute | N = D; SAVE <- D; HIT set if D inside; nothing drawn; AGREE cleared |
| SETPT relative | setpoint, relative | SAVE <- S + D |
| DRAW TO absolute | line, absolute | P = S, N = D; SAVE <- D; segment P-N clipped and drawn (MOVE P only if AGREE was clear, then DRAW N) |
| DRAW TO relative | line, relative | P = S, N = S + D; SAVE <- N |
| DRAW FROM absolute | line, from, absolute | P = D, N = S; SAVE unchanged (= N); segment drawn from D to S |
| DRAW FROM relative | line, from, relative | P = S + D, N = S; SAVE unchanged |
| DOT absolute / relative | dot, abs/rel | P = N = D or S + D; SAVE <- N; HIT COUNT++ if inside; one point intensified |
| any draw, size absolute | size, absolute | P = -D, N = +D; SAVE unchanged |
| any draw, size relative | size, relative | P = S - D, N = S + D; SAVE unchanged |
| BOX absolute / relative / size abs / size rel | box + manner | master = [S, D] / [S, S+D] / [-D, +D] / [S-D, S+D]; window and viewport recomputed (5.8); SAVE unchanged |
| LOCLx REG | load, manner, register | register <- D, S + D, [-D,+D] or [S-D,S+D] (3.8) |
| STCL / SKCL REG | fetch (store / sink), register | clipper sends the register's word(s) back (left/bottom word first, then right/top for a four-component register) |

In 3D the same holds with four components [X, Zx, Y, Zy] and two data words.
Precisely what reaches the clipper's accumulators at each step is given in
section 5.5. With the matrix multiplier active the data word(s) go to the MM
first, which forwards [X',Y'],[Z',W'] to the clipper if MOC is set and/or to
memory if MOM is set (REF 3-6, pdf 51).

DO TWICE (DIR) makes the processor raise the clipper input flag twice for
each memory access, the second time with SWAP asserted so that X and Y are
interchanged; it is used with SELF modes to plot both halves of a word (SRM
IV-10, pdf 53; REF 9-31, pdf 212; CDM 4-5, pdf 58 explains SWAP as the X/Y
cable interchange).

### 3.11 Stacks, subroutines, loops

* `PSH REG` writes `LI REG,value` at --SP; `PEEL` (or `(PEELM)` on any group
  0/4-7 instruction) fetches from SP++ until a marked instruction restores
  PROG mode. The marked push must be the *first* pushed in a series so it is
  the last peeled (REF 8-3/8-4, pdf 140-141).
* `JMPPSH SUBR` pushes `JMP return(PROGM)` and jumps; the subroutine pushes
  what it will clobber with `LIPSH`/`PSH` and ends with `PEEL` (REF 8-6/8-7,
  pdf 143-144).
* `XQTA T1` with `T1: POLAA RCR,-4(RPTM)` followed by its data executes the
  polygon with RAR already pointing at the data; a chain is formed by giving
  each repeat instruction `(RPTM+XQTM)` so that after the repeat the next
  instruction is fetched from RAR (REF 8-8, pdf 145; REF 9-5/9-6, pdf
  186-187).
* Loops: `LI RCR,-N ... IJNRCR LOOP` (REF 8-9, pdf 146).
* Context save for timesharing: the SAVV/RESTOR routines (REF 9-27..9-30, pdf
  208-211; SRM V-13..V-16, pdf 70-73) push, via DATAO, a new stack, SR and PC
  marked, then run LDS-1 code that pushes DSP, WAR, RAR, UR, RCR, WCR, DIR,
  RSR, sinks all 14 (octal) clipper registers (`SKCL SAVELB,(14)`), pushes DSP
  marked and STOPs. The saved table (addresses -14..-1 relative to USERSV) is
  `LI DSP,(PROGM); LI RSR; LI DIR; LI WCR; LI RCR; LI UR; LI RAR; LI WAR;
  LI DSP,(PROGM); LI PC,(PROGM); LI SR,(PROGM); LI SP,(PROGM)` followed by a
  14-word block for the clipper.

### 3.12 Character String Interpreter (group 7)

Two 36-bit registers (REF 2-15..2-17, pdf 35-37; REF 8-41..8-44, pdf
178-181): CHAR (device register 0) holds the current packed word; FONT
(register 1): bits 0-5 POINTER (bits to the right of the end of the next
character), 8-11 SIZE (bits per character), 12 E (take pointer and size), 14 J
/ 15 K (hardware character generator on/off), 18-35 BASE (dispatch table
address). `DOCHAR ADDR(RPTM)` with RCR = -(characters): (1) ADDR -> RAR; (2)
memory[RAR] -> CHAR; (3) RAR++; (4) extract SIZE bits whose right edge is at
bit 35-POINTER; (5) fetch the instruction at BASE + code; (6) POINTER -= SIZE;
(7) execute that instruction (if the hardware generator recognises the code
it draws it instead); (8) RCR++, stop if non-negative; (9) if POINTER >= 0 go
to 4; (10) else POINTER = 36 - SIZE and go to 2. A POINTER value above 47
(octal) self-initialises to 36-SIZE. The dispatch table holds `JMPPSH
CHARn(PROGM)` entries; the character subroutine pushes RAR, RCR, RSR, draws
with relative instructions and PEELs back into REPEAT mode, where RSR returns
control to the interpreter. A terminating character may be `NOP (PROGM)`.
The 8-bit NEXT register (CC register 17) holds the extracted code.

---

## 4. Matrix Multiplier

### 4.1 Register array

Sixty-four 18-bit registers arranged as four 4x4 matrices A, B, C, D, plus a
36-bit directive register MDIR (REF 8-34, pdf 171; REF 3-1, pdf 38). Row
addresses (REF Fig 3.1, pdf 39): A = rows 0-3 (a00..a03 is row 0), B = rows
4-7, C = rows 10-13, D = rows 14-17. The row is the unit of transmission: in 3D
one row is two memory words (word 0: elements 0 and 1 in the two halves, word
1: elements 2 and 3); in 2D one word loads elements 0 and 1 only and elements
2, 3 are inaccessible (REF Fig 3.1; REF 7-27, pdf 101; REF 8-34, pdf 171).

A is the transformation applied to data; B, C, D are scratch (push/pop/slide
targets, or multiplicands for LOMMP) (REF 3-2, pdf 42).

### 4.2 The product

Row vector times matrix (REF Fig 3.2, pdf 41): with A = [r00 r01 r02 h03 /
r10 r11 r12 h13 / r20 r21 r22 h23 / t30 t31 t32 h33],

    X' = r00 X + r10 Y + r20 Z + t30 W
    Y' = r01 X + r11 Y + r21 Z + t31 W
    Z' = r02 X + r12 Y + r22 Z + t32 W
    W' = h03 X + h13 Y + h23 Z + h33 W

i.e. row i of A multiplies input component i, column j gives output j
(translation lives in the bottom row). In 2D the input is augmented to [X Y 1]
for absolute data and [X Y 0] for relative, only the 3x2 top-left of A is
used (a22 taken as 1) and W' is not computed (REF 3-2, pdf 42; REF Fig 3.3,
pdf 43; REF 8-38, pdf 175):

    X' = r00 X + r10 Y + t20 W,   Y' = r01 X + r11 Y + t21 W.

Arithmetic is as in section 2.3: 18-bit fraction products, low 17 bits used
for rounding, accumulation of four products carried with two extra bits to the
clipper. The example in REF 9-23 (pdf 204) spells out the cart: X' = X cos -
Z sin + TX; Y' = Y + TY; Z' = X sin + Z cos + TZ, with the fourth column equal
to the third so the clipper receives [X' Y' Z' Z'].

Products of matrices: `LOMMP ROW,ADDR(N)` multiplies N vectors from memory by
the *whole* matrix in which ROW lies (B, C or D; not A, which changes after
each row) and deposits each result in the corresponding row of A; e.g. `LOMMP
4,INMAT(4)` computes INMAT x B -> A (REF 7-34, pdf 108; REF 8-35, pdf 172).
Associativity V (Mw Mc) = (V Mw) Mc is what makes concatenation work (REF
9-23, pdf 204).

### 4.3 Data flow of one vector

With DIR MMA = 1 and MDIR MOC = 1: the Channel Control sends the data word(s)
and command to the MM; the MM forms [X',Y',Z',W'] (2D: [X',Y']) and passes
the command and the result on to the clipper (MOC) and/or to memory (MOM,
written at WAR) in the format word 0 = X',Y'; word 1 = Z',W' (REF 3-6, pdf
51). With MMA = 0 the unit is transparent (data passes unchanged) but
register loads and stores still work (REF 3-5, pdf 49). The hidden SWAP
directive (from DO TWICE) exchanges the halves of the input word whether or
not MMA is set (REF 3-5). Time: 6 to 10 us per vector depending on the MM
clock setting (REF AI-1, pdf 235); brochure: 5 us (BRO p.3).

### 4.4 MDIR, the MM directive register

Loaded by `LOMDIR ADDR` / `RTMDIR`, stored by `STMDIR` / `SKMDIR`; best done
in 2D (in 3D the transfer is two words) (REF 8-34, pdf 171). Layout, REF Fig
3.8 (pdf 54), confirmed by the assembled constants `D1: 001045,,010000`
("T=00, MOC, CURVE") and `D2: 000060,,0` ("T=10") in REF 9-25 (pdf 206) and
`MD: XWD 11020,0` ("MOC on") in REF 9-21 (pdf 202):

| Bit | Load / retrieve format | Store / sink format |
|---|---|---|
| 0-7 | unused | unused |
| 8 | J MOC (matrix output to clipper) | MOC = 1 |
| 9 | K MOC | MOC = 0 |
| 10 | J MOM (matrix output to memory) | MOM = 1 |
| 11 | K MOM | MOM = 0 |
| 12 | take TM (bits 13-14 valid) | always 1 |
| 13 | TM(1) | TM(1) |
| 14 | TM(0) | TM(0) |
| 15 | J MCURVE | MCURVE = 1 |
| 16 | K MCURVE | MCURVE = 0 |
| 17 | take Q | always 1 |
| 18-35 | Q (3D curve step, a fraction) | Q |

TM, the transpose map (REF 3-6, pdf 51): 00 none; 01 rows and columns
exchanged (each matrix transposed); 10 columns and "rods" exchanged; 11 rods
and rows exchanged, where a rod runs through the same element of A, B, C, D.
MOC and MOM are ignored when MMA = 0. The quick-reference values printed in
REF AII-7 (pdf 244) (`JMOC=10000000000` etc.) are one octal digit too large
for all bits but TAKEQ and are inconsistent with the assembled examples;
Fig 3.8 is taken as authoritative (section 11).

### 4.5 Curves and surface patches

With MCURVE set, the group 6 instructions draw from data held in A (REF 3-3,
pdf 44; REF 7-47, pdf 121; REF 7-60/7-61, pdf 135-136):

* **2D** (REF Fig 3.4a, pdf 45): A rows are [r00 r01], [r10 r11], [tx ty],
  [x y]. SETCRV sends [x,y] + [tx,ty] to the clipper as a set point. Each
  DRACRV/DOTCRV iteration computes [x,y] <- [x,y][R] and sends [x,y] + [tx,ty];
  with the rotation matrix R = [cos a, sin a; -sin a, cos a] this walks a
  circle of radius |[x,y]| about (tx,ty): `LOMM 0,A(4); POLCRV RCR,-201(RPTM)`
  draws a circle centred at (40000, 20000) radius 100000 (REF 8-39/8-40, pdf
  176-177).
* **3D** (REF Fig 3.4b, pdf 46): per iteration row0 += Q x row1; row1 += Q x
  row2; row2 += Q x row3; row3 unchanged; row0 -> clipper. Q is MDIR bits
  18-35. This is a cubic difference equation (REF 9-25, pdf 206).
* **NEWCRV** (602) performs one iteration along the rods: A += Q B; B += Q C;
  C += Q D, all 16 elements, so that a family of curves (a surface patch) is
  produced; with TM = 10 the same patch is drawn the other way (REF 3-4, pdf
  47; REF 9-25, pdf 206). The REF 9-25 program (16 rows loaded by `LOMM
  0,ARRAY(0)`, `SKMM 0,(4)`, `POLCRV (RPTM+PEELM)` with RCR = -41, `RTMM 3,(4)`,
  `NEWCRV`, 100 (octal) curves) takes 1318 memory cycles for 4096 lines, about
  30 frames/s (REF 9-26, pdf 207).
* RCR for POLCRV = -(lines + 1); for DRACRV = -(points); DOTCRV does not dot
  the initial point (REF 8-39/8-40).

### 4.6 Push, pop, slide, normalize

`PUSHMM ROW,(N)`: rows ROW.. of the other matrix <- rows of A. `POPMM`: A <-
those rows (the other matrix is not restored). `SKMMS` / `RTMMS` do the same
through the data sink and *do* restore (REF 8-36/8-37, pdf 173-174). `NOMM`:
in 3D shift every element of A left until some element is between 1/2 and 1
in magnitude or MAXSHIFT shifts were done (0 = 16); the transformation is
unaffected because the common factor cancels in the perspective division;
pointless unless a33 != 1 and should be done *before* concatenation (REF
8-38, pdf 175).

---

## 5. Clipping Divider

### 5.1 Registers visible to the program

All components are 20-bit two's complement (section 2.2). Register addresses
as seen in the REG field of group 3 instructions (REF Fig 4.1, pdf 56; REF
8-24, pdf 161; SRM Fig I.4, pdf 16):

| Addr | Name | Left half (component 1 / 3) | Right half (component 2 / 4) |
|---|---|---|---|
| 0 | SAVELB | SAVE LEFT (X) | SAVE BOTTOM (Y) |
| 1 | SAVERT | SAVE RIGHT (X in 2D, Zx in 3D) | SAVE TOP (Y / Zy) |
| 2 | VIEWLB | VIEWPORT LEFT | VIEWPORT BOTTOM |
| 3 | VIEWRT | VIEWPORT RIGHT | VIEWPORT TOP |
| 4 | WINDLB | WINDOW LEFT | WINDOW BOTTOM |
| 5 | WINDRT | WINDOW RIGHT | WINDOW TOP |
| 6 | INSTLB | INSTANCE LEFT | INSTANCE BOTTOM |
| 7 | INSTRT | INSTANCE RIGHT | INSTANCE TOP |
| 10 | NAME | NAME L | NAME R |
| 11 | CDIR (Nov70) / NAMERT (Jan70) | clipper directive | unused |
| 12 | HITANG | hit, corner, edge counts | angle counts Q1-Q4 |
| 13 | SELINT | SELECT : PERMIT | INTENSITY |
| 14 | SAVE | = SAVELB + SAVERT (four components [L, R, B, T] = 2D [X,X,Y,Y], 3D [X,Zx,Y,Zy]) | |
| 15 | VIEW | VIEWLB + VIEWRT | |
| 16 | WIND | WINDLB + WINDRT | |
| 17 | INST | INSTLB + INSTRT | |

A four-component register is written as [L, R, B, T] (REF 9-13, pdf 194):
L and B from the LB word, R and T from the RT word. Component order inside
the hardware is [X-A, X-B, Y-A, Y-B] = [1, 2, 3, 4] = [L, R, B, T] with the
A ("odd") side being the left/bottom storage register and the B ("even")
side the right/top one (CDM 3-5, pdf 15; CDM 16-2, pdf 140; CDM 19.3, pdf
178). Internal storage addresses used by the microcode are 0 SAVE, 1
VIEWPORT, 2 WINDOW, 3 INSTANCE, 4 NAME (CDM 3-7, 3-19, 3-30; CDM 16-3, pdf
141).

Semantics:

* **SAVE** holds the current point. In 2D the X is duplicated into L and R
  and Y into B and T. The relative forms add to it. "The SAVE register always
  contains the data that was last addressed" (REF 9-14, pdf 195).
* **WINDOW** [XL, XR, YB, YT] in page coordinates: what is visible (2D only;
  in 3D the pyramid replaces it, SRM I-5, pdf 9). A backward window (XL > XR)
  shows nothing (REF 4-2, pdf 57).
* **VIEWPORT** in scope coordinates: where the window maps. A backward
  viewport mirrors the picture (REF 4-2).
* **INSTANCE**: the page rectangle a symbol is to occupy (box), or the dX/dY
  displacements for SELF (graph) modes (REF 4-6, pdf 65).
* **NAME**: 36 bits of program data, written to memory on request (NTOM) to
  identify what was drawn (REF 4-7, pdf 66; CDM 3-30, pdf 40).
* **HITANG** (REF Fig 4.5, pdf 64): bits 2-5 EDGE COUNT (lines with both ends
  outside that pass through the window), 6-9 CORNER COUNT (endpoints inside
  the window joining two lines), 10-17 HIT COUNT (dots in the window or lines
  intersecting it), 20-23 Q1, 24-27 Q2, 28-31 Q3, 32-35 Q4 angle counts.
  The counters are 4-, 4-, 8-bit and four 4-bit up/down counters on the
  Register cards (CDM 7-8, pdf 92). Cleared by loading the register.
* **SELINT** (REF Fig 4.5): bits 0-7 scope SELECT (one bit per scope, a line
  can go to any combination), 8 TAKE SELECT, 9-16 PERMIT (loadable only from
  the PDP-10 via DATAO, i.e. with the privileged bit), 18-35 INTENSITY (only
  the 12 MSB used; 0 brightest, 7777 dimmest). A select bit whose permit bit
  is clear raises "scope select violation" (TUT TUT FORBID) which stops the
  processor and can interrupt (REF 5-1, pdf 69; CDM 14-2, pdf 124; SRM III-11,
  pdf 38, with a handwritten note that the bit positions of this feature were
  "questionable").

### 5.2 Clipping pyramid and 2D window

2D: a point is inside if XL <= X <= XR and YB <= Y <= YT. 3D (REF 4-2/4-3,
pdf 57-60; SRM I-5, pdf 9): the window is the pyramid |X| <= Zx, |Y| <= Zy
(90 degree field of view in each axis, apex at the eye, about 5 inches from
the screen); scope X = X/Zx, scope Y = Y/Zy mapped by the viewport; the
WINDOW register is not used in 3D. Narrower fields are obtained by scaling Z
in the matrix: Zx' = Z tan(a/2) (REF 4-3; REF Fig AIII.1, pdf 255, the [FVT]
matrix diag(1, 1, tan a/2, tan b/2) and the switching matrix [CDST] that
copies Z into W). The coordinate system is left-handed: +X right, +Y up, +Z
away from the eye (REF AIII-3, pdf 252). With CURVE set in CDIR the negative
Z pyramid is also displayed (a line passing behind the eye is clipped twice,
section 5.6).

### 5.3 CDIR, the clipper directive register (Nov 1970)

Register 11, loaded with `LOCLA CDIR,[word](1)`; the left half is the
directive, the right half ignored (REF 4-7/4-8, pdf 66-67; REF AII-7, pdf
244):

| Bit | Name | Meaning |
|---|---|---|
| 0-1 | - | unused |
| 2 | STOS | scaled (scope) output to the scope |
| 3 | STOM | scaled output to memory |
| 4 | ZTOS | Z (depth cue) to the scope intensity; else INTENSITY register |
| 5 | PTOM | clipped page coordinates (before division) to memory |
| 6 | NTOM | NAME register to memory |
| 7 | TTO | take bits 2-6 |
| 8 / 9 | J / K CURVE | negative-Z pyramid also drawn |
| 10 / 11 | J / K MEF | minimum effort: compute X,Y,Z of *some* visible point of the line (use with PTOM) |
| 12 / 13 | J / K DL | dashed line |
| 14 | - | unused |
| 15 | SELFX | take dX from INSTANCE (the incoming X is ignored) |
| 16 | SELFY | take dY from INSTANCE |
| 17 | TSELF | take the SELF bits |

Start-up value `102521` (REF 9-1, pdf 182) = STOS, take 2-6, clear CURVE,
clear MEF, clear DL, take SELF (both clear). SELF (graph) mode: all drawing
should be relative; INSTANCE's two X (or Y) components both hold the
increment; each item advances SAVE X (or Y) by it and takes only the Y (or
X) of the data (REF 4-6, pdf 65; CDM 3-10, pdf 20). With DO TWICE the data
order for SELFY is X1,X2 / X3,X4 per word and for SELFX is Y2,Y1 / Y4,Y3
(SRM IV-10, pdf 53).

### 5.4 Hardware model (what the microcode operates on)

The clipper is a 62-step, 8-dispatch microprogram (one ROM word per step, 144
bit lines) over an accumulator of sixteen 20-bit working registers and four
adders (CDM 3-2..3-5, pdf 12-15):

    row PU:  PUAX PUBX PUAY PUBY     U = upper, L = lower
    row PL:  PLAX PLBX PLAY PLBY     P = previous point, N = new point
    row NU:  NUAX NUBX NUAY NUBY     A = odd = left (component 1 / 3)
    row NL:  NLAX NLBX NLAY NLBY     B = even = right (component 2 / 4)

Each column has an adder forming upper + lower (full sum) or (upper +
lower)/2 (half sum, an arithmetic right shift with the *predicted* sign
shifted in, CDM 4-8, pdf 61). Storage registers R1..R4 = RAX RBX RAY RBY
hold the components of SAVE, VIEWPORT, WINDOW, INSTANCE, NAME; each may be
read in true or complement form into the accumulator (CDM 7-3/7-4, pdf
91-92). Rounding: with "autoround" the adder rounds toward zero (a negative
sum injects a carry, a positive one does not); in an all-propagate (exact
zero) state the A side yields +0 and the B side -0 (CDM 6-5, pdf 87).
Sign prediction, "likeness" (sign of the sum equals sign of upper / lower)
and zero detection come from the Sign and Carry card (CDM 6-3/6-4, pdf 85-86).

Accumulator contents are written below as four rows [PU / PL / NU / NL], each
row four columns [AX BX AY BY], in the notation of CDM chapter 3. D = incoming
data (D1..D4 = its components in storage order), S = SAVE, W = WINDOW, V =
VIEWPORT, I = INSTANCE. Note that incoming data enters the uppers with A and B
*interchanged* ("D2 D1 D4 D3") and is straightened by the next step (CDM 3-7,
pdf 17; CDM 4-6, pdf 59).

### 5.5 Step-by-step algorithm

Step numbers are the octal ROM addresses (CDM 19.1, pdf 167-175; CDM 19.5-3,
pdf 182); dispatch truth tables are CDM Fig 15.1-15.6 (pdf 135-138). A
simulator can follow this exactly; a simpler one can implement the
mathematical effect given in the right-hand remarks.

**Initialisation and input**

| Step | Name | Action |
|---|---|---|
| 0 | CLEA | master clear only: clear CUR, AGREE, AIC; jump WAIT (CDM 3-6, pdf 16) |
| 2 | WAIT | wait for a directive; latch it (POKE DIRECTIVE, INPUT WAIT); clear CUR; next |
| 3 | DATA | wait for and acknowledge the data word; load the accumulators from D and SAVE according to FROM / ABS / REL / SIZE (table below); dispatch 1 (MORE) unless FETCH (test 204) -> FETC |
| 4 | FETC | register transmission out: selected storage register into the accumulators; -> FETL unless the directive is ODD-only or 72-bit (test 54 = LONG or EVEN) -> FETR |
| 5 | FETL | output the A side (R1, R3 = left/bottom word) to memory (raise memory out flag, wait for ack); then WAIT unless LONG (test 50) -> FETR |
| 6 | FETR | output the B side (R2, R4 = right/top word); jump WAIT |
| 7 | MORE | wait for and acknowledge the second data word (Z,Z in 3D, or the X,Y when retrieving); loads one half of the accumulators; dispatch 2 |
| 10 | SELF | INSTANCE data overwrite the incoming X or Y data (NU row <- [I2 I1 I4 I3], PU cleared); dispatch 2 |

DATA step accumulator contents (CDM 3-7/3-8, pdf 17-18) - these define what
each drawing type means:

| Directive | PU | PL | NU | NL | Effect after ENDR/ENDN |
|---|---|---|---|---|---|
| FROM, absolute | D | 0 | 0 | S | P = D, N = S |
| FROM, relative | D | S | 0 | S | P = S + D, N = S |
| TO, absolute | 0 | S | D | 0 | P = S, N = D |
| TO, relative | 0 | S | D | S | P = S, N = S + D |
| SIZE or SELF | D | S | D | S | then SIZR/SIZA complement the P copy |

Dispatch 1 (CDM Fig 15.1, pdf 135): MORE -> 7; SELF -> 10; SIZE & relative ->
11 (SIZR); SIZE & absolute -> 12 (SIZA); DOT -> 13 (DOTT); LINE or SETPT -> 14
(ENDR); LOAD or BOX -> 15 (ENDN). Dispatch 2 (Fig 15.2, pdf 136) is the same
without the MORE/SELF rows.

**Data set-up** (CDM 3-11..3-14, pdf 21-24)

| Step | Name | Action |
|---|---|---|
| 11 | SIZR | PU <- -D, PL <- S, NU <- D, NL <- S (so P = S - D, N = S + D); jump ENDN |
| 12 | SIZA | PU <- -D, PL <- 0, NU <- D, NL <- 0 (P = -D, N = +D); jump ENDN |
| 13 | DOTT | P <- N (zero-length line: PU <- 0, PL <- sum of N); next (ENDR) |
| 14 | ENDR | full sums: P = PU + PL, N = NU + NL (each held in both upper and lower); **write N into SAVE**; dispatch 3 (CURV) |
| 15 | ENDN | same sums but SAVE unchanged (used for loads, box, size); dispatch 3 unless LOAD or BOX (test 310) -> LOAD |

**Register loading** (CDM 3-14..3-18, pdf 24-28)

| Step | Name | Action |
|---|---|---|
| 16 | LOAD | preliminary to boxing: INSTANCE into some working registers (acc = [P2 I1 P4 I3 / I1 P1 I3 P3 / I2 N1 I4 N3 / N2 I2 N4 I4]); clear AGREE; dispatch 4 unless BOX (test 110) -> BOXR |
| 20 | LOAE | load the EVEN (B, right/top) half of the addressed register with the new data; odd half reloaded with old; WAIT |
| 21 | LOAO | load the ODD (A, left/bottom) half; WAIT |
| 22 | LOAA | load both halves (four-component register) with N (3D load); WAIT |
| 23 | LOAR | 2D four-component load: P -> [L,B], N -> [R,T] written to the register; then -WINDOW into the lowers (acc = [P / -W / N / -W]); **clear AIC**; next |
| 24 | TAIC | add: P - W, N - W; if the rectangle just loaded overlaps the window set AIC; WAIT |

Dispatch 4 (Fig 15.4, pdf 137): EVEN -> LOAE; ODD -> LOAO; LONG & (WIDE or
MORE) -> LOAA; LONG & neither -> LOAR. So AIC is updated only by a
four-component load (any register 14-17) in 2D, and it compares the window
with *the register just loaded*; loading INSTANCE before WINDOW would compare
the window with itself (REF 8-32, pdf 169; REF 4-4, pdf 62).

**Window set-up** (CDM 3-18..3-23, pdf 28-33). Dispatch 3 (Fig 15.3): CURVE
& 3D -> 25 CURV; 3D -> 26 WIN3; CURVE & 2D -> 27 SPA1 (no-op, WAIT); 2D -> 30
WIN2.

| Step | Name | Action |
|---|---|---|
| 25 | CURV | write P into INSTANCE (for the second pass); allow CUR to set; if ZP < 0 (test 202) -> COMP else WIN3 |
| 32 | COMP | negate both ends: PU <- 0, PL <- -P, NU <- 0, NL <- -N (reverse the pyramid); next |
| 33 | COMQ | perform the sums; jump WIN3 |
| 26 | WIN3 | transpose and complement one Z: acc = [P1 P1 P3 P3 / P2 -P2 P4 -P4 / N1 N1 N3 N3 / N2 -N2 N4 -N4] with 1 = X, 2 = Zx, 3 = Y, 4 = Zy; the B columns omit the two's complement carry so that the later sum is X - Z - 1; dispatch 5 |
| 30 | WIN2 | acc = [P / -W / N / -W] where -W = [-WL -WR -WB -WT]; dispatch 5 |

**Clipping** (CDM 3-23..3-26, pdf 33-36). Dispatch 5: SETPT -> 34, line -> 35.

| Step | Name | Action |
|---|---|---|
| 34 | SETP | new end checked against the window; if inside, the Channel Control HIT bit is set; clear AGREE and CUR; dispatch 0 (CFET). SAVE already holds the point |
| 35 | EDGE | full sums: *window-edge coordinates* 2D: P row = [XP-WL, XP-WR, YP-WB, YP-WT], N row likewise; 3D: [XP+ZP, XP-ZP-1, YP+ZP, YP-ZP-1]. A point is inside when its A-side values are >= 0 and its B-side values are <= 0 (the ROM enables "odd -" and "even +" as the *out* signs, CDM 6-4, pdf 86). The poke control then arranges the lowers: a point already inside is copied into its own lower register; a point outside gets the *other* endpoint in its lower (CDM 3-24, pdf 34). Trivial rejection (both ends out on the same side of one edge, TRIV REJ, CDM 13-7, pdf 120) and the corner/edge/hit counters are evaluated here. Next |
| 36 | CLIP | repeated: for the P accumulator (upper = P, lower = N) and the N accumulator (upper = N, lower = P), in all four columns, form half = (upper + lower)/2 (round toward zero). P side: upper <- half if P is off on the same side as half ("P off on the same side as half point"); lower <- half if half is on (inside) or half is off on the same side as N. Same for N with roles exchanged. Done for an end when its upper equals its lower, or the midpoint is exactly on the edge (sum zero), or the point was remembered inside (CDM 13-6, pdf 119). CLIP REJ (the midpoint is on the same side of one edge as one endpoint and on the same side of another edge as the other) -> dispatch 0 (WAIT) (CDM 13-8, pdf 121). When both ends are done, PC+1 (TANC). At most ceil(log2 L) iterations, L the larger of the X and Y extents (REF AI-1, pdf 235) |

In words: the window-edge coordinates make every edge test a sign test; the
visible segment is found by binary search on each endpoint, moving an outside
endpoint toward the other until it lands on the window boundary, with all
four edges bisected simultaneously (each column is one edge). Angle counts
are accumulated during CLIP: the outside endpoint's motion determines whether
a radial from a window corner is crossed, up or down, at most once per line
(CDM 13-3..13-5, pdf 116-118; REF 4-5, pdf 63: a line crossing a radial CCW
increments the quadrant counter, CW decrements; a line exactly through a
corner counts nothing).

**Page-coordinate output** (CDM 3-26..3-30, pdf 36-40)

| Step | Name | Action |
|---|---|---|
| 37 | TANC | transpose-and-complement; if 3D or no page output (test 32 = 3D or not PTOM) -> dispatch 6 |
| 40 | COUT | WINDOW R,T into the B lowers |
| 41 | COUU | sums: B columns now hold page X = (X-WR)+WR etc. for P and N; if DOT (test 21) -> NPTM else PPTM |
| 42 | PPTM | write previous point X,Y (PUBX, PUBY) to memory; if 3D (test 30) -> NXTM else NPTM |
| 45 | PXTM | 3D: write previous X,Y, then set up Z,Z and jump PPTM (so 3D PTOM writes X,Y then Z,Z) |
| 46 | NXTM | same for the new point; jump NPTM |
| 43 | NPTM | write new point X,Y; unless ZTOS (test 101) -> VIEW |
| 44 | ZTOS | send Z to the scope intensity register ("Adage take Z only"); jump VIEW |
| 47 | VIEW | VIEWPORT into the B side (acc = [PCL VL PCB VB / PCR VR PCT VT / NCL VL NCB VB / NCR VR NCT VT]); force SETPOINT HIT; jump DIVI unless NTOM (test 104) -> ADTM |
| 50 | ADTM | write NAME to memory; next (DIVI) |

Dispatch 6 (Fig 15.5, pdf 138): PTOM & not DOT -> PXTM; PTOM & DOT -> NXTM;
not PTOM & ZTOS -> ZTOS; neither -> VIEW. The A side keeps window-edge
coordinates throughout; only the B side is converted to page coordinates;
all output leaves through the A-side output lines, which can select B-side
data (CDM 3-26, pdf 36).

**Division** (CDM 3-30..3-32, pdf 40-42; CDM 6-5, pdf 87; CDM 15-4, pdf 133)

| Step | Name | Action |
|---|---|---|
| 51 | DIVI | repeated until all four divisions are done. Each column is a "ratio and proportion" unit: A upper = X - WL (>= 0), A lower = X - WR (<= 0), B upper = VL, B lower = VR. Each iteration: form half sums; if the A sum is positive replace the uppers (A and B) by their half sums, else replace the lowers. The A side is doubled instead of halved ("divide-type shift", full sum poked and the other register shifted left, with 1's-complement carry injection) so precision is kept. Done when the A unit becomes zero (all-propagate) or the two B registers are equal; then the B side holds the scope coordinate and the A side zero. Up to log2 W iterations, W the larger of the viewport or window dimensions whichever is smaller (REF AI-1). Jump when done to dispatch 0 if no output (not STOS and not STOM) else DDIS |
| 52 | DDIS | examine AGREE; dispatch 7; clear AGREE. acc = [0 PSX 0 PSY / same / 0 NSX 0 NSY / same] |

Mathematically: Xs = VL + (X - WL) * (VR - VL) / (WR - WL) in 2D, and in 3D
Xs = VL + (X + Z) * (VR - VL) / (2Z + 1), i.e. (X/Z) mapped from [-1, +1] onto
[VL, VR]; likewise for Y with B,T and Zy. Because the search bisects the
viewport interval the result is exact to the scope resolution and never
overflows (BRO p.5: "eliminates the overflow problems inherent in the
division operation by first clipping").

**Output to scope and memory** (CDM 3-32..3-34, pdf 42-44). Dispatch 7 (Fig
15.6, pdf 138): STOM & not DOT -> 53; STOM & DOT -> 54; STOS & not AGREE ->
55; STOS & AGREE -> 56.

| Step | Name | Action |
|---|---|---|
| 53 | PSTM | previous scope point (PUBX, PUBY) to memory |
| 54 | NSTM | new scope point to memory; unless STOS (test 41) -> dispatch 0 |
| 55 | PSTS | MOVE: send previous point to the scope as a setpoint (DO VG, "Adage take X and Y, and Z if no depth") |
| 56 | NSTS | DRAW: send the new point to the scope; allow AGREE to set if the new end is on the screen; dispatch 0 |
| 1 | CFET | after any pass: if CUR is set (curve mode, line crosses Z = 0) -> CFEU for the second pass, else WAIT |
| 31 | CFEU | reload P from INSTANCE (saved by CURV), clear CUR; if ZN < 0 (test 201) -> COMP else WIN3 |

AGREE remembers that the scope beam already rests at the clipper's current
page point, so the next line needs only a DRAW; it is cleared by DDIS, by any
load of WINDOW or VIEWPORT, and by a setpoint (CDM 3-32, pdf 42; CDM 13-9,
pdf 122). A simulator that models the scope as a (move, draw) stream must
therefore emit MOVE P only when AGREE was clear.

### 5.6 Second pass in CURVE mode

CUR is set by the exclusive-or of the Z signs of the two endpoints, i.e. one
end in front of and one behind the observer (CDM 13-8, pdf 121). The first
pass (after CURV, with COMP if ZP < 0) clips in the reversed or normal
pyramid; CFET then sends the saved P back through CFEU, which negates if ZN <
0, and the line is clipped and drawn again in the other pyramid (CDM 3-18..
3-21, pdf 28-31).

### 5.7 Output formats to memory

Written at WAR (WAR++ per word, WCR++ per word; stop-on-WCR when positive).
Order when several are selected: PTOM, NTOM, STOM; dots are recorded once
(new point only) (REF Fig 4.6, pdf 68):

    PTOM  previous point:  [X | Y]   then in 3D   [Z | Z]
          new point:       [X | Y]   then in 3D   [Z | Z]
    NTOM  [NAME L | NAME R]
    STOM  previous point:  [X | Y]   (scope coordinates)
          new point:       [X | Y]

The Jan 1970 ATOM mode wrote the name only on a hit (SRM Table 4.5, pdf 52).

### 5.8 Boxing (symbol instancing)

Program-level description (REF 8-30..8-33, pdf 167-170; REF 9-12..9-15, pdf
193-196; SRM I-6, pdf 10):

1. Load INSTANCE (page coordinates of where the symbol is to appear) as a
   four-component 2D load *after* WINDOW is settled: e.g. `SETPTA LB; LOCLA
   INST,RT(1)` or `LOCLSR INST,SZ(1)`. This clears then sets AIC if INSTANCE
   overlaps WINDOW.
2. `JIF @NOBOX(AICF)` skips everything if there is no area in common.
3. `SKCL VIEWLB,(4)` saves VIEWPORT and WINDOW.
4. `SETPTA MASTER; BOXA MASTER+1` (or BOXR/BOXSA/BOXSR) defines the *master*
   rectangle in the symbol's own definition space. The box instruction then
   sets VIEWPORT <- image of (INSTANCE intersect old WINDOW) under the old
   window-to-viewport mapping, and WINDOW <- the part of the master
   corresponding to (INSTANCE intersect old WINDOW) under the master-to-instance
   mapping. Nothing is drawn; no "box mode" is entered.
5. Draw the symbol in definition coordinates with ordinary instructions.
6. `RTCLA WINDRT,(4)` restores WINDOW and VIEWPORT.

Equivalently, for each axis with instance [IL, IR], window [WL, WR], master
[ML, MR], viewport [VL, VR]:

    new VL = VL + (max(IL,WL) - WL) * (VR-VL)/(WR-WL),  new VR likewise with min(IR,WR)
    new ML = ML + (max(IL,WL) - IL) * (MR-ML)/(IR-IL),  new MR likewise

which is what the microcode computes by the same ratio-and-proportion
division (BDIV) for the eight intersection cases per axis (CDM 3-34..3-40,
pdf 44-50; Fig 3.1 handwritten case charts pdf 51-53). Steps: 16 LOAD (INSTANCE
into the accumulators), 17 BOXR (exchange: the master from the data is written
into INSTANCE), 57 BWIN (instance in uppers, -WINDOW in lowers), 60 BEDG
(edge sums; trivial rejection -> WAIT), 61 BTRN (transpose edges that are
outside), 62 BRTU / 63 BSWU (reversed instances), 64 BMAS (master into the
evens), 65 BVPT (VIEWPORT into the quadrants that need a new viewport), 66
BDIV (division), 67 BOLM (old master to uppers, answers to lowers), 70 BRPM
(replace master coordinates where the edge is off), 71 BWNW (write WINDOW), 72
BOLV / 73 BSWV / 74 BRPV (same for the viewport), 75 BWNV (write VIEWPORT,
WAIT). Timing: 2 clocks to find no AIC, 12-31 steps otherwise (REF AI-2, pdf
236). Boxing is a 2D-only facility (REF 8-32, pdf 169).

### 5.9 Hit testing and tablet pointing

HITF (SR 12) is set when any setpoint, dot or part of a line falls within the
window; the HIT COUNT / EDGE / CORNER / ANGLE counters accumulate as above
(REF 4-4/4-5, pdf 62-63; CDM 13-9, pdf 122). STOP ON HIT (DIR) halts the
processor with "hit stop" in CONI. For tablet pointing the recommended method
is to sink window and viewport, *exchange* them, load a small square around
the tablet position as INSTANCE, test AIC and box; the new viewport is then
the page window for hit testing (REF 12-3/12-4, pdf 224-225). Angle counts
are intended for Warnock's hidden-line algorithm: summing the crossings of
radials from the four window corners tells whether a polygon surrounds the
window (1,1,1,1), is outside (0,0,0,0) or has an edge in the window (REF Fig
4.5; CDM 13-3, pdf 116).

### 5.10 Timing of the clipper

Clock 0.5 us, planned 0.35 us (REF AI-1, pdf 235; SRM A1-1, pdf 74). Set-up
5 clocks (+1 for centre-size or dots); clipping 1 clock for dots or a line
with both ends inside, else 1-20 clocks, maximum ceil(log2 L); division after
1 set-up step 1-20 clocks, maximum log2 W; worst case 46 clocks (20-bit) or 42
(18-bit); best rejection 6 clocks; sending to memory several clocks, to the
scope 1-2, depth cueing several; boxing 2 or 12-31; loading/unloading
parameters 4-6 clocks. Brochure: 2-9 us per line.

---

## 6. Line Generator and Display Scope

Input from the clipper (REF 5-1, pdf 69; CDM 18-1..18-5, pdf 160-164): 12
bits of X, 12 bits of Y, 12 bits of Z intensity (DAC takes the high 15 bits of
each 20-bit value; the Adage interface grounds the low 3 and only the upper
12 of X,Y are significant), 8 scope-select wires, a MOVE/DRAW directive and a
DASH LINE directive, with a data-ready / acknowledge handshake (DAC BUSY, GEN
BUSY, DATA SAMPLED, READY TO START). The scope is a 10 x 10 inch area,
-3777..3777, 0.020 inch spot; up to four scopes (BRO p.5; REF 5-1). Intensity:
with ZTOS the clipped Z value modulates intensity (depth cueing: far ends grow
dim, REF 5-2, pdf 70); otherwise the 12 MSB of SELINT's INTENSITY field, 0
brightest (REF 4-5, pdf 63). The Adage Z input ignores the five low-order bits
and has its high-order bit true, the others inverted (CDM 4-10, pdf 63). A
line takes 5-50 us depending on length (BRO p.5). There is no character
generator in the base system; characters are drawn by subroutines through the
character string interpreter, or by an optional hardware generator it can
signal (REF 7-47, pdf 121; REF 8-43, pdf 180).

For a behavioural simulator the scope interface reduces to a stream of
(MOVE x y) and (DRAW x y, intensity, dashed, select mask) events in 12-bit
scope coordinates; the AGREE mechanism (section 5.5) decides whether a MOVE
precedes a DRAW.

---

## 7. PDP-10 / PDP-6 interface

### 7.1 Device codes and memory port

The display processor is I/O device 130 (`DP=130`), assigned priority
interrupt level 4 in the examples (`DPPI=4`); the memory mapper is device 134
(REF 9-1, pdf 182; REF 10-2, pdf 216). The LDS-1 fetches and stores through
the PDP-10 memory port (or a memory port multiplexor) with 18-bit unsigned
addresses on a cycle-stealing basis; all data is buffered in the LDS-1 (MBR,
RBR, WBR). A non-existent address makes the LDS-1 hang with the NXM light on;
parity errors light PARITY ALARM; both are visible in CONI and can interrupt
(REF 6-1, pdf 71). The brochure quotes up to 1 million words/s per port and a
4 MHz total bandwidth (BRO p.6). The processor keeps the PDP-10 and the LDS-1
strictly separate: neither must execute the other's code (REF 6-3, pdf 72).

### 7.2 CONO bits (device 130)

REF Fig 6.1 (pdf 73); SRM Table 4.10 (pdf 56) agrees except that the SRM
marks bit 21 "unused" with a handwritten "MAP/NOT MAP":

| Bit | Function |
|---|---|
| 18 | System clear (same as the console I/O reset): clipper and channel control cleared; processor to STOP, clipper to INPUT WAIT; two clears needed if the clipper was in 3D; the current line/instruction is abandoned; no processor information is lost |
| 19 | allow memory alarm interrupt (NXM, parity) |
| 20 | disallow memory alarm interrupt |
| 21 | enable memory protection and relocation |
| 22 | allow map/protect interrupt |
| 23 | disallow map/protect interrupt |
| 24 | set I/O stop ("pause request") |
| 25 | allow stop interrupt |
| 26 | disallow stop interrupt |
| 27 | clear I/O stop (resume) |
| 28 | clear program stop |
| 29 | clear hit |
| 30 | step: if stopped by I/O stop, execute one instruction then stop |
| 31 | unused |
| 32 | allow priority interrupt assignment |
| 33-35 | PI channel |

### 7.3 CONI bits

REF Fig 6.2 (pdf 74); the Jan 1970 version additionally returned PF0-PF3 in
bits 0-3 (SRM Table 4.11, pdf 57):

| Bit | Meaning |
|---|---|
| 0-17 | unused (Jan70: 0-3 = PF0-3) |
| 18 | parity alarm |
| 19 | NXM alarm |
| 20 | alarm interrupt on |
| 21 | map/protect violation |
| 22 | map/protect interrupt on |
| 23 | unused |
| 24 | stopped and ready (a DATAO is accepted only when this is set, otherwise ignored) |
| 25 | stop interrupt on |
| 26 | memory-to-memory stop |
| 27 | I/O stop |
| 28 | program stop (STOPF) |
| 29 | hit stop |
| 30 | scope select violation stop |
| 31 | unused |
| 32 | LDS-1 caused interrupt |
| 33-35 | PI assignment |

### 7.4 DATAO

`DATAO DP,word` is accepted only when the processor is paused (CONI bit 24);
the word is executed as an LDS-1 instruction in privileged mode (so the scope
PERMIT bits can be loaded); a repeat or multi-register instruction executes
only one iteration before returning to PAUSE; DATAI is not used (SRM IV-2,
pdf 45; REF 6-2, pdf 72; REF 9-2, pdf 183). Pushes and stores issued this
way save the entire state of the LDS-1 (section 3.11).

### 7.5 Starting the processor (INDISP)

The canonical start-up subroutine (REF 9-1/9-2, pdf 182-183; SRM V-1/V-2, pdf
58-59):

    CONODP  515300          ; = CONO DP,515304: bits 18 (system clear), 20
                            ;   (disallow memory alarm int), 23 (disallow map
                            ;   int), 24 (set I/O stop), 26 (disallow stop
                            ;   int), 28 (clear program stop), 29 (clear hit),
                            ;   33-35 = DPPI = 4
    MOVE 0,[JSR DPINTR]     ; plant the interrupt routine at 40+2*DPPI
    MOVEM 0,40+2*DPPI
    CONSO DP,4000  / JRST .-1          ; wait for "stopped and ready"
    DATAO DP,[LI DIR,52405(PROGM)]     ; clear all DIR functions (Nov70)
    CONSO DP,4000  / JRST .-1          ;   (Jan70: LI DIR,200000(PRGM))
    DATAO DP,[LI SR,0]                 ; clear program stop etc.
    CONSO ...
    DATAO DP,[LOCLA SELINT,[XWD 401400,770000](1)]   ; select scope 0, take
                            ;   select, permit scope 0 (privileged), intensity
    HRRZ 0,(16) / ADD 0,[JMP 0] / MOVEM 0,DSTQQQ+4   ; plant JMP user
    CONSO ...
    DATAO DP,[JMP DSTQQQ]
    CONODP 400              ; clear I/O stop: resume
    JRA 16,1(16)
    DSTQQQ: LI SP,STACK
            LI DSP,SINK
            LOCLSA VIEW,[XWD 3777,3777](1)    ; full-screen viewport
            LOCLSA WIND,[XWD 1000,1000](1)    ; window +-1000
            LOCLA CDIR,[102521](1)            ; STOS; clear CURVE, MEF, DL, SELF
            STOP                              ; replaced by JMP POOH

The stack grows downward from STACK and the sink upward from SINK (REF
9-2). Stop conditions and how to clear them: stop on WCR+ and stop on HIT
(clear the DIR mask), program stop (clear the SR bit), scope select violation
(load proper permit and select, DATAO only). RESUME (CONO bit 27) clears the
pause and stop flip-flops but not the condition, so an uncleared condition
stops the processor again after one instruction (REF 9-2, pdf 183). The CPU
uses `CONO DP,4000` (pause request) followed by a `CONSO DP,4000` loop before
each DATAO, and `CONO DP,40000` to resume (REF 9-29, pdf 210).

### 7.6 Interrupts

An interrupt on the assigned channel is raised when enabled by: memory alarm
(NXM or parity, CONO 19), map/protect violation (CONO 22), or "stop" (CONO
25) which covers I/O stop, program stop, hit stop, WCR stop (memory-to-memory
stop), and scope select violation; CONI bit 32 says the LDS-1 caused it (REF
6-1, pdf 71; REF Fig 6.2). Interrupts are honoured at the end of any
instruction and between items of a repeat or multiple transfer (REF 6-1/6-2).

### 7.7 Memory protection and relocation (option)

Device 134; enabled by CONO 130 bit 21 (REF 10-1/10-2, pdf 214-216; Fig 10.1,
pdf 215). Two areas: low memory from 0 (the first 17 (octal) locations are not
mapped) and high memory from 400000. A `DATAO 134,word` loads:

| Bits | Field |
|---|---|
| 0-7 | low bounds LB (number of 1024-word blocks, high 8 bits of the limit) |
| 9-16 | high bounds HB |
| 17 | write-protect high memory (read cycles only) |
| 18-25 | low relocation LR (high 8 bits of the relocation address) |
| 27-34 | high relocation HR (high 8 bits of relocation + 400000, wrap-around) |

An address whose high 8 bits are within the low bounds has LR added to them;
an address >= 400000 within the high bounds has HR added (when the low bounds
exceed 400000 the high relocation takes effect at low bounds + 2000). Out of
both bounds: the cycle is not started, MEMORY VIOLATION is raised (CONI 21),
interrupt if allowed. Worked example (Fig 10.1): `DATAO 134,004407010500`:
000014 -> 000014, 002036 -> 012036, 403764 -> 103764 (read only), 006000 and
410235 -> violation.

### 7.8 Tablet and other inputs

The tablet interface writes words [X | Y] (scope coordinates, 10-bit tablets
leave the two low bits zero) at WAR with WCR counting, enabled by setting PF4
(`LI WCR,-1; LALST WAR,WHERE(PF4); JIF .(PF4)`); PF4 is cleared by system
clear and by a positive WCR; tablet Z is in PF5/PF6; a 20 ms timer paces
multiple transfers (REF 12-1/12-2, pdf 222-223). The SBKL option (device 16
and 17 in group 3) exposes 16 words per console pair: pairs 0-3 knobs (10-bit
unsigned in bits 6-15 of each half), 4 switches (8 bits per half), 6 lights
(REF 11-1..11-4, pdf 217-221). The lorgnette colour/stereo wheel reports
through PF7 (clock, valid when 0) and PF14-16 (phase) (REF 13-5..13-7, pdf
230-232).

---

## 8. Timing figures

| Item | Figure | Source |
|---|---|---|
| Group 0 instruction (channel control only) | 2.5 us | REF AI-1 (pdf 235) |
| Matrix multiply, one vector | 6-10 us (MM clock dependent); brochure 5 us; 300 ns per multiplication | REF AI-1; BRO p.2-3 |
| Clipper clock | 0.5 us (0.35 us targeted; 0.25 "best effort" in SRM) | REF AI-1; SRM A1-1 (pdf 74) |
| Clipper set-up | 5 clocks, +1 for centre-size or dots | REF AI-1 |
| Clipping phase | dots 1; line both ends inside 1; else 1-20, max ceil(log2 L) | REF AI-1 |
| Division/mapping | 1 set-up + 1-20, max log2 W | REF AI-1 |
| Worst case line | 46 clocks (20-bit), 42 (18-bit); best rejection 6 | REF AI-1 |
| Output to memory / scope / depth cue | several / 1-2 / several clocks | REF AI-1 |
| Boxing | 2 clocks (no AIC) or 12-31 steps | REF AI-2 (pdf 236) |
| Load/unload clipper parameters | 4-6 clocks | REF AI-2 |
| Lines per frame | ~2500 average flicker-free (REF AI-1); ~2000 at 30/s (SRM I-8); 3000 (BRO p.8); 100,000 lines/s (BRO p.2) | |
| Line generator | 5-50 us per line | BRO p.5 |
| Surface example | 1318 memory cycles, 4096 lines, ~30 frames/s | REF 9-26 (pdf 207) |
| WCR overrun | up to 34 words after WCR goes positive | REF 2-6 (pdf 25) |
| Longest uninterruptible sequence | one indirect 3D item, 6 memory cycles | SRM I-18 (pdf 22) |
| SBKL sampling | every 2 ms | REF 11-2 (pdf 218) |
| Tablet inking timer | 20 ms | REF 12-1 (pdf 222) |

---

## 9. Worked examples

### 9.1 The airport problem (REF Appendix III, pdf 250-256)

Appendix III contains no assembly listing: it states the matrices and the
sequence of LDS-1 operations in prose. The scene (Fig AIII.3, pdf 256):
three-space origin at the base of the control tower; a United Airlines plane
with position matrix [UAP], a TWA plane with [TWP], a control-tower observer
with [CTP]; each plane's origin is its pilot's eye. An object position matrix
[OP] (4x4 homogeneous: rotation/scaling 3x3, translation row, column [0 0 0
1]) describes the "view of" the object; its inverse describes the "view from"
it (REF AIII-4, pdf 253).

Two fixed matrices (Fig AIII.1, pdf 255):

    [CDST] = | 1 0 0 0 |    turns [X Y Z W] into clipper input [X Y Z Z]
             | 0 1 0 0 |
             | 0 0 1 1 |
             | 0 0 0 0 |

    [FVT]  = diag(1, 1, tan a/2, tan b/2)     field of view a (X), b (Y) < 90 deg

    [SV]   = [CDST][FVT] = | 1 0 0        0        |
                           | 0 1 0        0        |
                           | 0 0 tan a/2  tan b/2  |
                           | 0 0 0        0        |

The three programs the appendix gives, step by step (REF AIII-4/5, pdf
253-254), with the LDS-1 instruction each step maps to (the instruction
column is this document's reconstruction from chapter 8; the step text is the
manual's):

*View from the tower base looking straight up:*

| Step (manual) | LDS-1 code |
|---|---|
| 1. load [SV] into the DATA SINK (for later use) and the Matrix Multiplier | `LI DIR,104000` (3D, MM active); `LOMDIR MD` (MOC on); `LOMM 0,SV(4)`; `SKMM 0,(4)` |
| 2. draw the objects fixed in three-space | `LI RCR,-n; POLAA RUNWAY(RPTM)` etc. (data = [X,Y],[Z,1] pairs) |
| 3. multiply the [SV] matrix in the MM by [UAP] | `PUSHMM 4,(4)` (A -> B); `LOMMP 4,UAP(4)` (UAP x B -> A, i.e. the plane's vertices are first placed by UAP then viewed by SV) |
| 4. draw the United Airlines plane | `LI RCR,-m; POLAA UAPLANE(RPTM)` |
| 5. load the MM with [SV] from SINK | `RTMM 3,(4)` (restores A, DSP back) - or `SKMM` again first if it will be needed once more |
| 6. multiply by [TWP], draw the Trans-World plane | `PUSHMM 4,(4); LOMMP 4,TWP(4); POLAA TWPLANE(RPTM)` |

*What the control-tower operator sees* (translated up the Z axis and
looking along a rotated direction): 1. load [SV] into sink and MM; 2.
multiply by [CTP]^-1 (`PUSHMM 4,(4); LOMMP 4,CTPINV(4)`), then `PUSHMM 4,(4)`
again so that B holds SV x CTP^-1; 3. draw the fixed objects; 4. continue as
before, i.e. for each plane `LOMMP 4,UAP(4)` / `LOMMP 4,TWP(4)` against the
B that now holds the viewing transform, drawing each. The tower itself need
not be drawn if none of it is visible to the operator.

*What the United pilot sees:* 1. load [SV]; 2. multiply [UAP]^-1; 3. draw the
three-dimensional space; 4. multiply [TWP]; 5. draw the TWA plane (none of
the United plane is visible to its own pilot).

The appendix notes two strategies: keep [SV] in the LDS-1 and concatenate in
hardware (cleaner data base), or pre-multiply in PDP-10 software (faster
display) (REF AIII-3, pdf 252). The inverses are computed by the PDP-10.

### 9.2 Moving cart: the manual's matrix-concatenation listing (REF 9-20..9-24, pdf 201-205)

This is the manual's only complete program using the matrix multiplier the
way the airport problem requires, so it is listed and explained instruction
by instruction. PDP-10 side: `RATIO = RW/RC`, then forever: THETAW += DELTAW,
THETAC = THETAW x RATIO, compute sines/cosines as fixed-point fractions and
poke them into the matrix tables: `HRLM 0,WHLMAT+3` (sin into left half of
row 1 word 1), `HRRM 0,WHLMAT+3`, `MOVNS 0 / HRRM 0,WHLMAT+4` (-sin), cos
into WHLMAT+2 and +5 both halves; sin/cos of THETAC into CARMAT+1, +4, +0,
+5 (REF 9-20). LDS-1 side:

| Instruction | Explanation |
|---|---|
| `BEGIN: LI DIR,104000` | 3D and matrix multiplier active (Nov70 DIR bits 20 and 24) |
| `LOMDIR MD` with `MD: XWD 11020,0` | MM directive: J MOC (bit 8) set, output to the clipper |
| `DRACAR: LOMM 0,CARMAT(4)` | load matrix A (rows 0-3) from 8 words: [cos, 0],[sin, sin] / [0,1],[0,0] / [-sin,0],[cos,cos] / [TX=0,TY=-140],[TZ=1000,TZ]: a rotation by THETAC in X-Z and a translation 1000 deep, 140 down; column 4 duplicates column 3 |
| `LI RCR,-12` | 10 (decimal) items: a setpoint plus 9 draws |
| `POLAA CART(RPTM)` | polygon through the cart data; each item is two words [X,Y],[Z,W=1]; the MM emits [X',Y'],[Z',Z'] to the clipper, which clips in the pyramid, divides and draws |
| `LI RCR,-6` / `LINAA @(RPTM)` | three unconnected lines, continuing from where RAR stopped |
| `PUSHMM 4,(4)` | copy A (the cart matrix) into B |
| `LOMMP 4,WHLMAT(4)` | A <- WHLMAT x B: wheel rotation about X by THETAW then placed on the cart; V(Mw Mc) = (V Mw)Mc |
| `JMPPSH WHEEL` | subroutine `WHEEL: LI RCR,-4; LINAA WHL(RPTM); PEEL` draws four spokes (two lines) |
| `LOMMP 7,WHEEL2(1)` | only the translation row differs between wheels: row 3 of A <- [TX TY TZ TZ] x B |
| `JMPPSH WHEEL` ... `LOMMP 7,WHEEL3(1)`, `WHEEL4` | wheels 3 and 4 likewise |
| `JMP DRACAR` | next frame: the PDP-10 has meanwhile updated the tables |

### 9.3 Other listed examples, briefly

* **2D star / HITANG** (REF 9-4, pdf 185; SRM V-3, pdf 60): `OPDEF THRURR
  [DD+TO+SL]`; `LI RCR,-4; LOCLA HITANG,[0](1); SETPTA CNTR2D; THRURR @(RPTM);
  STCL HITANG,STACK(1); JMP SHOW2D` draws four size-relative lines through the
  centre (each from cur-D to cur+D) and stores the hit/angle counts for the
  console lights.
* **Squares in 3D** (REF 9-17/9-18, pdf 198-199): `LI DIR,4000` (3D); `SETPTA
  PNT3S`; `CNT3S: LI RCR,-2; LIPSHM RCR,-4; DRAWTR TAB3S(RPTM); SETPTR
  @(PEELM); IJNRCR CNT3S+1; JMP SHOW3S+1` - RCR counts data *points* (two
  words each); `SETPTR @(PEELM)` uses the RAR left after the table (the word
  pair `0,0 / 40,40` moves Z out by 40) and peels the marked RCR back.
* **Chess board** (REF 9-7, pdf 188): nested use of RCR via the stack, `CM
  (PF0)` toggling cross-hatching, `POLRR TABCHS(RPTM)` squares.
* **Boxing** (REF 9-9..9-11, pdf 190-192): `LOCLSR @INST,(1); JIF
  @NOBOX(AICF); SKCL VIEWLB,(4); BOXSA MASTER; ...; RTCLA WINDRT,(4)`.
* **Self (graph) mode** (REF 9-31/9-32, pdf 212-213): `LOCLA CDIR,[5](1)` =
  SELF X; `LI DIR,1000` + `LOCLA CDIR,[3]` = DO TWICE + SELF Y.
* **Character strings** (REF 8-44, pdf 181): FONT = `XWD 341044,BASE`
  (pointer 34, size 10, take, generator off), `DOCHAR WORDS(RPTM)`.

---

## 10. Simulator checklist

A behavioural simulator built from this document needs:

1. **Memory and host**: 36-bit words, 18-bit addresses, optional mapper
   (section 7.7); device 130 CONO/CONI/DATAO (7.2-7.4); PI request line.
2. **Channel Control**: the 16 registers (3.1), DIR (3.2, Nov70), SR
   conditions (3.7), mode machine (3.3), instruction decode by group (3.4-3.9),
   push/peel semantics with the pushed word being an LI instruction (3.5),
   group 3 transfer loop (3.8), DS/SS state machines and RSR for REPEAT (3.9),
   indirect pointer words (3.9 step 5), WCR/WAR writes, stop conditions.
3. **Matrix Multiplier**: 64 x 18-bit rows, MDIR (4.4), the row-vector
   product with 20-bit output (4.2, 2.3), LOMMP, push/pop/slide, normalize,
   curve iteration (4.5).
4. **Clipper**: registers (5.1), CDIR (5.3), the DATA-step table (5.5) that
   turns command + data into P and N, SAVE update (ENDR vs ENDN), 2D/3D
   window-edge coordinates, trivial reject, midpoint clipping with
   round-toward-zero halving, HIT/AIC/counters, ratio-and-proportion
   division to the viewport, AGREE, PTOM/NTOM/STOM output (5.7), box (5.8),
   CURVE second pass (5.6).
5. **Scope**: MOVE/DRAW stream with 12-bit coordinates, intensity, dash,
   select mask (6).

---

## 11. Discrepancies, uncertainties and unreadable material

* **DIR layout** differs between Jan 1970 (plain bits, includes STOS/STOM/
  ZTOS/PTOM/ATOM/CURVE/MEF/SELF/dotted/MOM/MOC) and Nov 1970 (J/K pairs, with
  the output modes moved to CDIR and MDIR). Both are given in 3.2; the
  examples in each manual are consistent with their own table.
* **SS codes RX/AX**: Jan 1970 RX=006/AX=007 (SRM IV-7, Fig III.3); Nov 1970
  RX=007/AX=006 (REF 7-49, AII-11) and the instruction definitions LINAR=466,
  LINRA=467 follow Nov 1970. A simulator should use the Nov 1970 assignment.
* **PUSHMM/POPMM opcodes**: REF 7-27 says store+DEV 6 (= 326) is "push" and
  retrieve+DEV 6 (= 346) is "pop"; the structure boxes on REF 7-39/7-40 show
  PUSHMM = 366 with assembler definition [326] and POPMM = 326 with [366]; REF
  AII-10 lists POPMM = [326] described as "Push" and PUSHMM = [366] described
  as "Pop". The safest reading is that opcode 326 copies A into the named rows
  (push) and 366 copies the named rows into A (pop); both must be accepted and
  the user warned.
* **LOCLSR opcode**: SRM IV-7 prints 304 (a typo; it is 303 in REF 7-29 and
  AII-10).
* **MDIR constants in REF AII-7** are printed one octal digit too large
  (JMOC = 10000000000 would be bit 5); Fig 3.8 and the assembled examples put
  J MOC at bit 8, take-TM at 12, TM at 13-14, J MCURVE at 15, take-Q at 17.
* **Register 11**: NAMERT in Jan 1970 (SRM Fig I.4), CDIR in Nov 1970.
* **Scope select / permit bit positions**: a handwritten note in SRM III-11
  says operation of the feature is questionable and the bit positions may
  differ; REF Fig 4.5 gives select 0-7, take 8, permit 9-16.
* **Exact directive-cable bit numbering**: the clipper manual numbers the
  16 directive bits 1-16 (CDM Fig 16.1) while the channel control COMMAND
  table (SRM Table 4.7) numbers 0-17; the correspondence of individual bits
  (e.g. whether "FROM" is COMMAND bit 8 or directive bit 10) could not be
  pinned down from the scans; the functional decode in 3.10 is what matters
  to a behavioural model.
* **Rounding in the clip step**: CDM 6-5 says the adders round toward zero
  when "autoround" is set and CLIP sets both autoround bits (ROUNDC = 44);
  whether a result of exactly -1/2 rounds to 0 or -1 is not stated. For
  bit-exact reproduction the 64-word ROM bit dump (CDM 19.5, pdf 180-182) and
  the poke-control 8x8 ROM contents would be needed; the dump is a dot-matrix
  printout that is only partly legible in the scan (the step-name header and
  the per-step octal word-line counts on pdf 182 are readable; the bit matrix
  on pdf 180-181 is not reliably readable).
* **CDM Fig 3.1 boxing case charts** (pdf 51-53) are handwritten and only
  partially legible; the eight intersection cases per axis are described in
  5.8 from the step text, not from the charts.
* **CDM section 19.6** (ROM component placement) and sections 17/17A (clock
  and control panel) were read but contain nothing a behavioural simulator
  needs beyond the handshake description in 6.
* Not read: CDM chapters 9-11 beyond their first pages (ROM construction),
  the Channel Control Maintenance manual and the Line Generator manuals (not
  in the requested set).
