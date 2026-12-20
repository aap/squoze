#define NSYM 4001
#define NLIT 6000
#define NNAME 12000
#define NPOOL 20
#define FW 0777777777777
#define RH 0777777
#define LH 0777777000000

/* as10: an assembler for the PDP-10
 *
 *	as10 prog file.s ...
 *
 * The files are assembled one after the other into one program.  If
 * nothing is left undefined, prog is something to run (the words in
 * octal text behind #!run10), and prog.sym has the labels for DDT.
 * There is no other linker.
 *
 * The language is the common ground of MACRO and MIDAS:
 *
 *	label:	op ac,@addr(index)	; comment
 *	sym==value			(or =)
 *	a,,b				two halves
 *	[word]				a literal; they go where LIT is, or at the end
 *	[word ? word ? word]		of several words, also on several lines
 *	. is the location, numbers are octal, decimal with a point: 10.
 *	1.5 and 6.02E23 are floating
 *	"A is a character, 'ABC is sixbit
 *	+ - then * / & !, left to right, <> to group
 *	LOC n   BLOCK n   EXP a,b,...   XWD a,b   IOWD n,a
 *	POINT size,addr,position   ASCII /text/   ASCIZ /text/   SIXBIT /text/
 *	DEC n,...   OCT n,...   RADIX n   TITLE name   LIT   END start
 *
 * An instruction is a symbol like any other, with the operation code
 * as its value, and a statement is a word built from fields: what
 * stands before the comma goes into the accumulator field, the rest
 * is added into the right half, (x) is added swapped, @ is bit 13.
 * So "sym==1000000000" makes an instruction of your own.
 *
 * Names are as long as you like, and small letters are not capitals.
 * A name that begins with % belongs to the file it is in.
 *
 * There are two passes over the files.  The first finds out where
 * everything is, the second writes the words: "d address word" lines
 * and "g start".
 *
 * It needs a word of 36 bits or more to run on.
 */

/* what a symbol is */
#define UNDEF 1
#define SYM 2
#define LABEL 3
#define IOINS 4
#define PSEUDO 5
#define VALOP 6
#define INS 7

main() {
	extrn argv, fin, fout, pass, loc, nerror, entry, ended;
	extrn lineno, peekc, lastc, nlit, npool, radix, curfile, havetok;
	auto f, name 60, i, c;

	if(argv[0] < 3) {
		curfile = 0;
		error("Arg count");
		exit(1);
	}
	setup();
	pass = 1;
	while(pass <= 2) {
		if(pass == 2) {
			if((fout = creat(argv[2], 0755)) < 0) {
				curfile = 0;
				error("Can't create %s", argv[2]);
				exit(1);
			}
			printf("#!/usr/bin/env run10*n");
		}
		loc = 0100;
		nlit = npool = 0;
		curfile = 1;
		while(curfile+2 <= argv[0]) {
			if((fin = open(argv[curfile+2], 0)) < 0) {
				lineno = 0;
				error("Can't find it");
				exit(1);
			}
			lineno = 1;
			peekc = havetok = ended = 0;
			lastc = 0;
			radix = 8;
			while(!ended)
				stmt();
			close(fin);
			curfile++;
		}
		curfile = 0;
		putlits();
		pass++;
	}
	if(entry >= 0)
		printf("g %o*n", entry);

	/* the labels go to prog.sym */
	i = 0;
	while((c = char(argv[2], i)) != '*e' & i < 230)
		lchar(name, i++, c);
	lchar(name, i++, '.');
	lchar(name, i++, 's');
	lchar(name, i++, 'y');
	lchar(name, i++, 'm');
	lchar(name, i, '*e');
	if((f = creat(name, 0644)) < 0)
		error("Can't create %s", name);
	else {
		fout = f;
		putsyms();
	}
	exit(nerror != 0);
}

error(s, x) {
	extrn fout, lineno, nerror, argv, curfile;
	auto f;

	f = fout;
	fout = 2;
	if(curfile)
		printf("%s:%d: ", argv[curfile+2], lineno);
	printf(s, x);
	putchar('*n');
	fout = f;
	nerror++;
}

/* an error about a symbol */
serror(s, i) {
	extrn names, symnam;

	error(s, names + symnam[i]);
}

/*
 * characters
 */

