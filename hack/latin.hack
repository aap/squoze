; Four Latin verbs, in the notation of DDT's instruction table.
;
; A form is a number of nine bits, three octal digits, as an
; instruction's operation is:
;
;	tense   0 present  1 imperfect  2 future  3 perfect
;	        4 pluperfect  5 future perfect
;	        6 present subjunctive  7 imperfect subjunctive
;	verb    0 amare  1 monere  2 regere  3 audire
;	person  0 I  1 thou  2 he   and 4 more for we, you, they
;
; so 222 is REGET and 035 is AUDITIS.  As with MOV and its E, N, M
; and S, a stem is spelled once for each thing done to it, and the
; endings once for all the verbs that share them.

63^ PRS/ IMP/ FUT/ PRF/ PLU/ FPF/ SBJ/ ISJ/

PRS: 32^ AM P1/ MON E OS/ REG P3/ AUDI P4/
IMP: 32^ AMA BA/ MONE BA/ REGE BA/ AUDIE BA/
FUT: 32^ AMA BO/ MONE BO/ REG EF/ AUDI EF/
PRF: 32^ AMAV PF/ MONU PF/ REX PF/ AUDIV PF/
PLU: 32^ AMAV ERA/ MONU ERA/ REX ERA/ AUDIV ERA/
FPF: 32^ AMAV ER/ MONU ER/ REX ER/ AUDIV ER/
SBJ: 32^ AME M/ MONEA M/ REGA M/ AUDIA M/
ISJ: 32^ AMARE M/ MONERE M/ REGERE M/ AUDIRE M/

; the endings.  The fourth and the eighth of each are persons there
; are none of.
P1: 03^ O. AS. AT. . AMUS. ATIS. ANT. .
OS: 03^ O. S. T. . MUS. TIS. NT. .
P3: 03^ O. IS. IT. . IMUS. ITIS. UNT. .
P4: 03^ O. S. T. . MUS. TIS. UNT. .
M:  03^ M. S. T. . MUS. TIS. NT. .
EF: 03^ AM. ES. ET. . EMUS. ETIS. ENT. .
PF: 03^ I. ISTI. IT. . IMUS. ISTIS. ERUNT. .
BA: BA M/
BO: B P3/
ERA: ERA M/
ER: ER 03^ O. IS. IT. . IMUS. ITIS. INT. .
