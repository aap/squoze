/* A terminal in a raster, for programs that know nothing of rasters.

	term prog [arguments]

The program is started in a core of its own whose only channel comes
here: what it writes is drawn, and what is typed goes to it, a line
at a time, when it asks.  Control-D at the beginning of a line says
that the typing is over.  It sees its arguments as if it had been
started by itself. */

W 1024;
H 768;
fb[24576];	/* 32 words a line, 768 lines */
v[4];
tline[200];	/* the line being typed, and after it those not yet read */
nline; sent; typed;
cx; cy;

cursor() {
	extrn cx, cy;
	rbox(cx, cy + 11, 6, 2, 2);
}

/* the picture moves up a line: one BLT, and the last line cleared */
scroll() {
	extrn fb;
	auto p, e;
	xct(0251040000000 + fb + 32*(768 - 13) - 1, ((fb + 32*13) << 18) | fb);
	p = fb + 32*(768 - 13);
	e = fb + 32*768;
	while(p < e) *p++ = 0;
}

newline() {
	extrn cx, cy;
	cx = 6;
	if(cy + 26 > 768) scroll();
	else cy = cy + 13;
}

/* a character on the screen, from the program or from the keys */
show(c) {
	extrn cx, cy;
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
	if(cx + 6 > 1024) newline();
}

main() {
	extrn argv, fb, v, tline, nline, sent, typed, cx, cy;
	auto kbd, ch, c, n, live;

	if(argv[0] < 2) {
		printf("term prog [arguments]*n");
		return;
	}
	rasinit(fb, 1024, 768);
	kbd = open("KBD:", 0);
	shift(1);
	ch = spawn();
	if(boot(ch, argv[2]) < 0) {
		printf("term: no %s*n", argv[2]);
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
			if(c == 4) {
				/* control-D: what is typed of the line goes as it
				   is; at the beginning of one, it is the end, and
				   waits its turn behind the lines before it */
				if(nline == typed && nline < 199) tline[nline++] = 4;
				typed = nline;
			} else if(c == 010 || c == 0177) {
				if(nline > typed) { nline--; show(010); }
			} else if(c == '*n') {
				if(nline < 199) tline[nline++] = c;
				typed = nline;
				show(c);
			} else if(c >= 040 && nline < 198) {
				tline[nline++] = c;
				show(c);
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
