/* Channels between cores: talking to one, waiting for the first of
 * two, and joining two to each other. */

child(role) {
	auto ch;

	ch = spawn();
	if(boot(ch, "prog/chanc") < 0) {
		printf("no prog/chanc*n");
		exit(1);
	}
	writew(ch, &role, 1);
	return(ch);
}

main() {
	extrn fin, fout;
	auto a, b, v 2, id 2, n, i, s, c, left;

	/* one that answers: a character there, a character back */
	a = child(3);
	s = "hello, cores*n";
	i = 0;
	while(c = char(s, i++)) {
		fout = a;
		putchar(c);
		fout = 1;
		fin = a;
		putchar(getchar());
	}
	fin = 0;
	close(a);

	/* two that send: take from whichever has something */
	v[0] = child(1);
	v[1] = child(1);
	id[0] = 'A';
	id[1] = 'B';
	left = 2;
	while(left > 0) {
		i = wait(v, left);
		if(readw(v[i], &n, 1) == 1)
			printf("%d from %c*n", n, id[i]);
		else {
			/* that one is done */
			close(v[i]);
			left--;
			v[i] = v[left];
			id[i] = id[left];
		}
	}

	/* one that sends and one that adds, joined: we are not needed */
	a = child(1);
	b = child(2);
	join(a, b);
}
