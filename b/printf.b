printf(fmt, x1,x2,x3,x4,x5,x6,x7,x8,x9) {
	extrn printn, char, putchar;
	auto adx, x, c, i, j;

	i = 0; /* fmt index */
	adx = &x1; /* argument pointer */
loop:
	while((c=char(fmt,i++)) != '%') {
		if(c == '*e')
			return;
		putchar(c);
	}
	x = *adx++;
	switch(c = char(fmt, i++)) {

	case 'd': /* decimal */
	case 'o': /* octal */
		printn(x, c=='o'?8:10);
		goto loop;

	case 'f': /* floating */
		printfl(x);
		goto loop;

	case 'c': /* char */
		putchar(x);
		goto loop;

	case 's': /* string */
		j = 0;
		while((c=char(x,j++)) != '*e')
			putchar(c);
		goto loop;
	}
	putchar('%');
	i--;
	adx--;
	goto loop;
}

/* A floating number with six places behind the point; a very large
 * or very small one with a power of ten behind it: 1.234567e-12 */
printfl(x) {
	extrn printn, putchar;
	auto e, i, n;

	if(x #< 0.) {
		putchar('-');
		x = #-x;
	}
	e = 0;
	if(x #!= 0. & (x #>= 1000000000. | x #< 0.0001)) {
		while(x #>= 10.) {
			x = x #/ 10.;
			e++;
		}
		while(x #< 1.) {
			x = x #* 10.;
			e--;
		}
	}
	x = x #+ 0.0000005;
	i = ##x;
	printn(i, 10);
	putchar('.');
	x = x #- #i;
	n = 6;
	while(n--) {
		x = x #* 10.;
		i = ##x;
		putchar('0' + i);
		x = x #- #i;
	}
	if(e) {
		putchar('e');
		printn(e, 10);
	}
}
