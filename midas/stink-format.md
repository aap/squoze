# The MIDAS / STINK relocatable format

Sources: `S` = /u/aap/src/nts/syseng/stink.107, `M` = /u/aap/src/nts/syseng/midas.x50
(line numbers). All numbers octal. Bits of a word are written as a left-half
mask, e.g. `040000,,0`. Checked by `stink.py` against `ref.garden` (see the end).
Things I did not see exercised by gio.rel / midas.rel are marked **(unused here)**;
things I am not sure of are marked **(unsure)**.

## 1. File = sequence of blocks

    header                      one word, must be > 0
    n words                     n = header bits 220700 (7 bits: LH & 177)
    checksum

- Header (S 387-399, M 3818, 3834): `LH>>7 & 177` = block type, `LH & 177` =
  count of words after the header, not counting the checksum. RH = load address
  (types 2, 3) or loader command number (type 1). The top 3 bits below the sign
  (`h>>32`) hold the condition of loader command 5, otherwise 0 (M 4130).
- A header <= 0 ends the load (S 394). Otherwise the file just ends after the
  program name block.
- Checksum (S 531-534, 381-384; M 3826-3832): add header and the n words with
  end-around carry (36-bit add; on carry out of bit 0 add 1); the checksum word
  is the complement of that sum, so everything including it sums to 777777777777.
- MIDAS closes a block at about 37 words (BSIZE, M 240, 3790), but never between
  the words of one item (flag CONT).

Block types (S 400-410, M 306-315):

| type | name | used here | contents |
|---|---|---|---|
| 1 | loader command | yes | RH of header = command; body = coded data giving the value |
| 2 | absolute | yes (LOC 41) | coded data, loaded from RH(header) |
| 3 | relocatable | yes | coded data, loaded from RH(header) + relocation |
| 4 | program name | yes | squoze name (+ a second junk word), ends a program |
| 5 | library | no | library search conditions |
| 6 | common loading | no | not really implemented in STINK 107 (S 58) |
| 7 | global parameter assignment | yes | squoze name, then coded data giving its value |
| 10 | local symbols | yes | pairs squoze, value for DDT |
| 11 | load-time conditional | yes | squoze names to test |
| 12 | end of conditional | yes | empty |
| 14-17 | (M 316-319) | no | newer MIDAS only, unknown to STINK 107 |

## 2. Coded data: 3 code bits per item

The body of blocks 1, 2, 3 and (after the name) 7 is a stream of items steered by
3-bit codes. Codes come 12 to a word, leftmost first (S 545-553, 561). A code
word is read **only when the next code is needed and the current word is used
up**; the bit pointer is reset by every block header (S 390-391). So the first
word of a body is a code word, and later code words are interleaved wherever the
13th, 25th ... code is called for. Consequence: after code 7 the loader first
reads the squoze and only then asks for the second code, so if 7 was the 12th
code of a word, the next code word sits *after* the squoze (M 3752-3756,
"REALLY!"). Unused codes at the end are 0; the block count stops the loop
(S 381-386: when the count runs out the checksum is checked and the block ends,
whatever the loader was in the middle of).

| code | words that follow | meaning | S | M |
|---|---|---|---|---|
| 0 | W | store W | 83-103 | 3982-3986 |
| 1 | W | store W, RH + relocation | 264-271 | |
| 2 | W | store W, LH + relocation **(unused here)** | | |
| 3 | W | store W, both halves + relocation | | |
| 4 | S | add value of symbol S to the next stored word | 107-128 | 3949-3966 |
| 5 | S | subtract it (MINF) | 110 (TT=1 becomes the 10 bit) | 3949 |
| 6 | S, P | link request (section 4) | 289-304 | 3051-3064, 3927-3930 |
| 70 | S, V | define S = V | 145-158 | 3113-3118 |
| 71 | W | store W with RH + common origin **(unused)** | 330 | |
| 72 | S | local S is really global | 306-321 | 3383-3388 |
| 73 | S | library request: enter S as wanted **(unused)** | 323 | 4991-4998 |
| 74 | S, V | define S = V, redefinition allowed (from `=`) | 144 | 2992 |
| 75 | N | multiply the next global (code 4/5) by N, 0<N<2000 | 327, 112-114 | 3971-3976 |
| 76 | S | define S = current location (+ global offset) | 333 | 2310-2313 |

