/* The sieve of Eratosthenes. */

sieve[1000];

main() {
	extrn sieve;
	auto i, j, n, col;

	n = col = 0;
	i = 2;
	while(i < 1000) {
		if(!sieve[i]) {
			n++;
			printf("%d", i);
			putchar(++col % 10 ? ' ' : '*n');
			j = i*i;
			while(j < 1000) {
				sieve[j] = 1;
				j =+ i;
			}
		}
		i++;
	}
	printf("*n%d primes below 1000*n", n);
}
