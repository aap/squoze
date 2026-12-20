#define NWPS 2
/* The B compiler of the garden, for the PDP-10.  This is github.com/aap/b's
 * compiler (ioinit_unix.B, bci.B, bc.h) grown on: it has floating point
 * after GCOS B,
 *
 *	1.5  1.  0.5e-3			constants: a point makes them
 *	#+  #-  #*  #/			arithmetic
 *	#==  #!=  #<  #<=  #>  #>=	comparison
 *	#-x  #x  ##x			negate, fixed to floating, floating to fixed
 *
 * and it has && and ||, which give 1 or 0 and leave the right side
 * alone when the left side has settled it.
 *
 * all on words, as everything in B: nothing knows what is a number of
 * which kind but you.
 *
 * The sizes: words per symbol name, characters per word, characters
 * per symbol name, words per symbol table entry, symbols, and the size
 * of the table. */
#define NCPW 5
#define NCPS 10
#define SYMSZ 4
#define NSYMS 400
#define SYMTABSZ 1600
#define PERM 0664
#define KeyType 1
#define Intern 2
#define Extern 3
#define Auto 4
#define Param 5
#define Goto 6
#define Return 7
#define If 8
#define While 9
#define Else 10
#define Switch 11
#define Case 12
#define Break 13
#define Default 14
#define Space 1
#define DQuote 2
#define SQuote 3
#define LParen 4
#define RParen 5
#define LBrack 6
#define RBrack 7
#define LBrace 8
#define RBrace 9
#define Semi 10
#define Digit 11
#define Letter 12
#define Const 13
#define String 14
#define Name 15
#define Keyword 16
#define Comma 17
#define Colon 18
#define Quest 19
#define MCall 21
#define Call 20
#define Vector 22
#define Assign 23
#define AOr 39
#define AAnd 40
#define AEq 41
#define ANeq 42
#define ALeq 43
#define ALess 44
#define AGeq 45
#define AGreater 46
#define ARShift 47
#define ALShift 48
#define APlus 49
#define AMinus 50
#define AMod 51
#define ATimes 52
#define ADiv 53
#define Or 24
#define And 25
#define Eq 26
#define Neq 27
#define Leq 28
#define Less 29
#define Geq 30
#define Greater 31
#define RShift 32
#define LShift 33
#define Plus 34
#define Minus 35
#define Mod 36
#define Times 37
#define Div 38
#define Amp 54
#define Neg 55
#define Star 56
#define Not 57
#define Preinc 58
#define Predec 59
#define Postinc 60
#define Postdec 61
#define FNeg 62
#define ItoF 63
#define FtoI 64
#define FAdd 65
#define FSub 66
#define FMul 67
#define FDiv 68
#define FEq 69
#define FNeq 70
#define FLeq 71
#define FLess 72
#define FGeq 73
#define FGreater 74
#define Sharp 75
#define AndAnd 76
#define OrOr 77
#define Xor 78
#define AXor 79
#define Invalid 255
ioinit() {
	extrn argv, fout, fin;

	if(argv[0]<3) {
		write(1, "Arg count*n", 10);
		exit(1);
	}
	if((fin=open(argv[2],0))<0) {
		write(1, "Input file?*n", 12);
		exit(1);
	}
	if((fout=creat(argv[3], PERM))<0) {
		write(1, "Output file?*n", 13);
		exit(1);
	}
}
main() {
	extrn nerror, eof;

	ioinit();
	keyw("auto", Auto);
	keyw("extrn", Extern);
	keyw("goto", Goto);
	keyw("return", Return);
	keyw("if", If);
	keyw("while", While);
	keyw("else", Else);
	keyw("switch", Switch);
	keyw("case", Case);

	while(!eof) {
		extdef();
		enddef();
	}
	exit(nerror!=0);
}
keyw(s, t) {
	extrn namsiz, symbuf;
	auto n, i, j, c, np;

	n = namsiz;
	i = j = 0;
	while(n--) {
		lchar(symbuf, i++, c = char(s, j++));
		if(c == '*e')
			j--;
	}
	np = lookup();
	np[0] = KeyType;
	np[1] = t;
}

