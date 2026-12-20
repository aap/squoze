#include "lds1/lds1b.h"
/* A page of Latin and Greek on the line drawing display, in
   Hershey's letters.  Each line is its text, nine bits a character,
   and the display draws it by itself (chars.b). */

dlist[80];
text[400];
tp;		/* how much of text is taken */
pos[12]; win[12]; nl;
font; vp; cd;
stack[40];
sink[40];
w[1];

/* A line: the string s, its base at y on the display, its size in
   quarters of a point of the display to one of Hershey's units.  The
   display is told how large to draw by how much of the letters' space
   the screen is to show. */
put(d, s, y, size) {
	extrn text, tp, pos, win, nl, w, font;
	auto n, t, half;
	t = text + tp;
	n = compose(t, s, w);
	tp = tp + (n + 3)/4;
	half = 2047*32/size;		/* the screen is this many units each way */
	win[nl] = xy(half, half);
	pos[nl] = xy(0 - w[0]*4, y*32/size);	/* the middle of the line in the middle */
	*d++ = ins(LOCLSA, WIND, 0, 1, win + nl);
	*d++ = ins(SETPTA, 0, 0, 0, pos + nl);
	*d++ = ins(0314, 1, 0, 1, &font);	/* LOCB: FONT again, to begin at a word's first character */
	*d++ = ins(LI, RCR, 0, 0, 0 - n);
	*d++ = ins(DOCHAR, 0, 0, RPTM, t);
	nl++;
	return(d);
}

main() {
	extrn dlist, font, vp, cd, stack, sink, ftab, tp;
	auto d, show, n;

	n = fbuild();
	font = (077 << 30) | (011 << 24) | (1 << 23) | ftab;	/* nine bits a character */
	vp = xy(03777, 03777);
	cd = xy(CDPLAIN, 0);
	d = dlist;
	*d++ = ins(LI, SP, 0, 0, stack + 40);
	*d++ = ins(LI, DSP, 0, 0, sink);
	*d++ = ins(LOCLSA, VIEW, 0, 1, &vp);
	*d++ = ins(LOCLA, CDIR, 0, 1, &cd);
	show = d;
	d = put(d, "Arma virumque cano, Troiae qui primus ab oris", 1300, 14);
	d = put(d, "Italiam fato profugus Laviniaque venit", 1050, 14);
	d = put(d, "litora, multum ille et terris iactatus et alto", 800, 14);
	d = put(d, "{mh=nin a)/eide qea\ Phlhi+a/dew A)xilh=os}", 250, 18);
	d = put(d, "{ou)lome/nhn, h(\ muri/' A)xaioi=s a)/lge' e)/qhke}", -50, 18);
	d = put(d, "regam: 220 620", -700, 12);
	d = put(d, "A. V. Hershey 1967    LDS-1 1969    PDP-10", -1500, 9);
	*d++ = ins(LI, PC, 0, 0, show);
	printf("%d words of letters, %d of text*n", n, tp);
	lds1start(dlist);
	while(1) msleep(1000);
}
