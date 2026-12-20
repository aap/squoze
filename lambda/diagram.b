/* A lambda term as a picture, after John Tromp's lambda diagrams.

	diagram file.blc

   A lambda is a line across everything it binds.  A variable is a
   line down from the lambda that binds it.  An application joins the
   leftmost lines of its two parts with a line across, below them.
   The file is binary lambda calculus, as lambda/lambda reads it; any
   key ends it. */

fb[24576];	/* 1024 by 768 */
kind[4000]; ka[4000]; kb[4000]; kw[4000];	/* the term: 0 a variable, 1 a lambda, 2 an application */
nn;
ey[400];	/* the rows of the lambdas we are inside */
cw; ch;		/* points to a column and to a row */
dry;		/* only measuring */
bits;

/* the next 0 or 1 of the file, -1 at its end */
bit() {
	extrn bits;
	auto c;
	while((c = getchar()) > 0) {
		if(c == '0' || c == '1') {
			bits++;
			return(c - '0');
		}
	}
	return(-1);
}

/* 00 a lambda, 01 an application, ones and a 0 a variable */
parse() {
	extrn kind, ka, kb, kw, nn;
	auto n, b, i;
	n = nn++;
	if(n >= 4000) {
		printf("too big*n");
		exit(1);
	}
	b = bit();
	if(b < 0) {
		printf("not a term*n");
		exit(1);
	}
	if(b == 0) {
		if(bit() == 0) {
			kind[n] = 1;
			ka[n] = parse();
			kw[n] = kw[ka[n]];
		} else {
			kind[n] = 2;
			ka[n] = parse();
			kb[n] = parse();
			kw[n] = kw[ka[n]] + kw[kb[n]];
		}
	} else {
		i = 0;
		while(bit() == 1) i++;
		kind[n] = 0;
		ka[n] = i;
		kw[n] = 1;
	}
	return(n);
}

vline(x, y0, y1) {
	extrn cw, ch, dry;
	if(!dry) line(20 + x*cw + cw/2, 40 + y0*ch, 20 + x*cw + cw/2, 40 + y1*ch, 1);
}

/* draw n with its left edge at column x and its top at row y, inside
   d lambdas; the row its leftmost line has come down to */
draw(n, x, y, d) {
	extrn kind, ka, kb, kw, ey, cw, ch, dry;
	auto f, a, bf, ba, j;
	if(kind[n] == 0) {
		vline(x, ka[n] < d ? ey[d - 1 - ka[n]] : 0, y);
		return(y);
	}
	if(kind[n] == 1) {
		if(!dry) line(20 + x*cw, 40 + y*ch, 20 + (x + kw[n])*cw - 2, 40 + y*ch, 1);
		ey[d] = y;
		return(draw(ka[n], x, y + 1, d + 1));
	}
	f = ka[n]; a = kb[n];
	bf = draw(f, x, y, d);
	ba = draw(a, x + kw[f], y, d);
	j = (bf > ba ? bf : ba) + 1;
	vline(x, bf, j);
	vline(x + kw[f], ba, j);
	if(!dry) line(20 + x*cw + cw/2, 40 + j*ch, 20 + (x + kw[f])*cw + cw/2, 40 + j*ch, 1);
	return(j);
}

main() {
	extrn argv, fb, fin, cw, ch, dry, bits, kw, nn;
	auto f, root, h, kbd, c;

	if(argv[0] < 2 || (f = open(argv[2], 0)) < 0) {
		printf("diagram file.blc*n");
		exit(1);
	}
	fin = f;
	root = parse();
	cw = ch = 2;
	dry = 1;
	h = draw(root, 0, 0, 0) + 1;
	/* as large as fits, and not larger than is pleasant */
	cw = 980 / kw[root];
	ch = 700 / h;
	if(cw > ch*2) cw = ch*2;
	if(ch > cw) ch = cw;
	if(cw > 24) cw = 24;
	if(ch > 16) ch = 16;
	if(cw < 2) cw = 2;
	if(ch < 1) ch = 1;
	rasinit(fb, 1024, 768);
	rtext(20, 8, argv[2], 1);
	dry = 0;
	draw(root, 0, 0, 0);
	printf("%s: %d bits, %d wide, %d deep*n", argv[2], bits, kw[root], h);
	kbd = open("KBD:", 0);
	readw(kbd, &c, 1);
}