extdef() {
	extrn csym, cval, loc, peeksym, nauto, nlbl, lbltab;
	auto o, i, n;

	if(((o=symbol())==0) | o==Semi)
		return;
	if(o!=Name)
		goto syntax;
	csym[0] = Extern;
	gensym('g', csym+2);
	n = 1;
	if((peeksym=symbol())==LBrack) {
		peeksym = -1;
		n = 0;
		if((o=symbol())==Const) {
			n = cval;
			o = symbol();
		}
		if(o!=RBrack)
			goto syntax;
		gen0('v');
	}
loop:
	switch(o=symbol()) {
	case LParen:
		/* Stack layout:
		 *      auton
		 *      ....
		 *      auto0
		 *      argn
		 *   3  ....
		 *   2  arg0
		 *   1  return address
		 *   0  old fp          <- fp
		 */
		nauto = 2;
		nlbl = 0;
		gen0('e');
		declare(Param);
		gen0('S');
		stmt();
		gen1('n', 011);
		/* write out internals */
		gen0('p');
		i = 0;
		while(i < nlbl)
			gen1('l', lbltab[i++]);
		return;

	case Semi:
	done:
		if(n > 0)
			gen1('r', n);
		return;

	case Const:
		gen1('o', cval);
	semi:
		n--;
		if((o=symbol()) == Semi)
			goto done;
		if(o != Comma)
			goto syntax;
		goto loop;

	case String:
		getstr();
		goto semi;

	/* cannot handle names */

	case 0:
		return;
	}
syntax:
	err('xx', 0);
	errflush(o);
}

enddef() {
	extrn symsz, symtab, stablen, symused;
	auto s;

	s = symtab;
	while(s < &symtab[stablen]) {
		if(s[2])
			if(s[0] == 0)
				err('un', s+2);
		if(s[0] != KeyType) {
			s[2] = 0;
			symused--;
		}
		s =+ symsz;
	}
}

declare(kw) {
	extrn csym, cval, nauto;
	auto o;

	while((o=symbol())==Name) {
		if(*csym!=0)
			err('rd', csym+2);
		*csym = kw;
		if(kw!=Extern) {
			*csym = Auto;
			csym[1] = nauto++;
		}
		o = symbol();
		if(kw==Auto & o==Const) {
			gen1('y', csym[1]);
			nauto =+ cval;
			o = symbol();
		}
		if(o != Comma)
			goto done;
	}
done:
	if(o==Semi & kw!=Param | o==RParen & kw==Param)
		return;
	err('sx', 0);
	errflush(o);
}