"Relocation" for codes 1-3 is always FACTOR, the origin of the current program,
added to a half without carry into the other (S 265-270).

Storing (S 87-103): `w = W + AWORD` (36-bit add), then `RH(w) += RHSUM` without
carry into LH; AWORD and RHSUM are the sums collected by preceding code 4/5 items
and are cleared; the word goes to ADR and ADR is incremented. ADR is a register
that survives block boundaries; type 2/3 headers set it.

### Squoze words

Low 32 bits: name in radix 50 (0 blank, 1-12 digits, 13-44 letters, 45 `.`,
46 `$`, 47 `%`). Bit `040000,,0` = global; it is part of the name for lookup
(S 247-251: only the top 3 bits are stripped, entries keep 100000 only for
program names), so local FOO and global FOO are different symbols.
Top 3 bits depend on the code:

- with code 4/5 (S 110-111, 209-223; M 3957-3965, 3978): how the value V is
  added. `400000` swap halves of V first; low two bits select the field:
  0 whole word, 1 right half only (carry lost), 2 left half only (V with RH
  cleared), 3 accumulator (V rotated left 5). Order of operations: negate
  (code 5), multiply (code 75), swap, field. So 6 = "V into the left half",
  7 = "V into the AC field" (swap then rot 5 = shift 27). Used here: 0, 1, 6, 7.
- with code 70/74 (S 145-146): `100000` relocate RH of V, `200000` relocate LH.
- with code 6, 72, 73, 76: nothing.
- in block 10 (S 497-499; M 4670-4675): `100000` reloc RH, `200000` reloc LH,
  `400000` half-killed.
- in block 11/5: `200000` = "not", `400000` = start of next alternative.

## 3. Symbols: definitions, requests

STINK keeps one table (grows down from the DDT symbols; S 281-288). An entry is
either defined (name, value) or undefined (name followed by a list of reference
words, S 120-121, 273-277). Four built-in symbols are searched after the table
(S 248, 570-580): `$R.` = FACTOR, `$.` = ADR + global offset at the time of the
reference (for a command block: the ADR before the block), `.LVAL1`, `.LVAL2`.

Request (code 4/5, S 107-135):
- symbol defined: add its value at once into AWORD / RHSUM (S 124-128).
- else remember (flags,,ADR) where ADR is where the *next* stored word will go.
  Flags (LH): 10 negate, 4 swap, 3 field, 20..20000 the multiplier (S 114).
  In a command block an undefined symbol is an error "UGA" (S 118-119, 420).

Definition (code 70/74/76, block 7; S 147-158, 176-207):
- symbol has pending requests: for each reference apply the value to the word
  already in memory (S 200-207, same arithmetic as storing; link references are
  unthreaded, section 4; references below address 41 are skipped, S 186), delete
  the entry, then continue as "not seen".
- not seen: enter it if it is global, or if flag GPARAM (set by code 76 and
  block 7) or INDEF (inside a global-location section) is on; otherwise a local
  definition is simply dropped (S 138-142). MIDAS only tells the loader about
  locals the loader has to resolve. **Quirk:** GPARAM is cleared only on the
  paths through DEF4 (S 157), not when a new entry is made, so it can stay on
  after code 76 and make following local definitions stick until the next one
  that is dropped. Harmless: locals are purged at program end. stink.py copies it.
- already defined: code 74 / block 7 overwrite; code 70/76 compare and complain
  "MDG" if different (S 153-156).

Code 72 (S 306-321): the local entry is renamed global; if the global already
has a value the local's pending references are filled with it; if the global is
also pending both lists wait (4 uses here).

