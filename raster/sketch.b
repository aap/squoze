/* A raster to draw on: a fan of lines to begin with, then the pointer
   draws while its button is down.  The other button clears. */

W 512;
H 512;
fb[8192];	/* 16 words a line, 512 lines */
m[3];

main() {
	extrn fb, m;
	auto i, x, y, down;

	rasinit(fb, 512, 512);
	i = 0;
	while(i <= 511) {
		line(0, 511, i, 0, 2);
		line(511, 511, 511 - i, 0, 2);
		i = i + 7;
	}
	down = 0;
	while(1) {
		mouse(m);
		if(m[2] & 4) rasclear();
		if(m[2] & 1) {
			if(down) line(x, y, m[0], m[1], 1);
			x = m[0]; y = m[1];
			down = 1;
		} else
			down = 0;
		msleep(10);
	}
}
