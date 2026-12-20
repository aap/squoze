#include "lds1/lds1b.h"
/* Text drawn by the display's own character orders.

   The LDS-1 can take a string of characters apart by itself: DOCHAR
   takes them from memory, as many bits each as the FONT register
   says, and for each one does the instruction it finds that far into
   a table.  Here a character is nine bits and the table's instruction
   calls a little display subroutine that draws the letter with lines
   from where the beam is, and leaves the beam where the next letter
   begins.  So a line of the page is the text itself and three
   instructions; the PDP-10 does nothing while it is shown.

   fbuild() makes the table and the subroutines from Hershey's letters
   (hfont.b, hmarks.b), 8 of the display's units to one of his.
   compose() makes a string into such text.

   Characters, besides text.b's letters:
	400+n	the beam n units back, n from 0 to 37
	440+n	and forward
	501-514	the marks, drawn about where the beam is: acute, grave,
		circumflex, smooth, rough, diaeresis, iota subscript,
		smooth with acute, rough with acute, a circumflex higher
		up, smooth with grave, rough with grave */

fcode[24000];	/* the subroutines and what they draw */
ftab[512];	/* an instruction for every character */
fp;		/* how far fcode is filled */
cx; cy;		/* where the beam is while a letter is being written out */

/* the strokes of the character at g, moved by ox and oy, as moves and
   lines from wherever the beam is, to fcode */
fstrokes(g, ox, oy) {
	extrn fcode, fp, cx, cy;
	auto k, m, j, p, x, y, px, py, have;
	m = g[1];
	have = 0;
	k = 0;
	while(k < m) {
		j = 0;
		while(j < 2) {
			p = j ? g[2 + k] & 0777777 : (g[2 + k] >> 18) & 0777777;
			if(p == 0400000) have = 0;
			else {
				x = (co(p >> 9) + ox)*8;
				y = (co(p) + oy)*8;
				if(have) {
					fcode[fp++] = xy(px - cx, py - cy);	/* the beam to where the line begins */
					fcode[fp++] = xy(x - px, y - py);	/* and the line */
					cx = x; cy = y;
				}
				px = x; py = y;
				have = 1;
			}
			j++;
		}
		k++;
	}
}

/* a subroutine: the lines of one or two characters, the beam coming
   in at l and going out at r */
fsub(c, g, h, ox, oy, hx, hy, l, r) {
	extrn fcode, ftab, fp, cx, cy;
	auto s, d;
	s = fcode + fp;
	fp = fp + 6;
	d = fcode + fp;
	cx = l*8; cy = 0;
	fstrokes(g, ox, oy);
	if(h) fstrokes(h, hx, hy);
	fcode[fp++] = xy(r*8 - cx, 0 - cy);	/* to where the next one begins */
	s[0] = ins(LIPSH, RAR, 1, 0, 0);	/* what the string was doing is kept */
	s[1] = ins(LIPSH, RCR, 1, 0, 0);
	s[2] = ins(LIPSH, RSR, 1, 0, 0);
	s[3] = ins(LI, RCR, 0, 0, d - (fcode + fp));
	s[4] = ins(LINRR, 0, 0, RPTM, d);
	s[5] = ins(LI, 0, 1, PEELM, 0);		/* and given back */
	ftab[c] = ins(LIPSHM, PC, 0, PROGM, s);
}

