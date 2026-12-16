/* Floating point: constants, the operators, the two conversions. */

main() {
	auto x, y, i;

	printf("%o %o %o %o*n", 1.0, 0.5, 3., 0.1);
	printf("%o %o %o*n", 1.e3, 4.987e-2, -2.5);
	x = 1.5;
	y = x #* x #+ 0.25;		/* 2.5 */
	printf("%o %d*n", y, ##(y #* 100.));
	printf("%d %d %d*n", ##(#7 #/ 2.), ##(#-y), ###1000000);
	printf("%d%d%d %d%d%d*n", x #< y, x #> y, x #== 1.5, x #<= x, x #>= y, x #!= y);
	/* the square root of two, Newton's way */
	x = 1.;
	i = 0;
	while(i++ < 6)
		x = (x #+ 2. #/ x) #/ 2.;
	printf("%d*n", ##(x #* 1000000.));
	printf("%f %f %f %f*n", x, 3.14159265, -0.5, 0.);
	printf("%f %f %f*n", 6.02e23, 1.6e-19, #1000000 #/ 3.);
}
