/* STINK for the garden: the linking loader of the MIT PDP-6, done
   again.  It takes what MIDAS writes when it assembles a relocatable
   program and makes one program of several.

	stink out in.rel ...

   The files are words, twelve octal digits to a line, as the garden's
   MIDAS writes them (gio.midas); out is the same, in SBLK format,
   which run10 loads.  The programs are loaded one behind the other
   from 100 up.

   What a relocatable file is, was worked out from SYSENG;STINK 107 and
   from MIDAS itself (see README.md): blocks of a header, words and a
   checksum; before each word of a program three bits that say how it
   is to be moved, or that a name follows, to be added in, linked,
   defined; and commands to the loader.  The original loads into its
   own memory.  This one keeps the program as a table of addresses and
   words, since it is itself a program of the same size.  All its
   tables together must fit the core it runs in: they are 200,000
   words of it. */

NMEM 65536;		/* a power of two */
ma[65536]; mw[65536];	/* the program: address+1, and the word there */
NSYM 8192;
sk[8192]; sd[8192]; sv[8192]; sr[8192];	/* names: the name, 0 free 1 asked for 2 defined 3 gone, value, first request */
rf[8000]; rad[8000]; rn[8000]; nref;	/* requests: how, where, the next */
t1[8];
NDD 6000;
dn[6000]; dv[6000]; ndd;	/* names for DDT: the name, its value */
factor; reladr; useglo; adr; offset; comloc; start; times;
aword; rhsum; undef; codef; indef; gparam;
cpoint; save; skipping; flsh; cond; searching;
tc; cks; ended; eof;
bits; nbits;
krel; kpt; kval1; kval2;
errors;

/* ---- the program being made */

mfind(a) {
	extrn ma;
	auto h;
	h = (a*0461) & 0177777;
	while(ma[h] != 0 && ma[h] != a + 1) h = (h + 1) & 0177777;
	return(h);
}

mget(a) {
	extrn ma, mw;
	auto h;
	h = mfind(a);
	return(ma[h] ? mw[h] : 0);
}

mput(a, w) {
	extrn ma, mw;
	auto h;
	h = mfind(a);
	ma[h] = a + 1;
	mw[h] = w;
}

complain(s, a) {
	extrn adr, errors;
	printf("stink: ");
	printf(s, a);
	printf(" at %o*n", adr);
	errors++;
}

/* ---- names */

/* a name as MIDAS packs it: six characters, forty to choose from */
sqz(s) {
	auto n, i, j, c, t, over;
	t = " 0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ.$%";
	n = i = over = 0;
	while(i < 6) {
		c = over ? ' ' : char(s, i);
		if(c == '*e') { over = 1; c = ' '; }
		j = 0;
		while(char(t, j) != c) j++;
		n = n*40 + j;
		i++;
	}
	return(n);
}

unsqz(w, s) {
	auto t, i;
	t = " 0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ.$%";
	w = w & 0037777777777;
	i = 6;
	lchar(s, 6, '*e');
	while(i > 0) {
		lchar(s, --i, char(t, w % 40));
		w = w / 40;
	}
}

/* where the name is in the table, or where it would go */
sfind(key) {
	extrn sk, sd;
	auto h, free;
	h = ((key >> 18) + key*0461) & 017777;
	free = -1;
	while(sd[h] != 0) {
		if(sd[h] == 3) { if(free < 0) free = h; }
		else if(sk[h] == key) return(h);
		h = (h + 1) & 017777;
	}
	return(free < 0 ? h : free);
}

/* its place if it is there, asked for or defined; -1 if not.  Two
   names are always there: the relocation and the place we are at. */
lookup(key) {
	extrn sk, sd, sv, krel, kpt, factor, cpoint, offset;
	auto h;
	h = sfind(key);
	if(sd[h] == 1 || sd[h] == 2) return(h);
	if(key == krel) { sk[h] = key; sd[h] = 2; sv[h] = factor; }
	else if(key == kpt) return(-2);
	else return(-1);
	return(h);
}

/* what a name's value adds to a word, said by the bits of a request:
   10 taken away, 4 its halves changed over, 20 and up a number to
   multiply by, and 3 where: 0 the word, 1 the right half without
   carrying, 2 the left half, 3 the accumulator.  v[0] to the word,
   v[1] to the right half alone. */
