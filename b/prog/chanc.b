/* The other side for prog/chan.b.  The first word says what to be:
 * 1 sends the numbers 1 to 5, 2 adds up what comes and says the sum,
 * 3 gives every character back as a capital. */

main() {
	extrn fout;
	auto role, n, sum;

	if(readw(0, &role, 1) != 1)
		exit(0);
	if(role == 1) {
		n = 1;
		while(n <= 5) {
			writew(1, &n, 1);
			n++;
		}
	} else if(role == 2) {
		sum = 0;
		while(readw(0, &n, 1) == 1)
			sum =+ n;
		fout = 2;
		printf("sum %d*n", sum);
	} else
		while((n = getchar()) > 0)
			putchar('a' <= n & n <= 'z' ? n - 040 : n);
}
