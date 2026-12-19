/* A raster of one bit a point in our own memory, shown by the system:
   32 points to a word from the left, each line beginning a word.
   The low four bits of a word are not points. */

rasv; rasw; rash; raswpl;

/* v must have ((w+31)/32)*h words */
rasinit(v, w, h) {
	extrn rasv, rasw, rash, raswpl;
	rasv = v; rasw = w; rash = h;
	raswpl = (w+31)/32;
	rasclear();
	raster(v, w, h, 1);
}

rasclear() {
	extrn rasv, rash, raswpl;
	auto p, e;
	p = rasv;
	e = p + raswpl*rash;
	while(p < e) *p++ = 0;
}

/* c: 1 on, 0 off, 2 the other way */
plot(x, y, c) {
	extrn rasv, rasw, rash, raswpl;
	auto p, b;
	if(x < 0 || x >= rasw || y < 0 || y >= rash) return;
	p = rasv + y*raswpl + (x >> 5);
	b = 1 << (35 - (x & 31));
	if(c == 1) *p = *p | b;
	else if(c == 0) *p = *p & (-1 - b);
	else *p = (*p | b) - (*p & b);
}

line(x0, y0, x1, y1, c) {
	auto dx, dy, sx, sy, e, e2;
	dx = x1 - x0; sx = 1;
	if(dx < 0) { dx = -dx; sx = -1; }
	dy = y1 - y0; sy = 1;
	if(dy < 0) { dy = -dy; sy = -1; }
	e = dx - dy;
	while(1) {
		plot(x0, y0, c);
		if(x0 == x1 && y0 == y1) return;
		e2 = e + e;
		if(e2 > -dy) { e = e - dy; x0 = x0 + sx; }
		if(e2 < dx) { e = e + dx; y0 = y0 + sy; }
	}
}

/* a box of points, for a cursor or to rub out */
rbox(x, y, w, h, c) {
	auto i, j;
	j = 0;
	while(j < h) {
		i = 0;
		while(i < w) plot(x + i++, y + j, c);
		j++;
	}
}
