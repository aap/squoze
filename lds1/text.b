#include "lds1/lds1b.h"
/* Text for the line drawing display.

   A character is nine bits, four to a word: the ASCII ones as they
   are, and a Greek letter the Latin letter that Beta Code writes it
   with, plus 200.  So `a' is 141 and alpha 341.

   The letters are Hershey's (hfont.b), each its own width.  A line of
   text becomes pairs of points, the ends of strokes, for the display's
   LINAA to draw. */

/* the i'th character of the text at v, and putting one there */
get9(v, i) {
	return((v[i >> 2] >> (27 - 9*(i & 3))) & 0777);
}

put9(v, i, c) {
	auto s;
	s = 27 - 9*(i & 3);
	v[i >> 2] = v[i >> 2] & (-1 - (0777 << s)) | (c << s);
}

/* Which of the marks of hmarks.b a character is: 0 the final sigma,
   1 to 7 an accent or a breathing; -1 if it is none.  The marks are
   Beta Code's signs, plus 200 like the letters:
	)  smooth   (  rough   /  acute   \  grave   =  circumflex
	+  diaeresis   |  iota subscript
   and j is the sigma at the end of a word. */
markof(c) {
	if(c == 0352) return(0);
	if(c == 0257) return(1);
	if(c == 0334) return(2);
	if(c == 0275) return(3);
	if(c == 0251) return(4);
	if(c == 0250) return(5);
	if(c == 0253) return(6);
	if(c == 0374) return(7);
	return(-1);
}

/* a string as text; what stands between { and } is Greek, in Beta
   Code.  A sigma with no letter after it is made a final one.  How
   many characters. */
nine(v, s) {
	auto i, n, c, g, k;
	i = n = g = 0;
	while((c = char(s, i++)) != '*e') {
		if(c == '{') g = 0200;
		else if(c == '}') g = 0;
		else if(g == 0) put9(v, n++, c);
		else if(c == 's') {
			/* what comes next, past any marks */
			k = i;
			while((c = char(s, k)) == ')' || c == '(' || c == '/' || c == '\' || c == '=' || c == '+' || c == '|') k++;
			put9(v, n++, c >= 'A' && c <= 'Z' || c >= 'a' && c <= 'z' ? 0363 : 0352);
		} else if(c >= 'A' && c <= 'Z' || c >= 'a' && c <= 'z' || c == ')' || c == '(' || c == '/' || c == '\' || c == '=' || c == '+' || c == '|')
			put9(v, n++, c + 0200);
		else
			put9(v, n++, c);
	}
	return(n);
}

/* where a character's strokes are */
glyph(c) {
	extrn hindex, hdata, hmarki, hmarkd;
	auto g;
	if((g = markof(c)) >= 0) return(hmarkd + hmarki[g]);
	g = c & 0177;
	if(g < 040 || g > 0176) g = 040;
	return(hdata + hindex[(c & 0200 ? 0137 : 0) + g - 040]);
}

half(w) {
	w = w & 0777777;
	return(w & 0400000 ? w - 01000000 : w);
}

/* how wide n characters of the text at v are, in the letters' own units */
twidth(v, n) {
	auto i, w, g;
	i = w = 0;
	while(i < n) {
		g = glyph(get9(v, i++));
		w = w + half(g[0]) - half(g[0] >> 18);
	}
	return(w);
}

/* a point of a character: nine bits of x and of y */
co(p) {
	p = p & 0777;
	return(p & 0400 ? p - 01000 : p);
}

/* the strokes of the character at g, its own middle at x and its
   base at y; pairs of points go to d */
strokes(d, g, x, y, s) {
	auto k, m, j, p, q, px, have;
	m = g[1];
	have = 0;
	k = 0;
	while(k < m) {
		j = 0;
		while(j < 2) {
			p = j ? g[2 + k] & 0777777 : (g[2 + k] >> 18) & 0777777;
			if(p == 0400000) have = 0;
			else {
				q = xy(x + co(p >> 9)*s/4, y + co(p)*s/4);
				if(have) {
					*d++ = px;
					*d++ = q;
				}
				px = q;
				have = 1;
			}
			j++;
		}
		k++;
	}
	return(d);
}

/* The strokes of n characters of v, the middle of the line at x and
   its base at y, the letters' units taken s quarters of a point of
   the display each.  Pairs of points go to d; where d has got to.

   A mark goes over the middle of the letter before it; before a
   capital it stands at its upper left, as Greek is printed.  A
   breathing and an accent together stand side by side, and a
   circumflex goes above its breathing. */
tdraw(d, v, n, x, y, s) {
	extrn hmarki, hmarkd;
	auto i, c, g, k, nx, xc, cap;
	x = x - twidth(v, n)*s/8;
	xc = x; cap = 0;
	i = 0;
	while(i < n) {
		c = get9(v, i++);
		g = glyph(c);
		k = markof(c);
		if(k > 0) {
			nx = i < n ? markof(get9(v, i)) : -1;
			if(cap) y = y + 2*s/4;
			if((k == 4 || k == 5) && nx == 1) {
				d = strokes(d, hmarkd + hmarki[k + 4], xc, y, s);
				i++;
			} else if((k == 4 || k == 5) && nx == 2) {
				d = strokes(d, g, xc - 4*s/4, y, s);
				d = strokes(d, hmarkd + hmarki[2], xc + 4*s/4, y, s);
				i++;
			} else if((k == 4 || k == 5) && nx == 3) {
				d = strokes(d, g, xc, y, s);
				d = strokes(d, hmarkd + hmarki[3], xc, y + 5*s/4, s);
				i++;
			} else
				d = strokes(d, g, xc, y, s);
			if(cap) y = y - 2*s/4;
		} else {
			x = x - half(g[0] >> 18)*s/4;
			d = strokes(d, g, x, y, s);
			cap = c >= 0301 && c <= 0332;
			/* its middle; or, for a capital, its upper left */
			xc = cap ? x + (half(g[0] >> 18) - 1)*s/4 : x + (half(g[0] >> 18) + half(g[0]))*s/8;
			x = x + half(g[0])*s/4;
		}
	}
	return(d);
}