stmt() {
	extrn loc, csym, cval, eof, peekc, peeksym,
		swp, swtab, swsiz, lbltab;
	auto o, l1, l2, l3, p, sswp;

	switch(o = symbol()) {
	case 0:
		err('??', 0);
		return;

	case RBrace:
		peeksym = o;
	case Semi:
		return;

	case LBrace:
		while(!eof) {
			if((o=symbol())==RBrace)
				return;
			peeksym = o;
			stmt();
		}
		err('$)', 0);
		return;

	case Keyword:
		switch(cval) {
		case Auto:
		case Extern:
			declare(cval);
			goto stmt;

		case Goto:
			expr();
			gen1('n', 6);
			goto semi;

		case Return:
			if((peeksym=symbol())==LParen) {
				pexpr();
				gen1('n', 7);
				goto semi;
			}
			gen1('n', 011);
			goto semi;

		case If:
			pexpr();
			gen1('f', l1=loc++);
			stmt();
			if((o=symbol())==Keyword & cval==Else) {
				gen1('t', l2=loc++);
				label(l1);
				stmt();
				label(l2);
				return;
			}
			peeksym = o;
			label(l1);
			return;

		case While:
			label(l1 = loc++);
			l2 = loc++;
			pexpr();
			gen1('f', l2);
			stmt();
			gen1('t', l1);
			label(l2);
			return;

		case Case:
			if((o=symbol())!=Const)
				goto syntax;
			if((o=symbol())!=Colon)
				goto syntax;
			if(swp==0)
				goto syntax;
			if(swp>=swtab+swsiz) {
				err('>c', 0);
				exit(1);
			}
			gen2('q', loc, cval);
			*swp++ = loc++;
			label(loc++);
			goto stmt;

		case Switch:
			expr();
			gen1('z', l1=loc++);
			if(swp==0)
				swp = swtab;
			sswp = swp;
			stmt();
			/* runtime can't handle this */
			if(swp==sswp)
				err('sw', 0);
			gen1('k', 1+(swp-sswp)*2);	/* skip over table */
			label(l1);
			gen1('o', swp-sswp);
			p = sswp;
			while(p != swp) {
				gen1('l', l1 = *p++);
				gen1('l', ++l1);
			}
			swp = sswp;
			return;
		}
		goto syntax;

	case Name:
		if(peekc==':') {
			peekc = 0;
			if(csym[0]>0) {
				err('rd', csym+2);
				goto stmt;
			}
			csym[0] = Intern;
			deflab();
			label(lbltab[csym[1]-1]);
			gen0('S');
			goto stmt;
		}
	}

	/* Expression statement */
	peeksym = o;
	expr();

semi:
	if((o=symbol())==Semi)
		return;
syntax:
	err('sx', 0);	/* TODO? print keyword */
	errflush(o);
	goto stmt;
}

deflab() {
	extrn csym, lblsiz, lbltab, nlbl, loc;
	if(csym[1]==0) {
		if(nlbl>=lblsiz) {
			err('>i', 0);
			exit(1);
		}
		lbltab[nlbl] = loc++;
		csym[1] = ++nlbl;
	}
}
label(n) gen1('L', n);
putw(w) {
	if(w < 0)
		putchar('-');
	prtn(w, 8);
	putchar(' ');
}
putsym(s) {
	extrn namsiz;
	auto i, c;
	i = 0;
	while(i < namsiz & (c=char(s,i++))!=0)
		putchar(c);
	putchar(' ');
}
gen0(o) {
	putchar(o);
	putchar('*n');
}
gen1(o, a) {
	putchar(o);
	putw(a);
	putchar('*n');
}
gen2(o, a, b) {
	putchar(o);
	putw(a);
	putw(b);
	putchar('*n');
}
gensym(o, s) {
	putchar(o);
	putsym(s);
	putchar('*n');
}


pexpr() {
	auto t;

	if((t = symbol()) != LParen)
		goto syntax;
	expr();
	if((t = symbol()) == RParen)
		return;
syntax:
	err('sx', 0);	/* TODO? print keyword */
	errflush(t);
}

