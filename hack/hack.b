/* The HACK of DDT, by itself.

DDT types an instruction's name, and takes one typed in, from a
single table of nine-bit bytes: a little tree in which a byte is a
letter to type, the end of a name, a jump to another place in the
table, or "now look at these bits of the number and take that many
steps along".  So MOV is spelled once, and E, N, M and S after it
once, and I, M and S after those once.  The table is written with
a macro called HACK; this program reads what stands between HACK's
brackets and does what DDT does with it, both ways.

	hack table		then lines: an octal number, or a name
	hack table all		every number from 0 to 777 with its name

In a table:
	ps^	look at s bits (1 to 4) of the number, p bits from its
		right end; skip that many of the things that follow
	letters	type them
	.	the name is done
	name/	go on at name:
	name:	a place
	;	the rest of the line is a remark
What is skipped is counted in dots, jumps and ^s: letters belong to
the next of those. */

tab[2000]; ntab;		/* the bytes */
labn[300]; laba[300]; nlab;	/* places: name and where */
pool[1500]; npool;
word[40];			/* what was typed */
out[60];			/* a name being made */
found;

look(s) {
	extrn labn, nlab;
	auto i, j, c;
	i = 0;
	while(i < nlab) {
		j = 0;
		while((c = char(s, j)) == char(labn[i], j)) {
			if(c == '*e') return(i);
			j++;
		}
		i++;
	}
	return(-1);
}

/* the place called s, made if it is new */
place(s) {
	extrn labn, laba, nlab, pool, npool;
	auto i, j, c;
	if((i = look(s)) >= 0) return(i);
	labn[nlab] = pool + npool;
	laba[nlab] = -1;
	j = 0;
	while((c = char(s, j)) != '*e') lchar(pool + npool, j++, c);
	lchar(pool + npool, j, '*e');
	npool = npool + j/4 + 1;
	return(nlab++);
}

/* read the table: a jump is kept as 10000 and the number of its
   place until all places are known */
rdtab(name) {
	extrn fin, tab, ntab, labn, laba, nlab;
	auto f, c, n, i, t 20;
	if((f = open(name, 0)) < 0) return(-1);
	fin = f;
	n = 0;
	while((c = getchar()) > 0) {
		if(c == ';') {
			while((c = getchar()) != '*n' && c > 0) ;
			c = ' ';
		}
		if(c == ':' || c == '/' || c == '^') {
			lchar(t, n, '*e');
			if(c == ':') laba[place(t)] = ntab;
			else if(c == '/') tab[ntab++] = 010000 + place(t);
			else tab[ntab++] = (char(t, 0) - '0')*4 + char(t, 1) - '0' - 1;
			n = 0;
		} else if(c == ' ' || c == '*n' || c == '*t' || c == 015) {
			i = 0;
			while(i < n) {
				c = char(t, i++);
				tab[ntab++] = c == '.' ? 040 : c - 040;
			}
			n = 0;
		} else if(n < 70)
			lchar(t, n++, c);
	}
	fin = 0;
	close(f);
	i = 0;
	while(i < ntab) {
		if(tab[i] >= 010000) {
			if(laba[tab[i] - 010000] < 0) {
				printf("no place %s*n", labn[tab[i] - 010000]);
				return(-1);
			}
			tab[i] = laba[tab[i] - 010000] + 073;
		}
		i++;
	}
	return(0);
}

/* Walk the table from pc with r things still to skip.  typing: the
   number is val and the name goes to out.  Not typing: the name is in
   word from pos on, mask says which bits of val are settled, and
   every number that spells it is reported. */
walk(pc, r, pos, mask, val, typing) {
	extrn tab, ntab, word, out, found;
	auto b, p, s, f, m;
	while(pc < ntab) {
		b = tab[pc++];
		if(b > 040 && b < 073) {
			/* a letter */
			if(r > 0) ;
			else if(typing) lchar(out, pos++, b + 040);
			else if(char(word, pos++) != b + 040) return;
		} else if(--r >= 0) ;	/* one more thing skipped */
		else if(b == 040) {
			if(typing) lchar(out, pos, '*e');
			else if(char(word, pos) == '*e') {
				printf("%o ", val);
				found++;
			}
			return;
		} else if(b >= 073)
			pc = b - 073;
		else {
			p = b >> 2;
			s = (b & 3) + 1;
			m = ((1 << s) - 1) << p;
			if(typing || (mask & m) == m)
				r = (val >> p) & ((1 << s) - 1);
			else {
				/* every value the bits may have that agrees with
				   what earlier looks have settled */
				f = 0;
				while(f < (1 << s)) {
					if((((f << p) ^ val) & mask & m) == 0)
						walk(pc, f, pos, mask | m, val & (-1 - m) | (f << p), 0);
					f++;
				}
				return;
			}
		}
	}
	if(typing) lchar(out, pos, '*e');
}

main() {
	extrn argv, word, out, ntab, found;
	auto c, n, v, isnum;

	if(argv[0] < 2 || rdtab(argv[2]) < 0) {
		printf("hack table [all]*n");
		exit(1);
	}
	if(argv[0] > 2) {
		printf("; %d bytes*n", ntab);
		v = 0;
		while(v < 01000) {
			lchar(out, 0, '*e');
			walk(0, 0, 0, -1, v, 1);
			if(char(out, 0) != '*e') printf("%o %s*n", v, out);
			v++;
		}
		return;
	}
	while(1) {
		n = 0; v = 0; isnum = 1;
		while((c = getchar()) != '*n') {
			if(c <= 0) return;
			if(c >= 'a' && c <= 'z') c = c - 'a' + 'A';
			if(c < '0' || c > '7') isnum = 0;
			v = (v << 3) + c - '0';
			if(n < 150) lchar(word, n++, c);
		}
		lchar(word, n, '*e');
		if(n == 0) ;
		else if(isnum) {
			lchar(out, 0, '*e');
			walk(0, 0, 0, -1, v, 1);
			printf("%s*n", out);
		} else {
			found = 0;
			walk(0, 0, 0, 0, 0, 0);
			if(!found) putchar('?');
			putchar('*n');
		}
	}
}