decgen(flags, x, v) {
	auto m;
	if(flags & 010) x = -x;
	m = (flags >> 4) & 01777;
	if(m) x = x*m;
	if(flags & 4) x = (x << 18) | ((x >> 18) & 0777777);
	v[0] = v[1] = 0;
	m = flags & 3;
	if(m == 0) v[0] = x;
	else if(m == 1) v[1] = x;
	else if(m == 2) v[0] = x & 0777777000000;
	else v[0] = (x << 5) | ((x >> 31) & 037);
}

/* a chain of uses: each one's right half is where the next is */
unthread(a, x) {
	auto w;
	while(a) {
		w = mget(a);
		mput(a, (w & 0777777000000) | (x & 0777777));
		a = w & 0777777;
	}
}

/* a name has got its value: what waited for it */
patch(r, x) {
	extrn rf, rad, rn;
	auto a, w, v 2;
	while(r) {
		a = rad[r];
		if(a >= 041) {
			if(rf[r] & 0100000) unthread(a, x);
			else {
				decgen(rf[r], x, v);
				w = mget(a) + v[0];
				mput(a, (w & 0777777000000) | ((w + v[1]) & 0777777));
			}
		}
		r = rn[r];
	}
}

define(key, x, redef) {
	extrn sk, sd, sv, sr, indef, gparam;
	auto h, s 2;
	/* a program's own name that the loader was needed for is not
	   among those MIDAS lists for DDT, so it is noted here */
	if((key & 0040000000000) == 0 && !redef)
		ddt((key & 0037777777777) | 0100000000000, x);
	h = sfind(key);
	if(sd[h] == 1) {		/* asked for: answered, and forgotten */
		patch(sr[h], x);
		sd[h] = 3;
	}
	if(sd[h] != 2) {
		if(indef || gparam || (key & 0040000000000)) {
			h = sfind(key);
			sk[h] = key; sd[h] = 2; sv[h] = x; sr[h] = 0;
		} else
			gparam = 0;	/* a program's own names are not kept */
		return;
	}
	if(redef) sv[h] = x;
	else if(sv[h] != x) {
		unsqz(key, s);
		complain("%s defined twice", s);
	}
	gparam = 0;
}

/* a use of a name that has no value yet */
request(key, flags, a) {
	extrn sk, sd, sr, rf, rad, rn, nref, undef;
	auto h, s 2;
	h = sfind(key);
	if(sd[h] != 1) {
		if(undef) {
			unsqz(key, s);
			complain("%s undefined", s);
			return;
		}
		sk[h] = key; sd[h] = 1; sr[h] = 0;
	}
	if(++nref >= 8000) {
		complain("too many names waiting", 0);
		exit(1);
	}
	rf[nref] = flags; rad[nref] = a; rn[nref] = sr[h];
	sr[h] = nref;
}

/* ---- reading: words, blocks and their checksums, the bits before the words */

gtwd() {
	extrn cks, eof;
	auto c, w, n, s;
	w = n = 0;
	while(n < 12) {
		c = getchar();
		if(c <= 0) { eof = 1; return(0); }
		if(c >= '0' && c <= '7') { w = (w << 3) | (c - '0'); n++; }
	}
	/* the sum, a carry out of the top coming in again at the bottom */
	s = cks + w;
	if((cks < 0 && w < 0) || ((cks < 0 || w < 0) && s >= 0)) s++;
	cks = s;
	return(w);
}

/* the next word of the block; at its end, ended is set */
rpb() {
	extrn tc, cks, ended, eof;
	auto w;
	if(ended) return(0);
	if(--tc < 0) {
		gtwd();
		if(cks != -1 && !eof) complain("a block's checksum is wrong", 0);
		cks = 0;
		ended = 1;
		return(0);
	}
	w = gtwd();
	if(eof) ended = 1;
	return(w);
}

/* the next three bits; a word of them is fetched only when wanted */
getbit() {
	extrn bits, nbits;
	if(nbits == 0) {
		bits = rpb();
		nbits = 12;
	}
	nbits--;
	return((bits >> (3*nbits)) & 7);
}