expr() {
	extrn csym, cval, peekc, peeksym, loc, opdope, nauto;
	auto op, opst 20, pp, prst 20, andflg, o, p, os, l;

	op = opst;
	pp = prst;
	*op = 0;
	*pp = 6;
	andflg = 0;

	gen1('s', nauto);
advanc:
	switch(o=symbol()) {
	case Name:
		/* Have to be very careful here because symbol()
		 * can peek a token itself after a '='.
		 * In particular it can overwrite csym then.
		 * e.g. 'a =b' will return '=' and peek b,
		 * overwriting a's csym. */
		if(*csym==0) {
			/* this is the best we can do to recognize a call */
			if(peekc=='(')
				csym[0] = Extern;
			else
				/* otherwise assume it's a label */
				deflab();
		}
		switch(*csym) {
		case Extern:
			gensym('x', csym+2);
			goto tand;
		case 0:
		case Intern:
			gen1('i', csym[1]-1);
			goto tand;
		case Auto:
			gen1('a', csym[1]);
			goto tand;
		}
		goto syntax;

	case Const:
	caseConst:
		gen1('c', cval);
		goto tand;

	case String:
		gen0('<');
		getstr();
		gen0('>');
	tand:
		if(andflg)
			goto syntax;
		andflg = 1;
		goto advanc;

	/* unary operators */

	case Preinc:
	case Predec:
		if(andflg)
			o =+ 2;
		goto oponst;

	case Not:
		if(andflg)
			goto syntax;
		goto oponst;

	case Minus:
		if(!andflg) {
			if((peeksym=symbol())==Const) {
				peeksym = -1;
				cval = -cval;
				goto caseConst;
			}
			o = Neg;
		}
		andflg = 0;
		goto oponst;

	case FSub:
		if(!andflg) {
			/* a floating number is negated like any other */
			if((peeksym=symbol())==Const) {
				peeksym = -1;
				cval = -cval;
				goto caseConst;
			}
			o = FNeg;
		}
		andflg = 0;
		goto oponst;

	case ItoF:
	case FtoI:
		if(andflg)
			goto syntax;
		goto oponst;

	case And:
	case Times:
		if(andflg)
			andflg = 0;
		else if(o==And)
			o = Amp;
		else
			o = Star;
		goto oponst;

	/* special tokens */
	case LParen:
		if(andflg) {
			/* function call */
			if((o=symbol())==RParen) {
				/* empty call */
				o = MCall;
			} else {
				peeksym = o;
				o = Call;
				andflg = 0;
			}
		}
		goto oponst;

	case RParen:
	case RBrack:
		if(!andflg)
			goto syntax;
		goto oponst;
	}

	/* binary operators */
	if(!andflg)
		goto syntax;
	andflg = 0;

oponst:
	p = opdope[o];
	/* new op binds tighter, so push onto stack */
	if(p>*pp | p==*pp & (p&1)!=0) {
		switch(o) {
		/* Make parens (and calls) such low precedence
		 * that only closing paren can pop. */
		case Call:
			gen1('n', 2);
		case LParen:
		case LBrack:
			p = 04;
		}
		if(op>=opst+20) {
			err('>e', 0);
			exit(1);
		}
		*++op = o;
		*++pp = p;
		goto advanc;
	}
	/* new op binds less tightly, so pop off stack */
	--pp;
	switch(os = *op--) {
	case 0:
		peeksym = o;
		gen0('E');
		return;

	case Quest:
		gen1('?', loc++);
		loc++;
	case Colon:
		goto oponst;

	/* four labels each, for the two conditionals they are made of */
	case AndAnd:
		gen1('A', loc);
		loc =+ 4;
		goto oponst;

	case OrOr:
		gen1('O', loc);
		loc =+ 4;
		goto oponst;

	case Call:
		if(o!=RParen)
			goto syntax;
		gen1('n', 3);
		goto advanc;

	case MCall:
		gen1('n', 1);
	case Comma:
		goto oponst;

	case LParen:
		if(o!=RParen)
			goto syntax;
		goto advanc;

	case LBrack:
		if(o!=RBrack)
			goto syntax;
		gen1('n', 4);
		goto advanc;

	}
fbuild:
	if(os < Assign)
		goto syntax;
	else if(os <= Div)
		gen1('b', os-Assign+1);
	else if(os <= ADiv)
		gen1('b', os-AOr+0102);
	else if(os <= FtoI)
		gen1('u', os-Amp+1);
	else if(os <= FGreater)
		gen1('b', os-FAdd+021);
	else if(os == Xor)
		gen1('b', 033);
	else if(os == AXor)
		gen1('b', 0133);
	goto oponst;

syntax:
	err('ex', 0);
	errflush(o);
}

errflush(t) {
	extrn peeksym;

	while(t != Semi & t != LBrace & t != RBrace)
		t = symbol();
	peeksym = t;
}

/*
 * Lexical analysis
 */