fbuild() {
	extrn fcode, ftab, fp, hindex, hdata, hmarki, hmarkd;
	auto c, g, n, s;
	fp = 0;
	c = 0;
	while(c < 512) ftab[c++] = ins(LI, 0, 1, 0, 0);	/* nothing */
	c = 040;
	while(c < 0177) {
		g = hdata + hindex[c - 040];
		fsub(c, g, 0, 0, 0, 0, 0, half(g[0] >> 18), half(g[0]));
		g = hdata + hindex[0137 + c - 040];
		fsub(c + 0200, g, 0, 0, 0, 0, 0, half(g[0] >> 18), half(g[0]));
		c++;
	}
	g = hmarkd + hmarki[0];		/* the sigma that ends a word */
	fsub(0352, g, 0, 0, 0, 0, 0, half(g[0] >> 18), half(g[0]));
	n = 1;
	while(n <= 9) {
		fsub(0500 + n, hmarkd + hmarki[n], 0, 0, 0, 0, 0, 0, 0);
		n++;
	}
	fsub(0512, hmarkd + hmarki[3], 0, 0, 5, 0, 0, 0, 0);
	fsub(0513, hmarkd + hmarki[4], hmarkd + hmarki[2], -4, 0, 4, 0, 0, 0);
	fsub(0514, hmarkd + hmarki[5], hmarkd + hmarki[2], -4, 0, 4, 0, 0, 0);
	/* the beam back and forward */
	n = 0;
	while(n < 040) {
		c = 0;
		while(c < 2) {
			s = fcode + fp;
			s[0] = ins(LIPSH, RAR, 1, 0, 0);
			s[1] = ins(LIPSH, RSR, 1, 0, 0);
			s[2] = ins(SETPTR, 0, 0, 0, s + 4);
			s[3] = ins(LI, 0, 1, PEELM, 0);
			s[4] = xy(c ? n*8 : 0 - n*8, 0);
			ftab[(c ? 0440 : 0400) + n] = ins(LIPSHM, PC, 0, PROGM, s);
			fp = fp + 5;
			c++;
		}
		n++;
	}
	return(fp);
}

/* is c one of Beta Code's marks; which */
bmark(c) {
	if(c == '/') return(1);
	if(c == '\') return(2);
	if(c == '=') return(3);
	if(c == ')') return(4);
	if(c == '(') return(5);
	if(c == '+') return(6);
	if(c == '|') return(7);
	return(0);
}

letter(c) {
	return(c >= 'A' && c <= 'Z' || c >= 'a' && c <= 'z');
}

/* The string s as text for DOCHAR at v: Greek between { and }, in
   Beta Code.  How many characters; and in wd[0] how wide they are, in
   Hershey's units. */
compose(v, s, wd) {
	extrn hindex, hdata, hmarki, hmarkd;
	auto i, n, c, g, k, m, m2, gl, back, cap, w;
	i = n = g = w = 0;
	back = cap = 0;
	while((c = char(s, i++)) != '*e') {
		if(c == '{') g = 0200;
		else if(c == '}') g = 0;
		else if(g && (m = bmark(c))) {
			/* a mark: over the middle of the letter before, or at
			   the upper left of a capital; two of them together
			   are one character */
			m2 = bmark(char(s, i));
			if((m == 4 || m == 5) && m2 == 1) { m = m + 4; i++; m2 = 0; }
			else if((m == 4 || m == 5) && m2 == 2) { m = m + 7; i++; m2 = 0; }
			else if((m == 4 || m == 5) && m2 == 3) { i++; m2 = 10; }
			else m2 = 0;
			put9(v, n++, 0400 + back);
			put9(v, n++, 0500 + m);
			if(m2) put9(v, n++, 0500 + m2);
			put9(v, n++, 0440 + back);
		} else {
			if(g && c == 's') {
				k = i;
				while(bmark(char(s, k))) k++;
				c = letter(char(s, k)) ? 's' : 'j';
			}
			k = g && (letter(c) || c == 'j') ? c + 0200 : c;
			put9(v, n++, k);
			gl = k == 0352 ? hmarkd + hmarki[0] :
				hdata + hindex[(k & 0200 ? 0137 : 0) + (k & 0177) - 040];
			w = w + half(gl[0]) - half(gl[0] >> 18);
			cap = k >= 0301 && k <= 0332;
			back = cap ? half(gl[0]) - half(gl[0] >> 18) + 1 : (half(gl[0]) - half(gl[0] >> 18))/2;
			if(back > 037) back = 037;
		}
	}
	wd[0] = w;
	return(n);
}