reloc(w, code) {
	extrn factor;
	auto l, r;
	l = (w >> 18) & 0777777;
	r = w & 0777777;
	if(code & 1) r = (r + factor) & 0777777;
	if(code & 2) l = (l + factor) & 0777777;
	return((l << 18) | r);
}

/* ---- the words of a block */

store(w) {
	extrn adr, aword, rhsum, codef, t1;
	w = w + aword;
	w = (w & 0777777000000) | ((w + rhsum) & 0777777);
	aword = rhsum = 0;
	if(codef) { if(adr < 8) t1[adr] = w; }
	else if(adr >= 041) mput(adr, w);
	adr = (adr + 1) & 0777777;
}

databk() {
	extrn adr, aword, rhsum, times, gparam, cpoint, codef, ended;
	extrn factor, offset, comloc, sd, sv, sk, sr, rf, rad, rn;
	auto code, w, key, h, flags, t, a, c2, x, g, v 2, r;
	while(1) {
		code = getbit();
		if(ended) return;
		if(code < 4) {		/* a word, moved as the bits say */
			w = rpb();
			if(ended) return;
			store(reloc(w, code));
		} else {
			w = rpb();		/* a name */
			if(ended) return;
			key = w & 0077777777777;
			if(!codef) cpoint = adr;
			h = lookup(key);
			if(code < 6) {		/* 4 its value added in, 5 taken away */
				flags = ((code & 1) << 3) | ((w >> 33) & 7) | (times << 4);
				times = 0;
				if(h == -2 || (h >= 0 && sd[h] == 2)) {
					decgen(flags, h == -2 ? (cpoint + offset) & 0777777 : sv[h], v);
					aword = aword + v[0];
					rhsum = rhsum + v[1];
				} else
					request(key, flags, adr);
			} else if(code == 6) {	/* a chain of uses */
				t = rpb();
				if(ended) return;
				a = t & 0777777;
				if(t & 0100000000000) a = (a + factor) & 0777777;
				if(h == -2) unthread(a, (cpoint + offset) & 0777777);
				else if(h >= 0 && sd[h] == 2) unthread(a, sv[h]);
				else request(key, 0100000, a);
			} else {
				c2 = getbit();
				if(ended) return;
				if(c2 == 0 || c2 == 4) {	/* its value; 4: a new one */
					x = rpb();
					if(ended) return;
					define(key, reloc(x, (w >> 33) & 7), c2 == 4);
				} else if(c2 == 1) {		/* in common */
					rhsum = rhsum + comloc;
					store(w);
				} else if(c2 == 2) {		/* a program's own name made everybody's */
					if(h >= 0) {
						g = sfind(key | 0040000000000);
						if(sd[g] == 2) patch(sr[h], sv[g]);
						else if(sd[g] == 1) {
							r = sr[h];
							while(r) { request(key | 0040000000000, rf[r], rad[r]); r = rn[r]; }
						} else {
							sk[g] = key | 0040000000000; sd[g] = sd[h]; sv[g] = sv[h]; sr[g] = sr[h];
						}
						sd[h] = 3;
					}
				} else if(c2 == 3) {		/* wanted from a library */
					if(h == -1) request(key, 0, 0);
				} else if(c2 == 5)		/* a number the next name is multiplied by */
					times = w & 01777;
				else if(c2 == 6) {		/* its value is where we are */
					gparam = 1;
					define(key, (adr + offset) & 0777777, 0);
				} else
					complain("code 77", 0);
			}
		}
	}
}

/* ---- commands to the loader */

cbegin() {
	extrn adr, codef, undef, cpoint, save, t1;
	auto i;
	save = adr;
	adr = 0;
	i = 0;
	while(i < 8) t1[i++] = 0;
	codef = undef = 1;
	cpoint = save;
	databk();
}

/* .LOP: an instruction done when the program is loaded */
lop(ins, c, d) {
	extrn kval1, kval2, sk, sd, sv, sr;
	auto op, h;
	op = (ins >> 27) & 0777;
	if(op == 0230 && d != 0) { h = c; c = h / d; d = h % d; }
	else if(op == 0220) c = c*d;
	else if(op == 0270) c = c + d;
	else if(op == 0274) c = c - d;
	else complain(".LOP of operation %o", op);
	h = sfind(kval1); sk[h] = kval1; sd[h] = 2; sv[h] = c; sr[h] = 0;
	h = sfind(kval2); sk[h] = kval2; sd[h] = 2; sv[h] = d; sr[h] = 0;
}

