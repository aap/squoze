/* Cores of fewer words than a moby.  A sifting core runs in 40000
   (octal) words as well as in all of them; and one of 1000 words ends
   at the first word it is given to put beyond them. */

main() {
	auto ch, n, v 3;

	ch = spawnw(040000);
	if(boot(ch, "prog/sift") < 0) {
		printf("no prog/sift*n");
		exit(1);
	}
	n = 2;
	while(n < 30) {
		writew(ch, &n, 1);
		n++;
	}
	close(ch);

	ch = spawnw(01000);
	v[0] = 0205200000000 | 0123456;		/* MOVSI 4,123456 */
	v[1] = 0202200000000 | 0777;		/* MOVEM 4,777: its last word */
	v[2] = 0202200000000 | 01000;		/* MOVEM 4,1000: not its */
	n = writew(ch, v, 3);
	printf("*nthe small core took %d words of 3", n);
	if(readw(ch, &n, 1) != 1)
		printf(" and is gone*n");
}
