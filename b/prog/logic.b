/* && and ||: 1 or 0, and the right side only if it is needed. */

n;

side(v) {
	extrn n;

	n++;
	return(v);
}

main() {
	extrn n;
	auto a, b, v 3, i;

	a = 0;
	while(a < 2) {
		b = 0;
		while(b < 2) {
			printf("%d%d: %d %d  ", a, b, a && b, a || b);
			b++;
		}
		a++;
	}
	printf("*n%d %d %d*n", 4 && 2, 0 || 6, 4 & 2);

	n = 0;
	a = side(0) && side(1);
	b = side(1) || side(1);
	printf("%d %d, %d calls*n", a, b, n);

	/* the usual reason to want them */
	v[0] = 3; v[1] = 5; v[2] = 0;
	i = 0;
	while(i < 3 && v[i] != 0)
		i++;
	printf("%d*n", i);
	if(i == 2 && v[0] == 3 || n > 100)
		printf("precedence: && before ||, both below == and >*n");
	printf("%d*n", 1 || 0 && 0);
	printf("%d*n", a = 2 && 3 ? 7 : 8);

	/* ^: one or the other and not both */
	printf("%o %o %o*n", 014 ^ 012, 0777 ^ 0707 ^ 07, (1 | 2) ^ (3 & 1));
	a = 0123456;
	n = 0654321;
	a = a ^ n; n = a ^ n; a = a ^ n;
	printf("%o %o*n", a, n);
	/* between | and &, as in C; and as an assignment */
	printf("%o %o*n", 1 | 2 ^ 3 & 1, 6 & 5 ^ 1 | 010);
	a =^ n; n =^ a; a =^ n;
	printf("%o %o*n", a, n);
}
