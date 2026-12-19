/* The sieve of Eratosthenes as a row of cores: this one sends the
 * numbers, and every prime gets a core (prog/sift) that keeps its
 * multiples from going further.  One word is one number. */

main() {
	auto ch, n;

	ch = spawn();
	if(boot(ch, "prog/sift") < 0) {
		printf("no prog/sift*n");
		exit(1);
	}
	n = 2;
	while(n < 100) {
		writew(ch, &n, 1);
		n++;
	}
	close(ch);
}