Code 75 (S 327, M 3971): the word after it is the multiplier itself, not a
squoze. 6 uses here.

Block 7, global parameter assignment (S 412-414, 478-484; M 3032-3045): first
word squoze name, rest coded data assembled into a scratch cell exactly like a
loader command; at block end the name is defined (redefinition allowed, GPARAM
so that locals are entered too). MIDAS uses it when the value of `SYM=expr`
needs the loader (globals in expr, or inside a load-time conditional).

## 4. Links (code 6)

For a symbol referenced only in address fields MIDAS does not emit a request per
use: it chains the uses through their right halves. The first use is assembled
with RH 0, each later use with RH = address of the previous use (as code 1 if
that address is relocatable; M 3927-3938). At the definition (M 2293, 3126) or at
the end (.LNKOT, M 4253-4290) it emits code 6, the squoze, and a word P:
RH = address of the last use, `100000,,0` set if that address needs FACTOR added
(S 289-292; M 3059-3061).

Loader (S 293-304, 191-197): if the symbol is defined, walk the chain now: at
each address take the old RH as the next address, put the value in RH (LH
untouched), stop at next = 0. Otherwise keep (100000,,address) as a reference
and walk the chain when the symbol gets defined. Note the chain is walked over
already loaded and already relocated words, and that the link request for a
local normally comes *before* its code 70 definition: 487 links, 486 code 70
here. This is how nearly all forward references are done.

## 5. Loader commands (block type 1, S 416-474; M 4185-4190)

The body is coded data, "loaded" into scratch cells T1, T1+1, T1+2 with the real
ADR saved and restored; when the block is complete the command in RH(header) is
done with D = first word:

| cmd | name | action | here |
|---|---|---|---|
| 1 | jump | if D != 0, start address = D (S 442) | 2 (both `100`, absolute) |
| 2 | global location | ADR = D; following type 3 blocks add D instead of FACTOR to their header address; flag INDEF (S 447-452; M 4350-4358) | 17 |
| 3 | common origin | COMLOC = D | no |
| 4 | end global location | type 3 blocks use FACTOR again (S 454; M 4360) | no |
| 5 | conditional on value | compare D with 0 by the condition in the header (JUMP-style: 1 L, 2 E, 3 LE, 4 A, 5 GE, 6 N, 7 G); if false skip to matching type 12 (S 458-461, 418-419; M 4122-4134) | no |
| 6 | global offset | offset added to `$.` (S 463), reset at program end | no |
| 7 | .LOP | execute instruction T1 with AC 4 = T1+1, AC 5 = T1+2 (if its AC, index and address are 0 it becomes `op 4,5`); AC 4 becomes `.LVAL1`, AC 5 `.LVAL2` (S 466-474; M 4967-4981) | 2 (`IDIV`) |

MIDAS turns `LOC expr` with a global in expr into command 2, and from then on
every `BLOCK n` into command 2 with value `$.+n` (most of the 17 here), so `$.`
must be exact. Words relocated by codes 1-3 still use FACTOR.

stink.py implements .LOP only for IDIV, IMUL, ADD, SUB in the default `op 4,5`
form.

## 6. Load-time conditionals (blocks 11, 12; S 339-377; M 4075-4118)

Block 11 holds squoze words (global bit set by MIDAS). A word tests "symbol is
in the table" (defined or merely requested), inverted if `200000,,0` is set.
Tests are ANDed; a word with the sign bit starts another alternative (OR). If
the test fails every following block is skipped up to the matching type 12,
counting nested type 11 and command-5 blocks. If it succeeds loading continues
and the type 12 block is ignored. Here: 4 conditionals, `IFDEF .NMAC` /
`IFNDEF .NMAC` style pairs around block 7 assignments; two are skipped.
**(unsure)** about the exact semantics of a sign-bit word after a *successful*
alternative with more than one alternative (I read S 374-376 as "stop, load");
not exercised.

## 7. Programs following each other

