/* One core of the sieve: the first number that comes is a prime and
 * mine; what is not a multiple of it goes on to the next core, which
 * is made when there is something for it. */

main() {
	extrn fout;
	auto p, n, next;

	if(readw(0, &p, 1) != 1)
		exit(0);
	fout = 2;
	printf("%d ", p);
	next = -1;
	while(readw(0, &n, 1) == 1) {
		if(n % p == 0)
			goto skip;
		if(next < 0) {
			next = spawn();
			boot(next, "prog/sift");
		}
		writew(next, &n, 1);
	skip:	;
	}
	if(next >= 0)
		close(next);
	else
		printf("*n");
}
