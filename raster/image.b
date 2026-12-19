/* The core image, taken literally.  All of our memory is the picture:
   1024 by 1024 points, four to a word and 400 words to a line, a point
   three octal digits of red, green and blue.  So this program is the
   first lines of its own picture, and what it draws further down is
   memory like any other: look at it in DDT, deposit into it. */

/* the point x, y is the x&3'rd nine bits of the word at y*400+x/4 */
pset(x, y, c) {
	auto p, s;
	p = (y << 8) + (x >> 2);
	s = 27 - 9*(x & 3);
	*p = (*p & (-1 - (0777 << s))) | (c << s);
}

/* the Mandelbrot set in fixed point, 12 bits after the point */
main() {
	auto x, y, cr, ci, zr, zi, t, i;

	raster(0, 1024, 1024, 9);
	y = 0;
	while(y < 512) {
		x = 0;
		while(x < 768) {
			cr = (x - 544)*14;
			ci = (y - 256)*14;
			zr = zi = i = 0;
			while(i < 63 && zr*zr + zi*zi < 4*4096*4096) {
				t = (zr*zr - zi*zi)/4096 + cr;
				zi = 2*zr*zi/4096 + ci;
				zr = t;
				i++;
			}
			/* the count is two octal digits; spread them over three */
			pset(x + 128, y + 384, i == 63 ? 0 : ((i & 7) << 6) | ((i >> 3) << 3) | (7 - (i & 7)));
			x++;
		}
		y++;
	}
	while(1) msleep(1000);
}
