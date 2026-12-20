/* A glass teletype: what is typed is drawn into the raster, in the
   font of font.b.  The left button puts the cursor where the pointer
   is, the right one clears.

	type [width height]	1024 by 768 if nothing is said */

fb[64800];	/* enough for 1920 by 1080: 60 words a line */
v[2]; e[5];
wd; ht; cx; cy;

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

newline() {
	extrn ht, cx, cy;
	cx = 6;
	cy = cy + 13;
	if(cy + 13 > ht) {
		rasclear();
		cy = 4;
	}
}

main() {
	extrn argv, fb, v, e, wd, ht, cx, cy;
	auto kbd, ptr, c;

	wd = 1024; ht = 768;
	if(argv[0] > 2) {
		wd = num(argv[2]);
		ht = num(argv[3]);
	}
	if(wd < 64 || wd > 1920 || ht < 32 || ht > 1080) {
		printf("type: at most 1920 by 1080*n");
		return;
	}
	rasinit(fb, wd, ht);
	kbd = open("KBD:", 0);
	ptr = open("MOUSE:", 0);
	rtext(6, 4, "The keys are yours.", 1);
	cx = 6; cy = 4;
	newline();
	cursor();
	while(1) {
		/* a key or something from the pointer, whichever comes */
		v[0] = kbd; v[1] = ptr;
		c = wait(v, 2);
		cursor();
		if(c == 1) {
			/* the buttons, x and y */
			if(readw(ptr, e, 5) != 5) return;
			if(e[0] & 4) { rasclear(); cx = 6; cy = 4; }
			if(e[0] & 1) {
				cx = e[1]*64 + e[2]; cy = e[3]*64 + e[4];
				cx = cx - cx%6; cy = cy - cy%13;
			}
		} else {
			if(readw(kbd, &c, 1) != 1) return;
			if(c == '*n' || c == 015) newline();
			else if(c == 010) {
				if(cx >= 12) {
					cx = cx - 6;
					rbox(cx, cy, 6, 13, 0);
				}
			} else if(c >= 040 && c < 0177) {
				rchar(cx, cy, c, 1);
				cx = cx + 6;
				if(cx + 6 > wd) newline();
			}
		}
		cursor();
	}
}
