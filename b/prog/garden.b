/* A zen garden: a few stones, and the sand raked around them.
 * The same garden as ../../garden.asm, stone for stone.
 *	garden [seed]
 */

seed;
nst;
sx[4];
sy[4];
sr[4];
rr[4];

main() {
	extrn argv, seed, nst, sx, sy, sr, rr;
	auto i, x, y, s, c;

	seed = time();
	if(argv[0] > 1) {
		s = argv[2];
		seed = i = 0;
		while((c = char(s, i++)) != '*e')
			seed = seed*10 + c - '0';
	}

	nst = rnd(3) + 2;
	i = 0;
	while(i < nst) {
		sx[i] = rnd(44) + 10;
		sy[i] = rnd(14) + 3;
		sr[i] = rnd(12) + 3;
		rr[i] = rnd(6) + 6;
		i++;
	}

	border();
	y = 0;
	while(y < 20) {
		putchar('|');
		x = 0;
		while(x < 64)
			putchar(cell(x++, y));
		putchar('|');
		putchar('*n');
		y++;
	}
	border();
	haiku(rnd(3));
}

/* what is at x,y?  rows are twice as tall as columns are wide */
cell(x, y) {
	extrn nst, sx, sy, sr, rr;
	auto i, dx, dy, d, best, bdx, bdy, bi, r;

	best = 0377777777777;
	i = 0;
	while(i < nst) {
		dx = x - sx[i];
		dy = 2*(y - sy[i]);
		d = dx*dx + dy*dy;
		if(d < best) {
			best = d;
			bdx = dx;
			bdy = dy;
			bi = i;
		}
		i++;
	}
	if(best <= sr[bi])
		return('@');
	r = isqrt(best);
	if(r > rr[bi])
		return(y&1 ? ' ' : '~');
	if(r % 3)
		return(' ');
	if(abs(bdx) < abs(bdy))
		return('-');
	return(bdx < 0 ? '(' : ')');
}

/* square root, by taking away the odd numbers */
isqrt(n) {
	auto r, odd;

	r = 0;
	odd = 1;
	while((n =- odd) >= 0) {
		r++;
		odd =+ 2;
	}
	return(r);
}

abs(x) return(x < 0 ? -x : x);

rnd(n) {
	extrn seed;

	seed = (seed*1103515245 + 12345) & 0377777777777;
	return((seed>>16) % n);
}

border() {
	auto i;

	putchar('+');
	i = 64;
	while(i--)
		putchar('-');
	putchar('+');
	putchar('*n');
}

haiku(n) {
	putchar('*n');
	switch(n) {
	case 0:
		printf("    thirty-six bit sand*n");
		printf("    rake moves a word at a time*n");
		printf("    carry into stone*n*n");
		return;
	case 1:
		printf("    accumulators*n");
		printf("    sixteen stones in a still pond*n");
		printf("    jump, and then return*n*n");
		return;
	}
	printf("    old core memory*n");
	printf("    each ring remembers the hand*n");
	printf("    that threaded the wire*n*n");
}
