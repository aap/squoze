/* Square root, sine and cosine in B: the same methods as math.s,
 * to set the two side by side. */

bsqrt(x) {
	auto g, n;

	if(x #<= 0.)
		return(0.);
	/* a half, times two to half the exponent */
	g = (((x>>27) - 0201 >> 1) + 0201 << 27) | 0400000000;
	n = 5;
	while(n--)
		g = (g #+ x #/ g) #/ 2.;
	return(g);
}

bcos(x) {
	return(bsin(x #+ 1.57079633));
}

bsin(x) {
	auto neg, k, r, c;

	neg = 0;
	if(x #< 0.) {
		x = #-x;
		neg = 1;
	}
	k = ##(x #/ 3.14159265 #+ 0.5);
	if(k & 1)
		neg = !neg;
	x = x #- #k #* 3.14159265;
	r = x #* x;
	c = 1.60590438e-10;
	c = c #* r #+ -2.50521084e-8;
	c = c #* r #+ 2.75573192e-6;
	c = c #* r #+ -1.98412698e-4;
	c = c #* r #+ 8.33333333e-3;
	c = c #* r #+ -0.166666667;
	c = c #* r #+ 1.;
	x = x #* c;
	return(neg ? #-x : x);
}
