/* sqrt, sin and cos: the library's (math.s) against the ones in B
 * (mathb.b), and how far apart they are in the last place. */

main() {
	extrn argv;
	auto i, x, d, worst, n, which;

	/* math b 100000: only call one kind that often, to count instructions */
	if(argv[0] >= 3) {
		which = char(argv[2], 0);
		n = 0;
		i = 0;
		while(char(argv[3], i))
			n = n*10 + char(argv[3], i++) - '0';
		x = 0.1;
		while(n--) {
			if(which == 'a')
				d = sqrt(x) #+ sin(x) #+ cos(x);
			else if(which == 'b')
				d = bsqrt(x) #+ bsin(x) #+ bcos(x);
			x = x #+ 0.37;
		}
		return;
	}
	printf("     x      sqrt       sin       cos*n");
	i = 0;
	while(i <= 8) {
		x = #i #* 0.75;
		printf("%f  %f  %f  %f*n", x, sqrt(x), sin(x), cos(x));
		i++;
	}
	printf("%f %f %f*n", sqrt(2.), sin(-1.), cos(100.));
	printf("%f %f*n", sqrt(1.e30), sqrt(1.e-30));

	/* the two kinds side by side, in units of the last place */
	worst = 0;
	i = -2000;
	while(i <= 2000) {
		x = #i #* 0.0123;
		if((d = sin(x) - bsin(x)) < 0) d = -d;
		if(d > worst) worst = d;
		if((d = cos(x) - bcos(x)) < 0) d = -d;
		if(d > worst) worst = d;
		if(i > 0) {
			if((d = sqrt(x) - bsqrt(x)) < 0) d = -d;
			if(d > worst) worst = d;
		}
		i++;
	}
	printf("assembly and B differ by at most %d in the last place*n", worst);
}
