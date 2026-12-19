/* boot(ch, name): the program in the file goes to the core at the
 * other end of ch and is started there.
 *
 * A new core executes what comes down its channel, word by word.  So
 * a program is sent as the instructions that put it into memory,
 * three for every word, and a jump to its start at the end: the way a
 * paper tape was read in at MIT with nothing in the machine but a
 * loader of eight words.  The file is what as10 writes. */
boot(ch, name) {
	extrn fin;
	auto f, old, c, a, w, v 3, ok;

	if((f = open(name, 0)) < 0)
		return(-1);
	old = fin;
	fin = f;
	ok = -1;
	while((c = getchar()) > 0) {
		if(c == 'd') {
			a = bootnum();
			w = bootnum();
			v[0] = 0205200000000 | w>>18 & 0777777;	/* MOVSI 4, */
			v[1] = 0541200000000 | w & 0777777;	/* HRRI 4, */
			v[2] = 0202200000000 | a;		/* MOVEM 4, */
			if(writew(ch, v, 3) != 3)
				goto out;
		} else if(c == 'g') {
			v[0] = 0254000000000 | bootnum();	/* JRST */
			if(writew(ch, v, 1) == 1)
				ok = 0;
			goto out;
		} else
			while(c != '*n' & c > 0)
				c = getchar();
	}
out:
	fin = old;
	close(f);
	return(ok);
}

bootnum() {
	auto c, n;

	n = 0;
	while((c = getchar()) == ' ')
		;
	while('0' <= c & c <= '7') {
		n = n<<3 | c-'0';
		c = getchar();
	}
	return(n);
}
