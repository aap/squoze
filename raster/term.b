/* A terminal in a raster, for programs that know nothing of rasters.

	term [width height] prog [arguments]

The program is started in a core of its own whose only channel comes
here: what it writes is drawn, and what is typed goes to it, a line
at a time, when it asks.  Control-D at the beginning of a line says
that the typing is over.  It sees its arguments as if it had been
started by itself. */

W 1024;
H 768;
fb[24576];	/* enough for 1024 by 768, which it is if nothing is said */
wd; ht; wl;
v[4];
tline[200];	/* the line being typed, and after it those not yet read */
nline; sent; typed;
raw;		/* the program wants keys as they come, and not shown */
cx; cy;

num(s) {
	auto n, i, c;
	n = i = 0;
	while((c = char(s, i++)) >= '0' && c <= '9')
		n = n*10 + c - '0';
	return(n);
}

cursor() {
	extrn cx, cy;
	rbox(cx, cy + 11, 6, 2, 2);
}

/* the picture moves up a line: one BLT, and the last line cleared */
scroll() {
	extrn fb, ht, wl;
	auto p, e;
	xct(0251040000000 + fb + wl*(ht - 13) - 1, ((fb + wl*13) << 18) | fb);
	p = fb + wl*(ht - 13);
	e = fb + wl*ht;
	while(p < e) *p++ = 0;
}

newline() {
	extrn cx, cy, ht;
	cx = 6;
	if(cy + 26 > ht) scroll();
	else cy = cy + 13;
}

/* a character on the screen, from the program or from the keys */
show(c) {
	extrn cx, cy, wd, raw;
	/* 021 asks for keys as they come, 023 for lines again */
	if(c == 021) { raw = 1; return; }
	if(c == 023) { raw = 0; return; }
	if(c == '*n') newline();
	else if(c == 015) cx = 6;
	else if(c == 011) cx = cx + 48 - (cx - 6)%48;
	else if(c == 010) {
		if(cx >= 12) {
			cx = cx - 6;
			rbox(cx, cy, 6, 13, 0);
		}
	} else if(c >= 040 && c < 0177) {
		rchar(cx, cy, c, 1);
		cx = cx + 6;
	}
	if(cx + 6 > wd) newline();
}

main() {
	extrn argv, fb, v, tline, nline, sent, typed, cx, cy, wd, ht, wl, raw;
	auto kbd, ch, c, n, live, a;

	wd = 1024; ht = 768;
	a = 2;		/* where the program's name is */
	c = char(argv[2], 0);
	if(argv[0] >= 4 && c >= '0' && c <= '9') {
		wd = num(argv[2]);
		ht = num(argv[3]);
		a = 4;
	}
	if(argv[0] < a || wd < 64 || wd > 1024 || ht < 39 || ht > 768) {
		printf("term [width height] prog [arguments]*n   at most 1024 by 768*n");
		return;
	}
	wl = (wd + 31)/32;
	rasinit(fb, wd, ht);
	kbd = open("KBD:", 0);
	shift(a - 1);
	ch = spawn();
	if(boot(ch, argv[a]) < 0) {
		printf("term: no %s*n", argv[a]);
		return;
	}
	cx = 6; cy = 0;
	nline = sent = typed = 0;
	live = 1;
	cursor();
	while(1) {
		/* a key; what the program writes; and, when lines are typed
		   that it has not had, the moment it asks for more */
		v[0] = kbd;
		n = 1;
		if(live) {
			v[n++] = ch;
			if(sent < typed) v[n++] = ch | (1 << 35);
		}
		c = wait(v, n);
		cursor();
		if(c == 0) {
			if(readw(kbd, &c, 1) != 1) return;
			if(!live) return;		/* any key when it is over */
			if(c == 015 && !raw) c = '*n';	/* return ends a line */
			if(raw) {
				/* as it comes, to be read when asked for */
				if(nline < 199) tline[nline++] = c;
				typed = nline;
				c = -1;
			}
			if(c < 0) ;
			else if(c == 4) {
				/* control-D: what is typed of the line goes as it
				   is; at the beginning of one, it is the end, and
				   waits its turn behind the lines before it */
				if(nline == typed && nline < 199) tline[nline++] = 4;
				typed = nline;
			} else if(c == 010 || c == 0177) {
				if(nline > typed) {
					nline--;
					show(010);
					if(tline[nline] < 040) show(010);	/* it was shown as two */
				}
			} else if(c == '*n') {
				if(nline < 199) tline[nline++] = c;
				typed = nline;
				show(c);
			} else if(c >= 040 && nline < 198) {
				tline[nline++] = c;
				show(c);
			} else if(nline < 198) {
				/* a control character goes into the line like any
				   other, and is shown with an arrow's head */
				tline[nline++] = c;
				show('^');
				show(c + 0100);
			}
		} else if(c == 1) {
			if(readw(ch, &c, 1) != 1) {
				live = 0;
				close(ch);
			} else
				show(c);
		} else {
			if(tline[sent] == 4) {
				finish(ch);
				sent++;
			} else
				writew(ch, tline + sent++, 1);
			if(sent == typed) {
				/* all read: what is being typed moves to the front */
				n = 0;
				while(typed < nline) tline[n++] = tline[typed++];
				nline = n;
				sent = typed = 0;
			}
		}
		cursor();
	}
}