- STINK starts with FACTOR = 100 (S 573, 1339) — the first program is loaded at
  100. ADR, FACTOR and the table persist over L commands.
- MIDAS ends a program with: an empty type 3 block whose address is the final
  location counter ("program break", M 4155-4158) — this is what sets ADR; then
  command 1; the symbol blocks (type 10); the program name block (M 4711-4717).
- Program name block (S 506-529): word 1 squoze name. If `040000,,0` is set
  ("real end", MIDAS always sets it) FACTOR = ADR, so the next program starts
  exactly at the previous break (GIO: 100-445, MIDAS at 446). Then defined
  locals leave the loader table (to DDT's table, or nowhere after an N load;
  S 788-817), global offset and the global-location mode are reset (S 527-528).
  Undefined entries stay. The second word of the block is junk (MIDAS calls
  OUTPUT twice, M 4715-4716) and is skipped.
- Globals stay in the table for later programs. gio.rel defines 9 globals
  (A, P, GO2, RPA, TAB, TYO, TPPB, TFEED, INCHR3) that midas.rel may use, and
  ends with 9 symbols still requested (FF, INIT, LPDL, NPSS, PDL, PLOD, PS1,
  PS2, PSYMS) whose words in GIO are filled when midas.rel defines them.
- Start address: the last non-zero command 1 value. Both programs say absolute
  100 (code 0), i.e. GIO's first word.

## 8. Low memory

STINK 107 does not load below 41 (LOWLOD, S 26, 91-92) and keeps 41-46 in a
displaced copy while it runs, swapping them in on exit (S 93-94, 993-1000) — to
the program this is the same as loading them. midas.rel has one absolute block:
`LOC 41` / `JSR` (the UUO handler; its address arrives by a link). Nothing is
put into 40. The time-sharing STINK that made ref.garden
(/u/aap/src/b/pdp10_its/stinkb.202, not one of the given sources) has LOWLOD = 0
and, when dumping, writes "top of low segment" into 20 and `HIORG,,HIGTOP` into
21 (lines 2754-2765 there).

## 9. Symbol table output

- Block type 10 (S 486-503; M 4613-4680): pairs (squoze, value) for every
  defined local MIDAS did not hand to the loader; squoze top bits as in section 2.
  STINK relocates the value and stores the pair as a DDT local (`100000,,0`).
  They do not affect the loaded code; stink.py skips them.
- At program end the program name is entered with value `ADR,,old FACTOR`
  (S 508-522), and with T (S 783) the defined globals are moved to DDT's table.
- ref.garden has 1560 symbols after the start word: 2 program names, 30 globals,
  1403 locals, 124 half-killed locals, 1 other; not compared.

## 10. Check against ref.garden

`python3 stink.py gio.rel midas.rel > out.words; python3 cmp.py ref.garden out.words`

ref.garden: JRST 1, 21 SBLK blocks (all checksums good), 5332 words in 20-331354,
start word `JUMPA 100`. stink.py: 5458 words in 41-331353, start 100.

- 5324 addresses have the same word on both sides (5250 of them non-zero).
- 139 addresses are a zero word on one side and absent on the other: 133 zeros
  that the .rel files load explicitly and the ITS dump leaves out (it drops runs
  of zeros), 6 zeros the dump includes (21, 42, 10542, 10726, 12747, 331354).
  An SBLK dump cannot tell "loaded zero" from "never loaded".
- 2 real differences:
  - 20: ref 000000331777, mine nothing. Written by the TS STINK dump (top of the
    low segment, section 8), not by anything in the .rel files.
  - 10666: ref 400017,,010665, mine 0,,010665. The literal `[.SPICL,,[-1]]`
    (M 4457). `.SPICL` is undefined in this assembly (midas.log says so) and is
    left as a local request with field code 6 (value into LH); MIDAS 73 on ITS
    has `.SPICL==400017` built in. An assembler difference: feeding the linker
    a block-7 definition of local `.SPICL` = 400017 before midas.rel
    (spicl.rel) makes this word agree too, leaving only location 20.
