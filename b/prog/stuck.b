/* Two cores, each waiting for the other to say something. */

main() {
	auto ch, n;

	ch = spawn();
	if(boot(ch, "prog/chanc") < 0) {
		printf("no prog/chanc*n");
		exit(1);
	}
	n = 2;
	writew(ch, &n, 1);	/* it adds up what it is sent */
	readw(ch, &n, 1);	/* and we wait for it to speak */
	printf("not reached*n");
}
