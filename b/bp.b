#define LINSZ 500
#define NSYM 400
#define SBSIZE 12000
#define PUSHSZ 1000
#define NFILE 8

/* The B preprocessor: bp in out
 *
 * After the one in the C command of the Sixth Edition (cc.c, dmr).
 *
 *	#define name text	name is replaced by text from here on;
 *				the text is scanned again
 *	#include "file"
 *	#ifdef name   #ifndef name   #endif
 *
 * Comments go.  Strings and character constants are left alone.
 * A line is put out for every line read, so that the compiler's
 * line numbers stay right in the file itself.
 * As in C, only a file that begins with # is preprocessed at all;
 * that is for whoever runs this to see to.
 */

main() {
	extrn argv, fin, fout, line, flslvl, exfail;
	extrn defloc, incloc, eifloc, ifdloc, ifnloc;

	if(argv[0] < 3) {
		diag("Arg count");
		exit(1);
	}
	if((fin = open(argv[2], 0)) < 0) {
		diag("Can't find %s", argv[2]);
		exit(1);
	}
	if((fout = creat(argv[3], 0644)) < 0) {
		diag("Can't create %s", argv[3]);
		exit(1);
	}
	defloc = insym("define");
	incloc = insym("include");
	eifloc = insym("endif");
	ifdloc = insym("ifdef");
	ifnloc = insym("ifndef");

	while(getline()) {
		putline();
		putchar('*n');
	}
	putline();
	exit(exfail != 0);
}

putline() {
	extrn line, flslvl;
	auto i, c;

	if(line[0] == '#' | flslvl != 0)
		return;
	i = 0;
	while(c = line[i++])
		putchar(c);
}

/* Read a line into line, with the defined names in it replaced.
 * A control line is acted upon; it begins with # still and is
 * not put out.  Returns 0 at the end of the input.
 * state: 1 after #, 2 define, 3 include, 4 ifndef, 5 ifdef */
getline() {
	extrn line, lp, lineno, fsp, flslvl, trulvl, instr;
	extrn symname, symval, sbp;
	extrn defloc, incloc, eifloc, ifdloc, ifnloc;
	auto c, sc, state, np, namep, filnam;

	if(fsp == 0)
		lineno++;
	lp = 0;
	line[0] = 0;
	state = 0;
	if((c = getch()) == '#')
		state = 1;
loop:
	if(c == '*n' | c == 0) {
		sch(0);
		if(state > 1)
			diag("Control syntax");
		return(c);
	}
	if(alpha(c)) {
		namep = lp;
		sch(c);
		while(alnum(c = getch()))
			sch(c);
		sch(0);
		lp--;
		if(state > 3) {
			if(flslvl == 0 & state + (symname[lookup(namep, -1)] == 0) == 5)
				trulvl++;
			else
				flslvl++;
			goto out;
		}
		if(state != 2 | flslvl == 0) {
			unget(c);
			np = lookup(namep, state);
			c = getch();
		}
		if(state == 1) {
			if(np == defloc)
				state = 2;
			else if(np == incloc)
				state = 3;
			else if(np == ifnloc)
				state = 4;
			else if(np == ifdloc)
				state = 5;
			else if(np == eifloc) {
				if(flslvl)
					--flslvl;
				else if(trulvl)
					--trulvl;
				else
					diag("If-less endif");
				goto out;
			} else {
				diag("Undefined control");
				goto out;
			}
		} else if(state == 2) {
			if(flslvl)
				goto out;
			symval[np] = sbp;
			while(c != '*n' & c != 0) {
				savch(c);
				c = getch();
			}
			savch(0);
			return(1);
		}
		goto loop;
	}
	if(c == '*'' | c == '"') {
		sc = c;
		sch(sc);
		filnam = lp;
		instr = 1;
		while((c = getch()) != sc & c != '*n' & c != 0) {
			sch(c);
			if(c == '**')		/* B's escape */
				sch(getch());
		}
		instr = 0;
		if(flslvl)
			goto out;
		if(state == 3) {
			line[lp] = 0;
			while(c != '*n' & c != 0)
				c = getch();
			include(filnam);
			return(1);
		}
		if(c != sc)
			goto loop;
	}
	sch(c);
	c = getch();
	goto loop;

out:
	while(c != '*n' & c != 0)
		c = getch();
	return(c);
}

include(filnam) {
	extrn line, fin, fstack, fsp;
	auto name 40, i, f;

	i = 0;
	while(line[filnam+i] != 0 & i < 150) {
		lchar(name, i, line[filnam+i]);
		i++;
	}
	lchar(name, i, 0);
	if(fsp >= NFILE) {
		diag("Includes too deep");
		return;
	}
	if((f = open(name, 0)) < 0) {
		diag("Missing file %s", name);
		return;
	}
	fstack[fsp++] = fin;
	fin = f;
}

