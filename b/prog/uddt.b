/* DDT, in the garden: a debugger that is itself a program here.

	uddt prog [arguments]

The program is put into a core of its own and held there.  What it
types comes out here and what it reads is read here, as with the
shell; but this can look into it, change it, stop it and let it go,
with the calls any core has for the core at the other end of its
channel (PEEK, POKE, HOLD, FREE, STEP, STATE).

Keys act as they are typed.  $ is altmode: the escape key, alt with
the letter, or a dollar sign.

	loc/	open a location: its word is typed after it
	linefeed (control-J)  the next location; ^ the one before
	return	close it
		a number or a name typed before any of the three is
		put into the open location first
	loc=	what loc comes to
	loc$B	stop when it gets to loc; $B forgets all of these
	loc$G	start at loc; $G where the program begins
	$P	go on
	^N	one instruction (control-N, or $N)
	$Q	leave
	rubout	takes back a character

While the program runs the terminal is its own, with lines and echo;
an empty line stops it.  loc is octal numbers, names from prog.sym,
and . for where we last were, with + and - between them.

uddt asks its terminal for keys as they come by typing 021 at it, and
gives it back with 023 (run10 and raster/term both know these). */

NSYM 4000;
symv[4000]; symn[4000]; nsym;
pool[16000]; npool;
lb[80];			/* the line */
lp;			/* where we are in it */
ch;			/* the channel to the program */
entry;			/* where it begins */
dot; opn;		/* the location last looked at, and whether it is open */
bpa[8]; bpw[8]; nbp;
v[4]; pcv[1];
alive;
tb[400]; tin; tout;	/* what was typed while the program ran and has not been read */
teof;			/* the typing has come to an end */

/* a character of what is typed: what was put by first */
tgetc() {
	extrn tb, tin, tout;
	if(tout < tin) return(tb[tout++]);
	tin = tout = 0;
	return(getchar());
}

/* the word the program has at a: under one of our stops, its own */
real(a) {
	extrn ch, bpa, bpw, nbp;
	auto i;
	i = 0;
	while(i < nbp) {
		if(bpa[i] == a) return(bpw[i]);
		i++;
	}
	return(cexam(ch, a));
}

/* the next name or number from a file: 0 at its end */
word(s) {
	auto c, n;
	while((c = getchar()) == ' ' || c == '*n' || c == '*t') ;
	if(c <= 0) return(0);
	n = 0;
	while(c > ' ') {
		if(n < 30) lchar(s, n++, c);
		c = getchar();
	}
	lchar(s, n, '*e');
	return(1);
}

octal(s) {
	auto n, i, c;
	n = i = 0;
	while((c = char(s, i++)) >= '0' && c <= '7')
		n = (n << 3) + c - '0';
	return(n);
}

up(c) {
	return(c >= 'a' && c <= 'z' ? c - 'a' + 'A' : c);
}

alike(a, b) {
	auto i, c;
	i = 0;
	while(up(c = char(a, i)) == up(char(b, i))) {
		if(c == '*e') return(1);
		i++;
	}
	return(0);
}

same(a, b) {
	auto i, c;
	i = 0;
	while((c = char(a, i)) == char(b, i)) {
		if(c == '*e') return(1);
		i++;
	}
	return(0);
}

/* prog.sym: lines of kind, name, value */
symbols(prog) {
	extrn fin, symv, symn, nsym, pool, npool;
	auto f, i, c, s 10, t 10;
	i = 0;
	while((c = char(prog, i)) != '*e') lchar(s, i++, c);
	lchar(s, i++, '.'); lchar(s, i++, 's'); lchar(s, i++, 'y'); lchar(s, i++, 'm');
	lchar(s, i, '*e');
	if((f = open(s, 0)) < 0) return;
	fin = f;
	while(word(t)) {
		if(!word(pool + npool) || !word(t)) goto out;
		if(nsym < 4000 && npool < 15990) {
			symn[nsym] = pool + npool;
			symv[nsym++] = octal(t);
			i = 0;
			while(char(pool + npool, i) != '*e') i++;
			npool = npool + i/4 + 1;
		}
	}
out:
	fin = 0;
	close(f);
}

/* the program into the core, a word at a time through its loader;
   where it begins, or -1 */
