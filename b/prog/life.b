/* Conway's life on a torus: a glider and an r-pentomino.
 *	life [generations]
 */

w 40;
h 20;
cur[800];
nxt[800];

main() {
	extrn argv, w, h, cur, nxt;
	auto gens, i, c, s, t;

	gens = 60;
	if(argv[0] > 1) {
		s = argv[2];
		gens = i = 0;
		while((c = char(s, i++)) != '*e')
			gens = gens*10 + c - '0';
	}

	set(1, 0); set(2, 1); set(0, 2); set(1, 2); set(2, 2);
	set(21, 9); set(22, 9); set(20, 10); set(21, 10); set(21, 11);

	i = gens;
	while(i--) {
		step();
		t = cur;
		cur = nxt;
		nxt = t;
	}
	show();
	printf("generation %d, %d alive*n", gens, alive());
}

set(x, y) {
	extrn cur, w;
	cur[y*w + x] = 1;
}

get(x, y) {
	extrn cur, w, h;
	return(cur[(y+h)%h*w + (x+w)%w]);
}

step() {
	extrn cur, nxt, w, h;
	auto x, y, n;

	y = 0;
	while(y < h) {
		x = 0;
		while(x < w) {
			n = get(x-1, y-1) + get(x, y-1) + get(x+1, y-1)
			  + get(x-1, y)                 + get(x+1, y)
			  + get(x-1, y+1) + get(x, y+1) + get(x+1, y+1);
			nxt[y*w + x] = n == 3 | n == 2 & cur[y*w + x];
			x++;
		}
		y++;
	}
}

alive() {
	extrn cur, w, h;
	auto i, n;

	n = i = 0;
	while(i < w*h)
		n =+ cur[i++];
	return(n);
}

show() {
	extrn cur, w, h;
	auto x, y;

	y = 0;
	while(y < h) {
		x = 0;
		while(x < w)
			putchar(cur[y*w + x++] ? 'o' : '.');
		putchar('*n');
		y++;
	}
}