cend(cmd, name) {
	extrn adr, codef, undef, aword, rhsum, start, useglo, reladr;
	extrn indef, comloc, offset, gparam, skipping, flsh, cond, save, t1;
	auto d, ok;
	codef = undef = 0;
	adr = save;
	aword = rhsum = 0;
	d = t1[0];
	if(cmd == 0) { gparam = 1; define(name, d, 1); }	/* a name given a value */
	else if(cmd == 1) { if(d) start = d; }			/* where to begin */
	else if(cmd == 2) { indef = useglo = 1; reladr = adr = d & 0777777; }
	else if(cmd == 3) comloc = d;
	else if(cmd == 4) indef = useglo = 0;
	else if(cmd == 5) {					/* what follows, only if */
		ok = cond == 1 ? d < 0 : cond == 2 ? d == 0 : cond == 3 ? d <= 0 :
			cond == 4 ? 1 : cond == 5 ? d >= 0 : cond == 6 ? d != 0 : cond == 7 ? d > 0 : 0;
		if(!ok) { skipping = 1; flsh = 0; }
	} else if(cmd == 6) offset = d & 0777777;
	else if(cmd == 7) lop(d, t1[1], t1[2]);
	else complain("loader command %o", cmd);
}

/* what follows is loaded only if names are, or are not, in the table;
   for a library (lib) a name counts only while it is asked for and not
   yet defined, and it is the rest of the program that is left out */
condition(lib) {
	extrn ended, skipping, flsh, searching, sd;
	auto w, ok, done, present;
	ok = 1; done = 0;
	while(1) {
		w = rpb();
		if(ended) goto out;
		if(!done) {
			if(w < 0) {
				if(ok) done = 1;
				else ok = 1;
			}
			if(!done) {
				present = lookup(w & 0077777777777);
				present = lib ? (present != -1 && sd[present] == 1) : present != -1;
				if(present == ((w >> 34) & 1)) ok = 0;
			}
		}
	}
out:
	if(!ok) {
		if(lib) searching = 1;
		else { skipping = 1; flsh = 0; }
	}
}

/* ---- names for DDT: a program's own, as MIDAS hands them over */

ddt(name, x) {
	extrn dn, dv, ndd;
	if(ndd >= 6000) {
		complain("too many names for DDT", 0);
		exit(1);
	}
	dn[ndd] = name;
	dv[ndd++] = x;
}

/* pairs of a name and its value; the bits above the name say how the
   value is moved.  Each goes in as a local name (100000,,0). */
ddsyms() {
	extrn ended;
	auto w, x;
	while(1) {
		w = rpb();
		if(ended) return;
		x = rpb();
		if(ended) return;
		ddt((w & 0037777777777) | 0100000000000, reloc(x, (w >> 33) & 7));
	}
}

/* ---- a file */

load(fn) {
	extrn fin, tc, cks, ended, eof, nbits, adr, factor, offset, useglo, reladr;
	extrn indef, gparam, aword, rhsum, skipping, flsh, cond, sk, sd, searching;
	auto f, h, typ, name, a, i;
	if((f = open(fn, 0)) < 0) {
		printf("stink: no %s*n", fn);
		exit(1);
	}
	fin = f;
	eof = 0;
	aword = rhsum = 0;
	while(1) {
		cks = 0;
		h = gtwd();
		if(eof || h <= 0) goto out;	/* a header that is not positive ends it */
		tc = (h >> 18) & 0177;
		typ = (h >> 25) & 0177;
		cond = (h >> 32) & 7;
		nbits = 0;
		ended = 0;
		name = 0;
		if(searching) {			/* a library program nobody asked for */
			if(typ == 4) {
				a = rpb();
				if(a & 0040000000000) searching = 0;
			}
			typ = 0;
		} else if(skipping) {		/* inside what is not to be loaded */
			if(typ == 012) { flsh--; skipping = flsh >= 0; }
			else if(typ == 011 || (typ == 1 && (h & 0777777) == 5)) flsh++;
			typ = 0;
		} else if(typ == 1) cbegin();
		else if(typ == 2) { adr = h & 0777777; databk(); }
		else if(typ == 3) { adr = ((h & 0777777) + (useglo ? reladr : factor)) & 0777777; databk(); }
		else if(typ == 4) {		/* the program's name: it is over */
			a = rpb();
			ddt(a & 0037777777777, (adr << 18) | factor);	/* the program's name: where it ends,,where it begins */
			if(a & 0040000000000) factor = adr;	/* the next one goes behind it */
			i = 0;
			while(i < 8192) {
				if(sd[i] == 2 && (sk[i] & 0040000000000) == 0) sd[i] = 3;
				i++;
			}
			offset = 0;
			useglo = indef = gparam = 0;
		} else if(typ == 7) {
			name = rpb() & 0077777777777;
			cbegin();
		} else if(typ == 010) ddsyms();
		else if(typ == 011) condition(0);
		else if(typ == 5) condition(1);
		else if(typ == 012 || typ == 0) ;
		else complain("block of type %o", typ);
		while(!ended) rpb();
		if(typ == 1) cend(h & 0777777, 0);
		if(typ == 7) cend(0, name);
	}
out:
	fin = 0;
	close(f);
}