load(name) {
	extrn fin, ch;
	auto f, c, a, w, e, v 3;
	if((f = open(name, 0)) < 0) return(-1);
	fin = f;
	e = -1;
	while((c = getchar()) > 0) {
		if(c == 'd') {
			a = bootnum();
			w = bootnum();
			v[0] = 0205200000000 | w>>18 & 0777777;	/* MOVSI 4, */
			v[1] = 0541200000000 | w & 0777777;	/* HRRI 4, */
			v[2] = 0202200000000 | a;		/* MOVEM 4, */
			if(writew(ch, v, 3) != 3) goto out;
		} else if(c == 'g') {
			e = bootnum();
			goto out;
		} else
			while(c != '*n' && c > 0) c = getchar();
	}
out:
	fin = 0;
	close(f);
	return(e);
}

/* a as a name and what is over, or a number */
paddr(a) {
	extrn symv, symn, nsym;
	auto i, best, bv;
	best = -1; bv = -1;
	i = 0;
	while(i < nsym) {
		if(symv[i] <= a && symv[i] > bv && symv[i] >= 020) {
			best = i;
			bv = symv[i];
		}
		i++;
	}
	if(best < 0 || a - bv > 0777) printf("%o", a);
	else if(a == bv) printf("%s", symn[best]);
	else printf("%s+%o", symn[best], a - bv);
}

/* the word at a, as two halves, and what its address may mean */
pword(a) {
	paddr(a);
	putchar('/');
	pval(a);
	putchar('*n');
}

pval(a) {
	extrn ch;
	auto w, r;
	w = real(a);
	printf("   %o,,%o", w>>18 & 0777777, w & 0777777);
	r = w & 0777777;
	if(r >= 0100 && (w>>18 & 0777777) != 0) {
		printf("   (");
		paddr(r);
		putchar(')');
	}
	printf("   ");
}

/* a name or a number from the line; the 1 in v[1] if there was one */
term() {
	extrn lb, lp, symv, symn, nsym, dot, v;
	auto c, n, i, alld, s 10;
	v[1] = 0;
	c = char(lb, lp);
	if(c == '.' && !isname(char(lb, lp + 1))) {
		lp++;
		v[1] = 1;
		return(dot);
	}
	if(!isname(c)) return(0);
	n = 0; alld = 1;
	while(isname(c = char(lb, lp))) {
		if(c < '0' || c > '7') alld = 0;
		if(n < 30) lchar(s, n++, c);
		lp++;
	}
	lchar(s, n, '*e');
	v[1] = 1;
	if(alld) return(octal(s));
	i = 0;
	while(i < nsym) {
		if(same(s, symn[i])) return(symv[i]);
		i++;
	}
	/* or a name that differs only in which letters are capitals */
	i = 0;
	while(i < nsym) {
		if(alike(s, symn[i])) return(symv[i]);
		i++;
	}
	printf("%s?*n", s);
	v[1] = -1;
	return(0);
}

isname(c) {
	return(c >= '0' && c <= '9' || c >= 'A' && c <= 'Z' || c >= 'a' && c <= 'z' || c == '.' || c == '%' || c == '_');
}

/* terms with + and - between; v[2] says whether there was anything */
expr() {
	extrn lb, lp, v;
	auto n, c, t;
	n = term();
	v[2] = v[1];
	if(v[1] <= 0) return(n);
	while((c = char(lb, lp)) == '+' || c == '-') {
		lp++;
		t = term();
		if(v[1] <= 0) { v[2] = -1; return(0); }
		n = c == '+' ? n + t : n - t;
	}
	return(n & 0777777777777);
}

/* where it is now, and the word there */
where() {
	extrn ch, dot, opn, pcv;
	cstate(ch, pcv);
	dot = pcv[0];
	paddr(dot);
	printf(">>");
	pval(dot);
	opn = 1;	/* it stays open, and on its line, as in DDT */
}

/* if it stands on one of our stops: the real instruction, once */
over() {
	extrn ch, bpa, bpw, nbp, pcv;
	auto i;
	cstate(ch, pcv);
	i = 0;
	while(i < nbp) {
		if(bpa[i] == pcv[0]) {
			cdepo(ch, bpa[i], bpw[i]);
			cstep(ch);
			cdepo(ch, bpa[i], 052000000000);
			return(1);
		}
		i++;
	}
	return(0);
}

/* let it go, and stand between it and the typing until it stops */
run() {
	run1();
	putchar(021);		/* keys as they come again */
}

