/* The Mandelbrot set in fixed point, 12 bits after the point. */

main() {
	auto x, y, cr, ci, zr, zi, t, i;

	y = -12;
	while(y <= 12) {
		x = -39;
		while(x <= 23) {
			cr = x*200;
			ci = y*410;
			zr = zi = i = 0;
			while(i < 30 & zr*zr + zi*zi < 4*4096*4096) {
				t = (zr*zr - zi*zi)/4096 + cr;
				zi = 2*zr*zi/4096 + ci;
				zr = t;
				i++;
			}
			putchar(char(" .,:;-=+**#%@", i == 30 ? 11 : i/3));
			x++;
		}
		putchar('*n');
		y++;
	}
}
