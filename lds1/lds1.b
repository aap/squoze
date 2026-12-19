#include "lds1/lds1b.h"
/* The LDS-1 from B.  An instruction is a word made by ins(), a display
   program is a vector of them built at run time (B's pointers are the
   word addresses the LDS-1 wants), and the PDP-10 drives device 130
   through xct().  After the reference manual's INDISP (REF 9-1). */

/* an instruction word: OP A,@Y(X) */
ins(op, a, i, x, y) {
	return((op << 27) | (a << 23) | (i << 22) | (x << 18) | (y & 0777777));
}

/* two halves */
xy(x, y) {
	return(((x & 0777777) << 18) | (y & 0777777));
}

/* a floating number as an 18-bit fraction, for matrix elements */
frac(f) {
	auto v;
	v = ##(f #* 131072.);
	if(v > 131071) v = 131071;
	if(v < -131072) v = -131072;
	return(v & 0777777);
}

/* system clear; the processor pauses */
lds1reset() {
	xct(CONO_DP + 0515304, 0);
}

/* stopped and ready? */
lds1ready() {
	auto s;
	xct(CONI_DP + &s, 0);
	return(s & 04000);
}

/* one instruction into the paused processor, privileged */
lds1datao(w) {
	while(!lds1ready());
	xct(DATAO_DP + &w, 0);
}

lds1resume() {
	xct(CONO_DP + 0400, 0);
}

lds1pause() {
	xct(CONO_DP + 04000, 0);
	while(!lds1ready());
}

/* clear everything, select scope 0, and run the display program at entry */
lds1start(entry) {
	auto sel;
	sel = xy(0401400, 0770000);
	lds1reset();
	lds1datao(ins(LI, DIR, 0, PROGM, 052405));
	lds1datao(ins(LI, SR, 0, 0, 0));
	lds1datao(ins(LOCLA, SELINT, 0, 1, &sel));
	lds1datao(ins(LI, PC, 0, 0, entry));
	lds1resume();
}
