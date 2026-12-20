/* A shell.  A line is a program and its arguments: the program gets a
   core of its own, what it writes comes out here, and what is typed
   goes to it when it asks.  An empty line does nothing, exit leaves,
   and so does the end of the typing.

	@garden 7
	@b/prog/wc		then lines, then control-D */

ln[60];		/* the line, as a string */
name[60];	/* its first word */
v[4];

/* a line into ln; its length, or -1 at the end of the typing */
getline() {
	extrn ln;
	auto c, n;
	n = 0;
	while((c = getchar()) != '*n') {
		if(c <= 0) {
			if(n == 0) return(-1);
			goto out;
		}
		if(n < 250) lchar(ln, n++, c);
	}
out:
	lchar(ln, n, '*e');
	return(n);
}

/* run the program of the line, and stand between it and the typing */
run() {
	extrn ln, name, v;
	auto ch, c, i;

	args(ln);	/* before the core is made: it takes them with it */
	ch = spawn();
	if(ch < 0) {
		printf("no core*n");
		return;
	}
	if(boot(ch, name) < 0) {
		printf("%s?*n", name);
		close(ch);
		return;
	}
	v[0] = ch;
	v[1] = ch | (1 << 35);	/* and when it wants to read */
	while(1) {
		i = wait(v, 2);
		if(i == 0) {
			if(readw(ch, &c, 1) != 1) goto out;
			putchar(c);
		} else {
			c = getchar();
			if(c <= 0) finish(ch);
			else writew(ch, &c, 1);
		}
	}
out:
	close(ch);
}

main() {
	extrn ln, name;
	auto n, i, c;

	while(1) {
		putchar('@');
		if((n = getline()) < 0) {
			putchar('*n');
			return;
		}
		i = 0;
		while(char(ln, i) == ' ') i++;
		n = 0;
		while((c = char(ln, i++)) != ' ' && c != '*e') lchar(name, n++, c);
		lchar(name, n, '*e');
		if(n == 0) ;
		else if(n == 4 && char(name, 0) == 'e' && char(name, 1) == 'x' && char(name, 2) == 'i' && char(name, 3) == 't')
			return;
		else
			run();
	}
}