lookup() {
	extrn symbuf, nwps, symtab, stabsz, stablen, symused, symsz;
	auto i, j, np, sp, rp;

	i = 0;
	sp = symbuf;
	j = nwps;
	while(j--)
		i =+ *sp++;
	if(i < 0)
		i = -i;
	i =% stabsz;
	i =* symsz;
	while(*(np = &symtab[i+2])) {
		sp = symbuf;
		j = nwps;
		while(j--)
			if(*np++ != *sp++)
				goto no;
		return(&symtab[i]);
no:
		if((i =+ symsz) >= stablen)
			i = 0;
	}
	if(++symused >= stabsz) {
		err('>s', 0);
		exit(1);
	}
	rp = np = &symtab[i];
	sp = symbuf;
	*np++ = 0;
	*np++ = 0;
	j = nwps;
	while(j--)
		*np++ = *sp++;
	return(rp);
}

symbol() {
	extrn peeksym, eof, ctab, symbuf, namsiz, csym, cval;
	auto b, c, i;

next:
	if(peeksym >= 0) {
		c = peeksym;
		peeksym = -1;
		return(c);
	}
	c = getchr();
	if(eof)
		return(0);
	c =& 0177;

	switch(ctab[c]) {
	case Space:
		goto next;

	case Plus:
		return(subseq('+', Plus, Preinc));

	case Minus:
		return(subseq('-', Minus, Predec));

	case Not:
		return(subseq('=', Not, Neq));

	case Less:
		if(subseq('<', 0, 1))
			return(LShift);
		return(subseq('=', Less, Leq));

	case Greater:
		if(subseq('>', 0, 1))
			return(RShift);
		return(subseq('=', Greater, Geq));

	case Assign:
		/* First handle ==, === to avoid recursion later */
		if((c = getchr()) == '=')
			return(subseq('=', Eq, AEq));
		/* NB: does not handle comments! */
		if(ctab[c] == Space)
			return(Assign);
		ungetchr(c);
		/* BUG: this is a big kludge! */
		c = symbol();
		if(c >= Or & c <= Div)
			return(c - Or + AOr);
		if(c == Xor)
			return(AXor);
/*		if(peeksym >= 0) error("OVERWRITING peeked symbol (%o %o)", peeksym, c); */
		peeksym = c;
		return(Assign);

	case Div:
		if(subseq('**', 1, 0))
			return(Div);
		/* find end of comment */
		while(1) {
			c = getchr();
			if(eof) {
				err('**/', 0);
				return(0);
			}
			if(c == '**') {
				c = getchr();
				if(c == '/')
					goto next;
			}
		}

	case Digit:
		cval = i = 0;
		if(c=='0')
			b = 8;
		else
			b = 10;
		while(ctab[c]==Digit) {
			cval = cval*b + c-'0';
			i = i*10 + c-'0';
			c = getchr();
		}
		if(c == '.') {
			cval = fcon(i);
			return(Const);
		}
		ungetchr(c);
		return(Const);

	case And:
		return(subseq('&', And, AndAnd));

	case Or:
		return(subseq('|', Or, OrOr));

	case Sharp:
		c = getchr();
		if(c == '#')
			return(FtoI);
		if(c == '+')
			return(FAdd);
		if(c == '-')
			return(FSub);
		if(c == '**')
			return(FMul);
		if(c == '/')
			return(FDiv);
		if(c == '<')
			return(subseq('=', FLess, FLeq));
		if(c == '>')
			return(subseq('=', FGreater, FGeq));
		if(c == '=' | c == '!') {
			if(getchr() != '=')
				err('#=', 0);
			return(c == '=' ? FEq : FNeq);
		}
		ungetchr(c);
		return(ItoF);

	case SQuote:
		return(getcc());

	case Letter:
		i = 0;
		while(ctab[c]==Letter | ctab[c]==Digit) {
			if(i < namsiz) lchar(symbuf, i++, c);
			c = getchr();
		}
		while(i<namsiz)
			lchar(symbuf, i++, 0);
		ungetchr(c);
		csym = lookup();
		if(csym[0]==KeyType) {
			cval = csym[1];
			return(Keyword);
		}
		return(Name);
	}
	return(ctab[c]);
}