/* ---- the program out: JRST 1, blocks, and where to start */

oct12(w) {
	auto i;
	i = 12;
	while(i-- > 0) putchar('0' + ((w >> (3*i)) & 7));
	putchar('*n');
}

dump(fn) {
	extrn fout, start, ma, mw, dn, dv, ndd;
	auto f, a, n, i, s, w, h, blk 128;
	if((f = creat(fn, 0666)) < 0) {
		printf("stink: cannot write %s*n", fn);
		exit(1);
	}
	fout = f;
	oct12(0254000000001);
	a = 0;
	while(a < 01000000) {
		h = mfind(a);
		if(ma[h] == 0) a++;
		else {
			n = 0;
			while(n < 100 && a + n < 01000000) {
				h = mfind(a + n);
				if(ma[h] == 0) goto full;
				blk[n++] = mw[h];
			}
full:
			w = ((0 - n) << 18) | a;
			oct12(w);
			s = w;
			i = 0;
			while(i < n) {
				oct12(blk[i]);
				s = ((s << 1) | ((s >> 35) & 1)) + blk[i];
				i++;
			}
			oct12(s);
			a = a + n;
		}
	}
	oct12(0254000000000 | (start & 0777777));
	/* the names: all in one block, and the start once more */
	if(ndd) {
		w = ((0 - 2*ndd) << 18);
		oct12(w);
		s = w;
		i = 0;
		while(i < ndd) {
			oct12(dn[i]);
			s = ((s << 1) | ((s >> 35) & 1)) + dn[i];
			oct12(dv[i]);
			s = ((s << 1) | ((s >> 35) & 1)) + dv[i];
			i++;
		}
		oct12(s);
		oct12(0254000000000 | (start & 0777777));
	}
	fout = 1;
	close(f);
}

main() {
	extrn argv, factor, comloc, krel, kpt, kval1, kval2, sd, sk, sv, sr, errors, start;
	auto i, s 2;

	if(argv[0] < 3) {
		printf("stink out in.rel ...*n");
		exit(1);
	}
	factor = 0100;
	comloc = 050000;
	krel = sqz("$R.") | 0040000000000;
	kpt = sqz("$.") | 0040000000000;
	kval1 = sqz(".LVAL1") | 0040000000000;
	kval2 = sqz(".LVAL2") | 0040000000000;
	i = 3;
	while(i <= argv[0]) load(argv[i++]);
	i = 0;
	while(i < 8192) {
		if(sd[i] == 1) {
			unsqz(sk[i], s);
			printf("stink: %s undefined*n", s);
		}
		i++;
	}
	i = 0;
	while(i < 8192) {		/* what all the programs know */
		if(sd[i] == 2 && (sk[i] & 0040000000000) && sk[i] != krel && sk[i] != kval1 && sk[i] != kval2)
			ddt(sk[i], sv[i]);
		i++;
	}
	dump(argv[2]);
	printf("starts at %o*n", start);
	exit(errors ? 1 : 0);	/* a name nobody defined is said, and left */
}
