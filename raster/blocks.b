/* A picture in blocks: a word is 3 by 3 points, two colours in its
   left half and nine choices of two bits in its right, each one of
   the two colours or one of the two between them.  64 by 64 words
   make 192 by 192 points. */

fb[4096];

main() {
	extrn fb;
	auto x, y, a, b, pat;

	raster(fb, 192, 192, 3);
	y = 0;
	while(y < 64) {
		x = 0;
		while(x < 64) {
			a = ((x >> 3) << 6) | ((y >> 3) << 3);		/* red across, green down */
			b = 7 - (x >> 3) + (((x + y) >> 4) << 3);
			/* the nine points go from the one colour to the other */
			pat = (x + y) & 1 ? 0012123233 : 0332321210;
			fb[y*64 + x] = (a << 27) | (b << 18) | (pat & 0777777);
			x++;
		}
		y++;
	}
	while(1) msleep(1000);
}