alpha(c) {
	return('a' <= c & c <= 'z' | 'A' <= c & c <= 'Z' | c == '_');
}

alnum(c) {
	return(alpha(c) | '0' <= c & c <= '9');
}

insym(s) {
	extrn line, symname, symval;
	auto i, c, np;

	i = 0;
	while((c = char(s, i)) != '*e')
		line[i++] = c;
	line[i] = 0;
	np = lookup(0, 1);
	symval[np] = symname[np];
	return(np);
}

diag(s, x) {
	extrn fout, lineno, exfail;
	auto f;

	f = fout;
	fout = 2;
	printf("%d: ", lineno);
	printf(s, x);
	putchar('*n');
	fout = f;
	exfail++;
}

/* a character into the line */
sch(c) {
	extrn line, lp;

	if(lp == LINSZ-2)
		diag("Line overflow");
	line[lp++] = c;
	if(lp > LINSZ-1)
		lp = LINSZ-1;
}

/* a character into the space for names and their texts */
savch(c) {
	extrn sbf, sbp;

	sbf[sbp++] = c;
	if(sbp < SBSIZE)
		return;
	diag("Too much defining");
	exit(1);
}

/* the next character, comments left out */
getch() {
	extrn instr, fsp, lineno;
	auto c;

loop:
	if((c = getc1()) != '/' | instr)
		return(c);
	if((c = getc1()) != '**') {
		unget(c);
		return('/');
	}
	c = getc1();
cloop:
	if(c == 0)
		return(0);
	if(c == '**') {
		if((c = getc1()) == '/')
			goto loop;
		goto cloop;
	}
	if(c == '*n') {
		putchar('*n');
		if(fsp == 0)
			lineno++;
	}
	c = getc1();
	goto cloop;
}

unget(c) {
	extrn pushbuf, pushp;

	if(pushp >= PUSHSZ) {
		diag("Excessive define looping");
		exit(1);
	}
	pushbuf[pushp++] = c;
}

getc1() {
	extrn pushbuf, pushp, depth, fin, fstack, fsp, lastc;
	auto c;

	if(pushp > 0)
		return(pushbuf[--pushp]);
	depth = 0;
	c = getchar();
	if(c == 0 & fsp > 0) {		/* the end of an included file */
		close(fin);
		fin = fstack[--fsp];
		if(lastc != '*n')
			return(lastc = '*n');
		return(getc1());
	}
	return(lastc = c);
}

/* Find the name at line[namep].  enterf > 0: enter it if it is new.
 * enterf == 0: if it is defined, put its text in its place. */
lookup(namep, enterf) {
	extrn line, symname, sbf, sbp;
	auto i, c, np, snp, sp, around;

	i = 0;
	np = namep;
	while(c = line[np++])
		i =+ c;
	sp = i % NSYM;
	around = 0;
	while(snp = symname[sp]) {
		np = namep;
		while(sbf[snp] == line[np]) {
			if(line[np] == 0) {
				if(!enterf)
					subst(namep, sp);
				return(sp);
			}
			snp++;
			np++;
		}
		if(++sp >= NSYM) {
			if(around++) {
				diag("Too many defines");
				exit(1);
			}
			sp = 0;
		}
	}
	if(enterf > 0) {
		symname[sp] = sbp;
		np = namep;
		while(c = line[np++])
			savch(c);
		savch(0);
	}
	return(sp);
}

/* The name is taken out of the line again and its text is pushed
 * back on the input, to be read in its place. */
subst(namep, sp) {
	extrn lp, depth, symname, symval, sbf;
	auto vp, n;

	lp = namep;
	if(depth++ > 100) {
		diag("Define recursion loop");
		return;
	}
	if((vp = symval[sp]) == 0)
		return;
	if(vp == symname[sp]) {		/* stands for itself */
		while(sbf[vp])
			sch(sbf[vp++]);
		return;
	}
	/* dmr puts a blank on either side.  Here only in front: B takes
	 * a name for a function only if the ( follows at once, and
	 * print(x) must stay a call when print is defined as printf. */
	n = vp;
	while(sbf[n])
		n++;
	while(n > vp)
		unget(sbf[--n]);
	unget(' ');
}

line[LINSZ];
lp;
lineno;
exfail;
instr;
trulvl;
flslvl;
depth;
lastc '*n';
defloc; incloc; eifloc; ifdloc; ifnloc;
symname[NSYM];
symval[NSYM];
sbf[SBSIZE];
sbp 1;
pushbuf[PUSHSZ];
pushp;
fstack[NFILE];
fsp;