run1() {
	extrn ch, v, pcv, alive, tb, tin, tout, teof;
	auto i, c, s, n;
	putchar(023);		/* the terminal is the program's */
	putchar('*n');
	cfree(ch);
	while(1) {
		v[0] = ch;
		v[1] = ch | (1 << 35);
		n = 2;
		if(tin < 390 && !teof) v[n++] = 0;
		i = wait(v, n);
		if(i == 0) {
			if(readw(ch, &c, 1) == 1) putchar(c);
			else {
				s = cstate(ch, pcv);
				if(s == 2) {
					printf("*n:gone*n");
					alive = 0;
					return;
				}
				if(s == 3) {
					putchar('*n');
					where();
					return;
				}
			}
		} else if(i == 1) {
			c = tout < tin || !teof ? tgetc() : 0;
			if(c <= 0) {
				finish(ch);
				teof = 0;
			} else
				writew(ch, &c, 1);
		} else {
			/* typed, and not asked for.  An empty line stops the
			   program; anything else is kept for whoever reads
			   next */
			c = getchar();
			if(c <= 0)
				teof = 1;
			else if(c == '*n' && tin == tout) {
				chold(ch);
				where();
				return;
			} else
				tb[tin++] = c;
		}
	}
}

/* one instruction; over one of our stops if it stands on it */
one() {
	extrn ch;
	putchar('*n');
	if(!over()) cstep(ch);
	where();
}

main() {
	extrn argv, lb, lp, ch, entry, dot, opn, bpa, bpw, nbp, v, alive;
	auto c, n, a, has;

	if(argv[0] < 2) {
		printf("uddt prog [arguments]*n");
		return;
	}
	symbols(argv[2]);
	shift(1);
	ch = spawn();
	if((entry = load(argv[2])) < 0) {
		printf("uddt: no %s*n", argv[2]);
		return;
	}
	chold(ch);
	cdepo(ch, 01000000, entry);
	alive = 1;
	dot = entry;
	putchar(021);
	n = 0;
	while(1) {
		c = tgetc();
		if(c <= 0) goto out;
		if(isname(c) || c == '+' || c == '-') {
			/* part of a location or a value */
			if(n < 300) lchar(lb, n++, c);
			putchar(c);
		} else if(c == 0177 || c == 010) {
			if(n > 0) {
				n--;
				printf("*b **b");
			}
		} else {
			/* a command: first what was typed before it */
			lchar(lb, n, '*e');
			n = 0;
			lp = 0;
			a = expr();
			has = v[2];
			if(c == 033 || c == '$') {
				putchar('$');
				if((c = tgetc()) <= 0) goto out;
				if(c >= 'a' && c <= 'z') c = c - 'a' + 'A';
				putchar(c);
				if(has < 0) ;
				else if(c == 'Q') goto out;
				else if(!alive) printf("  :gone*n");
				else if(c == 'G') {
					cdepo(ch, 01000000, has ? a : entry);
					run();
				} else if(c == 'P') {
					over();
					run();
				} else if(c == 'N')
					one();
				else if(c == 'B') {
					if(!has) {
						while(nbp > 0) {
							nbp--;
							cdepo(ch, bpa[nbp], bpw[nbp]);
						}
					} else if(nbp < 8) {
						/* a B function's name is a word that points
						   at its first instruction: stop there */
						if(cexam(ch, a) == a + 1) a++;
						bpa[nbp] = a;
						bpw[nbp++] = cexam(ch, a);
						cdepo(ch, a, 052000000000);
					} else
						printf("  eight is all");
					putchar('*n');
				} else
					printf("?*n");
			} else if(has < 0) ;
			else if(!alive) printf("  :gone*n");
			else if(c == 016)
				one();
			else if(c == '/') {
				putchar('/');
				dot = a & 0777777;
				opn = 1;
				pval(dot);
			} else if(c == '=') {
				printf("=%o,,%o   ", a>>18 & 0777777, a & 0777777);
			} else if(c == '*n' || c == '^' || c == 015) {
				if(has && opn) cdepo(ch, dot, a);
				putchar('*n');
				if(c == 015) opn = 0;
				else if(opn) {
					dot = (c == '^' ? dot - 1 : dot + 1) & 0777777;
					paddr(dot);
					putchar('/');
					pval(dot);
				}
			} else
				printf("?*n");
		}
	}
out:
	putchar(023);
	putchar('*n');
}