rch() {
	extrn peekc, lineno, lastc;
	auto c;

	if(c = peekc) {
		peekc = 0;
		return(c);
	}
	if(lastc == '*n')
		lineno++;
	c = getchar();
	if(c == 0)
		c = 4;		/* the end of the file */
	return(lastc = c);
}

/* the next character that is not a blank; it is not taken */
peek() {
	extrn peekc;
	auto c;

	while((c = rch()) == ' ' | c == '*t')
		;
	return(peekc = c);
}

letter(c) {
	return('A' <= c & c <= 'Z' | 'a' <= c & c <= 'z' | c == '.' | c == '%' | c == '$' | c == '_');
}

symch(c) {
	return(letter(c) | '0' <= c & c <= '9');
}

eos(c) {
	return(c == '*n' | c == ';' | c == 4);
}

skipline() {
	auto c;

	while((c = rch()) != '*n' & c != 4)
		;
	if(c == 4)
		unrch(c);
}

unrch(c) {
	extrn peekc;

	peekc = c;
}

/*
 * symbols.  A symbol is known by its place in the table; the names
 * are kept as strings, one behind the other, in names.
 */

/* Read a symbol or a number: sets tokval (the symbol's place, or the
 * number), returns 1 for a symbol, 2 for a number, 3 for the . that
 * is the location, 0 if there is nothing.  What was read too early
 * (havetok) is given again. */
token() {
	extrn tokval, radix, havetok, tokstr;
	auto c, n, num, dig, d10;

	if(c = havetok) {
		havetok = 0;
		return(c);
	}
	c = peek();
	if(!symch(c))
		return(0);
	n = num = d10 = 0;
	dig = 1;
	while(symch(c = rch())) {
		if(n < 60)
			lchar(tokstr, n++, c);
		if('0' <= c & c <= '9') {
			num = num*radix + c-'0';
			d10 = d10*10 + c-'0';
		} else if(c == '.' & dig & n > 1) {
			c = peekraw();
			if('0' <= c & c <= '9') {
				tokval = fcon(d10);	/* 1.5 is floating */
				return(2);
			}
			if(!symch(c)) {
				tokval = d10;		/* 10. is decimal */
				return(2);
			}
			dig = 0;
		} else
			dig = 0;
	}
	unrch(c);
	if(dig) {
		tokval = num;
		return(2);
	}
	lchar(tokstr, n, '*e');
	if(n == 1 & char(tokstr, 0) == '.')
		return(3);
	tokval = intern(tokstr);
	return(1);
}

/* A floating number: m stood in front of the point; the digits behind
 * it, and E with an exponent, are still to be read.  m times ten to
 * the e is made m times two to the x, with m kept at about 31 bits,
 * and then cut to the 27 bits of the fraction. */
fcon(m) {
	auto c, e, x, n, neg;

	e = 0;
	while('0' <= (c = rch()) & c <= '9') {
		if(m < 3000000000) {
			m = m*10 + c-'0';
			e--;
		}
	}
	if(c == 'E' | c == 'e') {
		n = neg = 0;
		c = rch();
		if(c == '-') {
			neg = 1;
			c = rch();
		} else if(c == '+')
			c = rch();
		while('0' <= c & c <= '9') {
			n = n*10 + c-'0';
			c = rch();
		}
		e =+ neg ? -n : n;
	}
	unrch(c);
	if(m == 0)
		return(0);
	x = 0;
	while(e > 0) {
		while(m >= 020000000000) {
			m =>> 1;
			x++;
		}
		m = m*10;
		e--;
	}
	while(e < 0) {
		while(m < 020000000000) {
			m =<< 1;
			x--;
		}
		m = m/10;
		e++;
	}
	while(m < 0400000000) {
		m =<< 1;
		x--;
	}
	while(m >= 02000000000) {
		m =>> 1;
		x++;
	}
	if(m >= 01000000000) {
		m = m+1 >> 1;
		x++;
	}
	if(m >= 01000000000) {
		m =>> 1;
		x++;
	}
	x =+ 27 + 128;
	if(x < 0 | x > 255) {
		error("Floating number out of range");
		return(0);
	}
	return(x<<27 | m);
}

peekraw() {
	extrn peekc;

	return(peekc = rch());
}

/* The place of a name in the table; it is put there if it is new.
 * A name with % in front is a different one in every file. */