/* A floating constant: the digits in front of the point were m;
 * the digits behind it and the exponent are still to be read.
 * The number is m times ten to the e, which is made m times two
 * to the x by multiplying and dividing with ten, keeping m at
 * about 31 bits, and then cut to the 27 bits of a PDP-10 fraction. */
fcon(m) {
	extrn ctab;
	auto c, e, x, n, neg;

	e = 0;
	while(ctab[c = getchr()] == Digit) {
		if(m < 3000000000) {
			m = m*10 + c-'0';
			e--;
		}
	}
	if(c == 'e') {
		n = neg = 0;
		c = getchr();
		if(c == '-') {
			neg = 1;
			c = getchr();
		} else if(c == '+')
			c = getchr();
		while(ctab[c] == Digit) {
			n = n*10 + c-'0';
			c = getchr();
		}
		e =+ neg ? -n : n;
	}
	ungetchr(c);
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
		err('fc', 0);
		return(0);
	}
	return(x<<27 | m);
}

subseq(c,a,b) {
	auto chr;

	if((chr=getchr())==c)
		return(b);
	ungetchr(chr);
	return(a);
}

getstr() {
	auto c;

	while((c=mapch('"'))>=0)
		gen1('o', c);
}

getcc() {
	extrn cval, nbpc;
	auto c;

	cval = 0;
	while((c = mapch('*'')) >= 0)
		cval = (cval<<nbpc) + c;
	return(Const);
}

mapch(d) {
	extrn eof;
	auto c;

	c = getchr();
	if(eof | c == '*n') {
		err('""', 0);
		ungetchr(c);
		return(-1);
	}
	if(c == d)
		return(-1);
	if(c == '**') {
		c = getchr();
		switch(c) {
		case '0':
		case 'e': return('*0');
		case 't': return('*t');
		case 'r': return(015);
		case 'n': return('*n');
		}
	}
	return(c);
}

/*
 * Input/Output
 */

getchr() {
	extrn peekc, eof, line;
	auto c;

	if(peekc) {
		c = peekc;
		peekc = 0;
	} else
		c = getchar();
	if(c <= 0) {
		eof = 1;
		return(0);
	}
	if(c == '*n')
		line++;
	return(c);
}

ungetchr(c) {
	extrn peekc, line;

	if(c == '*n')
		line--;
	peekc = c;
}

prtn(n, b) {
	auto a;

	if(n < 0) n = -n;
	if(a = n/b)
		prtn(a, b);
	putchar(n%b + '0');
}

err(c, sym) {
	extrn line, nerror, namsiz, nbpc, fout;
	auto f;

	nerror++;
	f = fout;
	fout = 1;
	prtn(line, 10);
	putchar(' ');
	/* the two characters of c are packed nbpc bits each */
	putchar(c>>nbpc);
	putchar(c & ((1<<nbpc)-1));
	if(sym) {
		putchar(' ');
		putsym(sym);
	}
	putchar('*n');
	fout = f;
}

symbuf[NWPS];
nwps NWPS;
nbpc 7;
namsiz NCPS;
symsz SYMSZ;
symused 0;
stabsz NSYMS;
stablen SYMTABSZ;
symtab[SYMTABSZ];	/* SYMSZ*NSYMS */
loc 1;
swsiz 120;
swtab[120];
swp 0;
nauto 0;
nlbl 0;
lblsiz 40;
lbltab[40];
peeksym 01777777777777777777777;	/* -1 */
peekc 0;
eof 0;
line 1;
csym 0;
cval 0;
nerror 0;

ctab[128]
	Invalid, Invalid, Invalid, Invalid, Invalid, Invalid, Invalid, Invalid,
	Invalid, Space,   Space,   Space,   Invalid, Space,   Invalid, Invalid,
	Invalid, Invalid, Invalid, Invalid, Invalid, Invalid, Invalid, Invalid,
	Invalid, Invalid, Invalid, Invalid, Invalid, Invalid, Invalid, Invalid,
	Space,   Not,     String,  Sharp,   Invalid, Mod,     And,     SQuote,
	LParen,  RParen,  Times,   Plus,    Comma,   Minus,   Letter,  Div,
	Digit,   Digit,   Digit,   Digit,   Digit,   Digit,   Digit,   Digit,
	Digit,   Digit,   Colon,   Semi,    Less,    Assign,  Greater, Quest,
	Invalid, Letter,  Letter,  Letter,  Letter,  Letter,  Letter,  Letter,
	Letter,  Letter,  Letter,  Letter,  Letter,  Letter,  Letter,  Letter,
	Letter,  Letter,  Letter,  Letter,  Letter,  Letter,  Letter,  Letter,
	Letter,  Letter,  Letter,  LBrack,  Invalid, RBrack,  Xor,     Letter,
	Invalid, Letter,  Letter,  Letter,  Letter,  Letter,  Letter,  Letter,
	Letter,  Letter,  Letter,  Letter,  Letter,  Letter,  Letter,  Letter,
	Letter,  Letter,  Letter,  Letter,  Letter,  Letter,  Letter,  Letter,
	Letter,  Letter,  Letter,  LBrace,  Or,      RBrace,  Invalid, Invalid;

/* precedence, odd means right assoc */
opdope[]
	000,	/* None */
	000,	/* Space */
	000,	/* DQuote  ---- unused*/
	000,	/* SQuote */
	044,	/* LParen */
	002,	/* RParen */
	044,	/* LBrack */
	002,	/* RBrack */
	000,	/* LBrace */
	000,	/* RBrace */
	000,	/* Semi */
	000,	/* Digit */
	000,	/* Letter */
	000,	/* Const */
	000,	/* String */
	000,	/* Name */
	000,	/* Keyword */
	006,	/* Comma */
	015,	/* Colon */
	015,	/* Quest */
	044,	/* Call */
	044,	/* MCall */
	000,	/* Vector */
	013,	/* Assign */
	022,	/* Or */
	026,	/* And */
	030,	/* Eq */
	030,	/* Neq */
	032,	/* Leq */
	032,	/* Less */
	032,	/* Geq */
	032,	/* Greater */
	034,	/* RShift */
	034,	/* LShift */
	036,	/* Plus */
	036,	/* Minus */
	040,	/* Mod */
	040,	/* Times */
	040,	/* Div */
	013,	/* AOr */
	013,	/* AAnd */
	013,	/* AEq */
	013,	/* ANeq */
	013,	/* ALeq */
	013,	/* ALess */
	013,	/* AGeq */
	013,	/* AGreater */
	013,	/* ARShift */
	013,	/* ALShift */
	013,	/* APlus */
	013,	/* AMinus */
	013,	/* AMod */
	013,	/* ATimes */
	013,	/* ADiv */
	043,	/* Amp */
	043,	/* Neg */
	043,	/* Star */
	043,	/* Not */
	043,	/* Preinc */
	043,	/* Predec */
	043,	/* Postinc */
	043,	/* Postdec */
	043,	/* FNeg */
	043,	/* ItoF */
	043,	/* FtoI */
	036,	/* FAdd */
	036,	/* FSub */
	040,	/* FMul */
	040,	/* FDiv */
	030,	/* FEq */
	030,	/* FNeq */
	032,	/* FLeq */
	032,	/* FLess */
	032,	/* FGeq */
	032,	/* FGreater */
	000,	/* Sharp */
	020,	/* AndAnd */
	016,	/* OrOr */
	024,	/* Xor */
	013	/* AXor */
;