intern(s) {
	extrn names, namep, symnam, symfil, symtyp, nsym, curfile;
	auto i, h, n, c, f, t;

	h = n = 0;
	while((c = char(s, n)) != '*e') {
		h = (h*31 + c) & 07777777;
		n++;
	}
	f = char(s, 0) == '%' ? curfile : 0;
	i = (h + f*7) % NSYM;
	while(t = symnam[i]) {
		if(symfil[i] == f) {
			t = names + t;
			n = 0;
			while((c = char(s, n)) == char(t, n)) {
				if(c == '*e')
					return(i);
				n++;
			}
		}
		if(++i >= NSYM)
			i = 0;
	}
	n = 0;
	while(char(s, n) != '*e')
		n++;
	if(++nsym >= NSYM-1 | namep + n/4 + 2 >= NNAME) {
		error("Too many symbols");
		exit(1);
	}
	symnam[i] = namep;
	symfil[i] = f;
	symtyp[i] = UNDEF;
	t = names + namep;
	n = 0;
	while((c = char(s, n)) != '*e')
		lchar(t, n++, c);
	lchar(t, n, '*e');
	namep =+ n/4 + 1;	/* four characters to a word at least */
	return(i);
}

define(i, val, type) {
	extrn symval, symtyp, pass;

	if(pass == 1) {
		if(symtyp[i] == LABEL | symtyp[i] == SYM & type == LABEL)
			serror("%s defined twice", i);
	} else if(type == LABEL & symval[i] != val)
		serror("%s moved between the passes", i);
	symval[i] = val;
	symtyp[i] = type;
}

/*
 * values
 */

/* number, symbol, . , [literal], <word>, "A, 'ABC, -atom
 * atype is what kind of symbol it was, 0 otherwise */
atom() {
	extrn tokval, loc, pass, atype, symval, symtyp, radix;
	extrn havetok;
	auto c, t, i, w, n;

	atype = 0;
	if(havetok)
		goto sym;
	c = peek();
	if(c == '-') {
		rch();
		w = -atom();
		atype = 0;
		return(w & FW);
	}
	if(c == '[') {
		rch();
		return(literal());
	}
	if(c == '<') {
		rch();
		w = word();
		if(peek() != '>')
			error("> expected");
		else
			rch();
		atype = 0;
		return(w);
	}
	if(c == '"') {
		rch();
		w = rch();
		if(peekraw() == '"')
			rch();
		return(w);
	}
	if(c == '*'') {
		rch();
		w = n = 0;
		while(symch(c = rch()) | c == ' ') {
			if('a' <= c & c <= 'z')
				c =- 040;
			if(n++ < 6)
				w = w<<6 | c-040;
		}
		if(c != '*'')
			unrch(c);
		return(w);
	}
	if(c == '^') {		/* ^D10 ^O12: one number in another radix */
		rch();
		c = rch();
		n = radix;
		radix = c == 'D' | c == 'd' ? 10 : c == 'B' | c == 'b' ? 2 : 8;
		w = atom();
		radix = n;
		return(w);
	}
sym:
	t = token();
	if(t == 2)
		return(tokval);
	if(t == 0) {
		error("Something is missing");
		return(0);
	}
	if(t == 3)		/* . */
		return(loc);
	i = tokval;
	atype = symtyp[i];
	if(atype == UNDEF) {
		if(pass == 2)
			serror("%s undefined", i);
		return(0);
	}
	return(symval[i]);
}

term() {
	extrn atype;
	auto w, c, d;

	w = atom();
	while((c = peek()) == '**' | c == '/' | c == '&' | c == '!') {
		rch();
		d = atom();
		if(c == '**')
			w = w*d;
		else if(c == '/')
			w = d ? w/d : 0;
		else if(c == '&')
			w = w&d;
		else
			w = w|d;
		w =& FW;
		atype = 0;
	}
	return(w);
}

expr() {
	extrn atype;
	auto w, c, d;

	w = term();
	while((c = peek()) == '+' | c == '-') {
		rch();
		d = term();
		w = (c == '+' ? w+d : w-d) & FW;
		atype = 0;
	}
	return(w);
}

/* XWD and its like give a word and can stand where a word can */
valop(n) {
	extrn radix;
	auto a, b, c, r, w;

	if(n == 1 | n == 2) {		/* XWD a,b   IOWD n,a */
		a = expr();
		comma();
		b = expr();
		if(n == 2) {
			a = -a;
			b = b-1;
		}
		return((a & RH)<<18 | b & RH);
	}
	/* POINT size,address,position: the numbers are decimal */
	r = radix;
	radix = 10;
	a = expr();
	radix = r;
	comma();
	w = address(0);
	b = -1;
	if(peek() == ',') {
		rch();
		radix = 10;
		b = expr();
		radix = r;
	}
	return(((35-b) & 077)<<30 | (a & 077)<<24 | w);
}

comma() {
	if(peek() != ',')
		error("Comma expected");
	else
		rch();
}

/* @addr(index) added into w: the address into the right half */
address(w) {
	auto c, e;

	if((c = peek()) == '@') {
		rch();
		w =| 020000000;
		c = peek();
	}
	if(c != '(' & !eos(c) & c != ']' & c != '>' & c != ',' & c != ')') {
		e = expr();
		w = w & LH | w+e & RH;
	}
	if(peek() == '(') {
		rch();
		e = word();		/* a whole word: (MOVSI 4,) */
		if(peek() != ')')
			error(") expected");
		else
			rch();
		w = w + ((e & RH)<<18 | e>>18 & RH) & FW;
	}
	return(w);
}

/* A word from its fields. */
word() {
	extrn atype, tokval, symval, symtyp, havetok;
	auto w, c, e, io, i;

	/* XWD, IOWD and POINT are looked for here */
	if(!havetok) {
		c = peek();
		if('A' <= c & c <= 'Z' | 'a' <= c & c <= 'z' | c == '_' | c == '%' | c == '$')
			havetok = token() == 1;
	}
	if(havetok == 1) {
		i = tokval;
		if(symtyp[i] == VALOP) {
			havetok = 0;
			return(valop(symval[i]));
		}
		if(symtyp[i] == PSEUDO & symval[i] == 10) {
			havetok = 0;
			return(sixword());	/* SIXBIT /NAME/ as one word */
		}
	}
	w = expr();
	io = atype == IOINS;
	c = peek();
	if(c == ',') {
		rch();
		if(peekraw() == ',') {		/* a,,b */
			rch();
			e = expr();
			return((w & RH)<<18 | e & RH);
		}
		unrch(',');
		return(w);
	}
	if(eos(c) | c == ']' | c == '>' | c == ')')
		return(w);
	/* the fields of an instruction */
	e = address(0);
	if(peek() == ',') {
		rch();
		if(peekraw() == ',') {
			error(",, in an instruction");
			return(w);
		}
		/* that was the accumulator, or the device */
		if(io)
			w = w + ((e & 0774)<<24) & FW;
		else
			w = w + ((e & 017)<<23) & FW;
		return(address(w));
	}
	return(w + (e & LH) & LH | w+e & RH);
}

/*
 * literals: [word].  The same ones are met in the same order in
 * both passes, so the first pass counts them and the second knows
 * where each will be.
 */
literal() {
	extrn nlit, litval, litbase, npool, pass, atype;
	extrn havetok, tokval, symtyp, symval, capture, capn, capv;
	auto n, c, k, i, v 30;

	/* one word or several, with ? or new lines between them; a
	 * literal inside takes its own place before this one does */
	k = 0;
more:
	c = peek();
	if(c == '?' | c == '*n') {
		rch();
		goto more;
	}
	if(c == ';') {
		skipline();
		goto more;
	}
	if(c == 4) {
		error("] expected");
		return(0);
	}
	if(c != ']') {
		if(k >= 30) {
			error("Too many words in a literal");
			exit(1);
		}
		/* text makes as many words as it needs */
		if(letter(c))
			havetok = token();
		if(havetok == 1 & symtyp[tokval] == PSEUDO & (symval[tokval] == 6 | symval[tokval] == 7)) {
			havetok = 0;
			capn = 0;
			capture = 1;
			text(7, 5, symval[tokval] == 7);
			capture = 0;
			i = 0;
			while(i < capn & k < 30)
				v[k++] = capv[i++];
		} else
			v[k++] = word();
		c = peek();
		if(c == '?' | c == '*n' | c == ';' | c == ']')
			goto more;
		error("] expected");
		return(0);
	}
	rch();
	n = nlit;
	if((nlit =+ k) >= NLIT) {
		error("Too many literals");
		exit(1);
	}
	i = 0;
	while(i < k) {
		litval[n+i] = v[i];
		i++;
	}
	atype = 0;
	return(litbase[npool] + n - litfirst(npool));
}

litfirst(p) {
	extrn litstart;

	return(litstart[p]);
}

/* the literals since the last time go here */
putlits() {
	extrn nlit, litval, litbase, litstart, npool, pass, loc;
	auto i;

	if(pass == 1)
		litbase[npool] = loc;
	else if(litbase[npool] != loc)
		error("The literals moved between the passes");
	i = litstart[npool];
	while(i < nlit)
		putword(litval[i++]);
	if(++npool >= NPOOL) {
		error("LIT too often");
		exit(1);
	}
	if(pass == 1)
		litstart[npool] = nlit;
}

putword(w) {
	extrn pass, loc;

	if(pass == 2) {
		printf("d %o ", loc);
		putoct(w);
		putchar('*n');
	}
	loc = loc+1 & RH;
}

/* 36 bits in octal; the word may be negative to the machine we run on */
putoct(w) {
	auto i, d, z;

	z = 1;
	i = 33;
	while(i >= 0) {
		d = w>>i & 7;
		if(d != 0 | i == 0)
			z = 0;
		if(!z)
			putchar('0'+d);
		i =- 3;
	}
}

/*
 * statements
 */
stmt() {
	extrn tokval, loc, symtyp, symval, ended, havetok;
	auto c, i, name;

loop:
	c = peek();
	if(c == 4) {
		ended = 1;
		return;
	}
	if(c == ';') {
		skipline();
		return;
	}
	if(c == '*n') {
		rch();
		return;
	}
	if(letter(c)) {
		if((i = token()) != 1) {
			if(i == 3) {		/* a word that begins with the location */
				havetok = 3;
				goto data;
			}
			error("Number where a statement begins");
			goto end;
		}
		name = tokval;
		c = peek();
		if(c == ':') {
			rch();
			define(name, loc, LABEL);
			goto loop;
		}
		if(c == '=') {
			rch();
			if(peekraw() == '=')
				rch();
			define(name, word(), SYM);
			goto end;
		}
		if(symtyp[name] == PSEUDO) {
			pseudo(symval[name]);
			if(ended)
				return;
			goto end;
		}
		tokval = name;
		havetok = 1;
	}
data:
	putword(word());
end:
	c = peek();
	if(!eos(c))
		error("Something is left over");
	skipline();
}

pseudo(n) {
	extrn loc, radix, entry, ended, pass;
	auto c, r, w;

	switch(n) {
	case 1:		/* TITLE */
		skipline();
		unrch('*n');
		return;
	case 2:		/* END: of this file */
		if(!eos(peek()))
			entry = expr() & RH;
		ended = 1;
		return;
	case 3:		/* LOC */
		loc = expr() & RH;
		return;
	case 4:		/* BLOCK */
		loc = loc + expr() & RH;
		return;
	case 5:		/* EXP */
	case 8:		/* DEC */
	case 9:		/* OCT */
		r = radix;
		if(n == 8)
			radix = 10;
		if(n == 9)
			radix = 8;
	more:
		putword(expr());
		if(peek() == ',') {
			rch();
			goto more;
		}
		radix = r;
		return;
	case 6:		/* ASCII */
	case 7:		/* ASCIZ */
		text(7, 5, n == 7);
		return;
	case 10:	/* SIXBIT */
		text(6, 6, 0);
		return;
	case 11:	/* RADIX */
		r = radix;
		radix = 10;
		w = expr();
		radix = w < 2 | w > 10 ? r : w;
		return;
	case 12:	/* LIT */
		putlits();
		return;
	}
}

/* text between two of the same character, n bits each, m in a word */
text(n, m, z) {
	auto d, c, w, k;

	peek();
	d = rch();
	w = k = 0;
	while((c = rch()) != d) {
		if(c == 4) {
			error("The text does not end");
			unrch(c);
			return;
		}
		if(n == 6) {
			if('a' <= c & c <= 'z')
				c =- 040;
			c = c-040 & 077;
		}
		w = w<<n | c;
		if(++k == m) {
			textword(n == 7 ? w<<1 : w);
			w = k = 0;
		}
	}
	if(k > 0 | z) {
		while(k++ < m)
			w = w<<n;
		textword(n == 7 ? w<<1 : w);
	}
}

/* a word of text: into the program, or into the literal being read */
textword(w) {
	extrn capture, capn, capv;

	if(capture) {
		if(capn < 30)
			capv[capn++] = w & FW;
	} else
		putword(w);
}

/* six characters of sixbit between two of the same character */
sixword() {
	auto d, c, w, k;

	peek();
	d = rch();
	w = k = 0;
	while((c = rch()) != d & c != '*n' & c != 4) {
		if('a' <= c & c <= 'z')
			c =- 040;
		if(k++ < 6)
			w = w<<6 | c-040 & 077;
	}
	while(k++ < 6)
		w = w<<6;
	return(w);
}

/* The labels, for DDT.  Not the ones that belong to one file, and
 * what B calls _name is name to DDT, where _ is a command. */
putsyms() {
	extrn names, symnam, symval, symtyp, symfil;
	auto i, s;

	i = 0;
	while(i < NSYM) {
		if(symtyp[i] == LABEL & symfil[i] == 0) {
			s = names + symnam[i];
			printf(" 10 ");
			skipus(s);
			printf(" %o*n", symval[i] & RH);
		}
		i++;
	}
}

skipus(s) {
	auto i, c;

	i = char(s, 0) == '_';
	while((c = char(s, i++)) != '*e')
		putchar(c);
}

/*
 * The instructions.  Most of the names are made, as the machine's
 * designers made them, of a stem and an ending.
 */
ins(a, b, op) {
	auto s 4, i, j, c;

	i = j = 0;
	while((c = char(a, j++)) != '*e')
		lchar(s, i++, c);
	j = 0;
	while((c = char(b, j++)) != '*e')
		lchar(s, i++, c);
	lchar(s, i, '*e');
	define(intern(s), op<<27, INS);
}

/* the n-th word of a string of words */
nth(str, n, out) {
	auto i, j, c;

	i = 0;
	while(n-- > 0) {
		while(char(str, i++) != ' ')
			;
	}
	j = 0;
	while((c = char(str, i++)) != ' ' & c != '*e')
		lchar(out, j++, c);
	lchar(out, j, '*e');
	return(out);
}

/* stem with each of four endings */
ins4(a, op, e1, e2, e3, e4) {
	ins(a, e1, op);
	ins(a, e2, op+1);
	ins(a, e3, op+2);
	ins(a, e4, op+3);
}

/* stem with the eight conditions */
ins8(a, op) {
	ins4(a, op, "", "L", "E", "LE");
	ins4(a, op+4, "A", "GE", "N", "G");
}

setup() {
	extrn pass, entry;
	auto i, j, k, s 4;

	pass = 0;
	entry = -1;

	ins4("", 0130, "UFA", "DFN", "FSC", "IBP");
	ins4("", 0134, "ILDB", "LDB", "IDPB", "DPB");
	i = 0;
	while(i < 4) {
		nth("FAD FSB FMP FDV", i, s);
		ins4(s, 0140 + i*010, "", "L", "M", "B");
		ins4(s, 0144 + i*010, "R", "RI", "RM", "RB");
		i++;
	}
	ins4("MOVE", 0200, "", "I", "M", "S");
	ins4("MOVS", 0204, "", "I", "M", "S");
	ins4("MOVN", 0210, "", "I", "M", "S");
	ins4("MOVM", 0214, "", "I", "M", "S");
	ins4("IMUL", 0220, "", "I", "M", "B");
	ins4("MUL", 0224, "", "I", "M", "B");
	ins4("IDIV", 0230, "", "I", "M", "B");
	ins4("DIV", 0234, "", "I", "M", "B");
	ins4("", 0240, "ASH", "ROT", "LSH", "JFFO");
	ins("ASHC", "", 0244);
	ins("ROTC", "", 0245);
	ins("LSHC", "", 0246);
	ins4("", 0250, "EXCH", "BLT", "AOBJP", "AOBJN");
	ins("JRST", "", 0254);
	ins("JFCL", "", 0255);
	ins("XCT", "", 0256);
	ins4("", 0260, "PUSHJ", "PUSH", "POP", "POPJ");
	ins4("", 0264, "JSR", "JSP", "JSA", "JRA");
	ins4("ADD", 0270, "", "I", "M", "B");
	ins4("SUB", 0274, "", "I", "M", "B");
	ins8("CAI", 0300);
	ins8("CAM", 0310);
	ins8("JUMP", 0320);
	ins8("SKIP", 0330);
	ins8("AOJ", 0340);
	ins8("AOS", 0350);
	ins8("SOJ", 0360);
	ins8("SOS", 0370);

	/* the sixteen functions of two bits */
	i = 0;
	while(i < 16) {
		nth("SETZ AND ANDCA SETM ANDCM SETA XOR IOR ANDCB EQV SETCA ORCA SETCM ORCM ORCB SETO", i, s);
		ins4(s, 0400 + i*4, "", "I", "M", "B");
		i++;
	}
	ins4("OR", 0434, "", "I", "M", "B");

	/* half words: H, from which half, to which, and what happens
	 * to the other half: nothing, Zeros, Ones, Extend the sign */
	i = 0;
	while(i < 16) {
		k = i&8 ? 'R' : 'L';			/* to */
		j = i&1 ? 'L'+'R'-k : k;		/* from */
		lchar(s, 0, 'H');
		lchar(s, 1, j);
		lchar(s, 2, k);
		lchar(s, 3, char(" ZOE", i>>1 & 3));
		lchar(s, 4, '*e');
		if((i>>1 & 3) == 0)
			lchar(s, 3, '*e');
		ins4(s, 0500 + i*4, "", "I", "M", "S");
		i++;
	}

	/* tests: T, which bits (Right, Left, Direct, Swapped), what is
	 * done to them (Nothing, Zeros, Complement, Ones), when to skip */
	i = 0;
	while(i < 64) {
		lchar(s, 0, 'T');
		lchar(s, 1, char("RLDS", (i>>3 & 1)*2 + (i&1)));
		lchar(s, 2, char("NZCO", i>>4));
		lchar(s, 3, char(" EAN", i>>1 & 3));
		lchar(s, 4, '*e');
		if((i>>1 & 3) == 0)
			lchar(s, 3, '*e');
		ins(s, "", 0600 + i);
		i++;
	}

	/* input-output */
	i = 0;
	while(i < 8) {
		nth("BLKI DATAI BLKO DATAO CONO CONI CONSZ CONSO", i, s);
		define(intern(s), 0700000000000 + (i<<23), IOINS);
		i++;
	}
	dev("APR", 0);
	dev("PI", 4);
	dev("PTP", 0100);
	dev("PTR", 0104);
	dev("TTY", 0120);
	dev("DIS", 0130);

	/* odds and ends */
	define(intern("HALT"), 0254200000000, INS);
	define(intern("JRSTF"), 0254100000000, INS);
	define(intern("JEN"), 0254500000000, INS);
	define(intern("JOV"), 0255400000000, INS);
	define(intern("JCRY0"), 0255200000000, INS);
	define(intern("JCRY1"), 0255100000000, INS);
	define(intern("JCRY"), 0255300000000, INS);
	define(intern("JFOV"), 0255040000000, INS);
	define(intern("NOP"), 0255000000000, INS);
	/* the garden's calls */
	i = 0;
	while(i < 11) {
		nth(".IN .OUT .CLOSE .CALL .SPAWN .JOIN .WAIT .EXIT .INW .OUTW .BREAK", i, s);
		ins(s, "", 040 + i);
		i++;
	}

	psop("TITLE", 1);
	psop("SUBTTL", 1);
	psop("END", 2);
	psop("LOC", 3);
	psop("BLOCK", 4);
	psop("EXP", 5);
	psop("ASCII", 6);
	psop("ASCIZ", 7);
	psop("DEC", 8);
	psop("OCT", 9);
	psop("SIXBIT", 10);
	psop("RADIX", 11);
	psop("LIT", 12);
	define(intern("XWD"), 1, VALOP);
	define(intern("IOWD"), 2, VALOP);
	define(intern("POINT"), 3, VALOP);
}

dev(s, n) {
	define(intern(s), n, INS);
}

psop(s, n) {
	define(intern(s), n, PSEUDO);
}

pass;
loc;
entry;
ended;
nerror;
lineno;
peekc;
lastc;
radix 8;
tokval;
tokstr[20];
curfile;
atype;
savtyp;
havetok;
capture;
capn;
capv[30];
nsym;
symnam[NSYM];
symfil[NSYM];
symval[NSYM];
symtyp[NSYM];
names[NNAME];
namep 1;
nlit;
npool;
litval[NLIT];
litbase[NPOOL];
litstart[NPOOL];
