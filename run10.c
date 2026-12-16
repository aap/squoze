/*
 * run10 - run PDP-10 (KA10) user-mode programs on the host.
 *
 * A functional interpreter: no pulses, no panel, no I/O bus.
 * One flat 256k address space, the ACs are locations 0-17.
 * UUOs go to a C function instead of to location 40.
 *
 * Written independently of pdp10.c on purpose, so the two can
 * be compared against each other.
 */
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include <inttypes.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/stat.h>
#include <time.h>

typedef uint64_t W;
typedef __int128 I128;

#define FW  0777777777777ULL
#define RT  0777777ULL
#define LT  0777777000000ULL
#define SGN 0400000000000ULL
#define M35 0377777777777ULL

/* flags, as they sit in the left half of a PC word */
enum {
	F_OV   = 0400000,
	F_CRY0 = 0200000,
	F_CRY1 = 0100000,
	F_FOV  = 0040000,
	F_BIS  = 0020000,
	F_USER = 0010000,
	F_UIO  = 0004000,
	F_FXU  = 0000100,
	F_DCK  = 0000040,
};

W mem[01000000];
uint32_t pc;
uint32_t flags = F_USER;
uint64_t ninst;
int trace;
int testmode;		/* no traps to the host, used by the vector test */
int stopped;
int halted;		/* stopped by a HALT */
int quiet;		/* DDT reports stops itself */
volatile int stopreq;	/* set from a signal handler by DDT */
int exitcode;

int hostargc;
char **hostargv;

#define AC(n) mem[(n)&017]
#define PCWORD(p) ((W)flags<<18 | ((p)&RT))

static int64_t sx(W w) { return w&SGN ? (int64_t)w - ((int64_t)1<<36) : (int64_t)w; }
static W swap(W w) { return (w<<18 | w>>18) & FW; }

static void
die(const char *msg, W inst)
{
	fflush(stdout);
	fprintf(stderr, "?%s %012"PRIo64" at user PC %06o\n",
		msg, inst, (unsigned)((pc-1)&RT));
	stopped = 1;
	exitcode = 1;
}

/* add with carry flags */
static W
add(W a, W b, W cin)
{
	W s = a + b + cin;
	int c0 = s>>36 & 1;
	int c1 = ((a&M35) + (b&M35) + cin)>>35 & 1;
	if(c0) flags |= F_CRY0;
	if(c1) flags |= F_CRY1;
	if(c0 != c1) flags |= F_OV;
	return s & FW;
}

/*
 * Byte pointers
 */
static uint32_t
calcea(W w, W *last)
{
	uint32_t ea;
	int n = 0;
	for(;;) {
		int x = w>>18 & 017;
		ea = w & RT;
		if(x) {
			ea = (ea + mem[x]) & RT;
			if(last) *last = mem[x];
		}
		if(!(w & 020000000))
			break;
		w = mem[ea];
		if(last) *last = w;
		if(++n > 1000000) {
			die("indirect loop", w);
			break;
		}
	}
	return ea;
}

static W
ibp(W bp)
{
	int p = bp>>30 & 077;
	int s = bp>>24 & 077;
	if(p < s) {
		p = (36 - s) & 077;
		bp = bp&LT | (bp+1)&RT;
	} else
		p -= s;
	return bp & 0007777777777ULL | (W)p<<30;
}

static W bytemask(int s) { return s >= 36 ? FW : ((W)1<<s)-1; }

static W
ldb(W bp)
{
	int p = bp>>30 & 077;
	int s = bp>>24 & 077;
	uint32_t a = calcea(bp, NULL);
	if(p >= 36) return 0;
	return mem[a]>>p & bytemask(s);
}

static void
dpb(W bp, W b)
{
	int p = bp>>30 & 077;
	int s = bp>>24 & 077;
	uint32_t a = calcea(bp, NULL);
	if(p >= 36) return;
	W m = bytemask(s)<<p & FW;
	mem[a] = mem[a]&~m | b<<p&m;
}

/*
 * The Unix-like personality.
 *	SYS ac,n	(opcode 001 or 104)
 * Arguments in ac, ac+1, ac+2.  Result in ac.
 * Skips on success; on failure ac has errno and there is no skip.
 * Buffers and strings are given as byte pointers in ILDB form,
 * so any byte size works; 7 is the usual one.
 */
enum {
	SYS_EXIT, SYS_READ, SYS_WRITE, SYS_OPEN, SYS_CLOSE,
	SYS_TIME, SYS_MSLEEP, SYS_GETARG
};

static void
sys(int ac, uint32_t n)
{
	W *a = &AC(ac), *b = &AC(ac+1), *c = &AC(ac+2);
	char path[1024];
	unsigned char ch;
	int64_t r = 0;
	W i, cnt;
	int fd, fl;

	fflush(stdout);
	switch(n) {
	case SYS_EXIT:
		stopped = 1;
		exitcode = *a & 0377;
		return;

	case SYS_READ:
		cnt = *c;
		for(i = 0; i < cnt; i++) {
			r = read(*a, &ch, 1);
			if(r < 0 && errno == EINTR && i == 0 && stopreq) {
				pc = (pc-1) & RT;	/* do it again later */
				return;
			}
			if(r <= 0) break;
			*b = ibp(*b);
			dpb(*b, ch);
		}
		if(r < 0 && i == 0) goto err;
		*a = i;
		break;

	case SYS_WRITE:
		cnt = *c;
		for(i = 0; i < cnt; i++) {
			*b = ibp(*b);
			ch = ldb(*b);
			r = write(*a, &ch, 1);
			if(r <= 0) break;
		}
		if(r < 0 && i == 0) goto err;
		*a = i;
		break;

	case SYS_OPEN:
		for(i = 0; i < sizeof(path)-1; i++) {
			*a = ibp(*a);
			if((path[i] = ldb(*a)) == 0) break;
		}
		path[i] = 0;
		switch(*b & 3) {
		default: fl = O_RDONLY; break;
		case 1: fl = O_WRONLY|O_CREAT|O_TRUNC; break;
		case 2: fl = O_RDWR|O_CREAT; break;
		case 3: fl = O_WRONLY|O_CREAT|O_APPEND; break;
		}
		fd = open(path, fl, 0644);
		if(fd < 0) goto err;
		if(*b & 4)		/* something to run */
			fchmod(fd, 0755);
		*a = fd;
		break;

	case SYS_CLOSE:
		if(close(*a) < 0) goto err;
		*a = 0;
		break;

	case SYS_TIME:
		*a = (W)time(NULL) & FW;
		break;

	case SYS_MSLEEP:
		usleep((*a & 0777777) * 1000);
		break;

	case SYS_GETARG:
		if((int)*a >= hostargc) { errno = EINVAL; goto err; }
		cnt = *c;
		for(i = 0; i < cnt && hostargv[*a][i]; i++) {
			*b = ibp(*b);
			dpb(*b, hostargv[*a][i]);
		}
		*a = i;
		break;

	default:
		errno = ENOSYS;
	err:
		*a = errno;
		return;
	}
	pc = (pc+1) & RT;
}

static int
cond(int c, int64_t v)
{
	switch(c & 7) {
	case 1: return v < 0;
	case 2: return v == 0;
	case 3: return v <= 0;
	case 4: return 1;
	case 5: return v >= 0;
	case 6: return v != 0;
	case 7: return v > 0;
	}
	return 0;
}

static W
boole(int f, W a, W m)
{
	switch(f) {
	case 000: return 0;
	case 001: return a & m;
	case 002: return ~a & m & FW;
	case 003: return m;
	case 004: return a & ~m & FW;
	case 005: return a;
	case 006: return a ^ m;
	case 007: return a | m;
	case 010: return ~(a | m) & FW;
	case 011: return ~(a ^ m) & FW;
	case 012: return ~a & FW;
	case 013: return (~a | m) & FW;
	case 014: return ~m & FW;
	case 015: return (a | ~m) & FW;
	case 016: return ~(a & m) & FW;
	}
	return FW;
}

static void
shift(int op, int ac, uint32_t ea)
{
	int n = ea & 0377;
	if(ea & 0400000) n -= 0400;
	W a = AC(ac), b = AC(ac+1);
	W s;
	int i, t;

	switch(op) {
	case 0240:	/* ASH */
		s = a & SGN;
		for(i = 0; i < n; i++) {
			if(!(a & (SGN>>1)) != !s) flags |= F_OV;
			a = s | a<<1 & M35;
		}
		for(i = 0; i > n; i--)
			a = s | a>>1;
		break;
	case 0241:	/* ROT */
		for(i = 0; i < n; i++) a = (a<<1 | a>>35) & FW;
		for(i = 0; i > n; i--) a = (a>>1 | a<<35) & FW;
		break;
	case 0242:	/* LSH */
		for(i = 0; i < n; i++) a = a<<1 & FW;
		for(i = 0; i > n; i--) a >>= 1;
		break;
	case 0244:	/* ASHC */
		if(n == 0) break;
		s = a & SGN;
		a &= M35; b &= M35;
		for(i = 0; i < n; i++) {
			if(!(a & (SGN>>1)) != !s) flags |= F_OV;
			a = (a<<1 | b>>34) & M35;
			b = b<<1 & M35;
		}
		for(i = 0; i > n; i--) {
			b = (b>>1 | a<<34) & M35;
			a = a>>1 | (s ? SGN>>1 : 0);
		}
		a |= s; b |= s;
		break;
	case 0245:	/* ROTC */
		for(i = 0; i < n; i++) {
			t = a>>35;
			a = (a<<1 | b>>35) & FW;
			b = (b<<1 | t) & FW;
		}
		for(i = 0; i > n; i--) {
			t = b & 1;
			b = (b>>1 | a<<35) & FW;
			a = a>>1 | (W)t<<35;
		}
		break;
	case 0246:	/* LSHC */
		for(i = 0; i < n; i++) {
			a = (a<<1 | b>>35) & FW;
			b = b<<1 & FW;
		}
		for(i = 0; i > n; i--) {
			b = (b>>1 | a<<35) & FW;
			a >>= 1;
		}
		break;
	}
	AC(ac) = a;
	if(op & 4) AC(ac+1) = b;
}

/* returns 1 if results are to be stored */
static int
muldiv(int op, W a, W a1, W m, W *r, W *r1)
{
	I128 p, q, rem, d;
	int64_t sa = sx(a), sm = sx(m);

	/* The multiplier can't hold +2^35, and -2^35 in the AC comes out
	 * as that: the real machine (the Verilog says so too) loses the sign. */
	if((op & 0770) == 0220 && a == SGN)
		sa = (int64_t)1<<35;
	switch(op & 0774) {
	case 0220:	/* IMUL */
		p = (I128)sa * sm;
		if(p < -((I128)1<<35) || p >= ((I128)1<<35))
			flags |= F_OV;
		*r = (W)p & M35 | (p < 0 ? SGN : 0);
		return 1;
	case 0224:	/* MUL */
		p = (I128)sa * sm;
		if(a == SGN && m & SGN)		/* +2^35 times something negative */
			flags |= F_OV;
		*r = (W)(p>>35) & FW;
		*r1 = (W)p & M35 | *r & SGN;
		return 1;
	case 0230:	/* IDIV */
		/* same rule as DIV with a one word dividend:
		 * -2^35 can't be divided by 1 or -1 */
		if(m == 0 || a == SGN && (m == 1 || m == FW)) {
			flags |= F_OV|F_DCK;
			return 0;
		}
		*r = (W)(sa / sm) & FW;
		*r1 = (W)(sa % sm) & FW;
		return 1;
	case 0234:	/* DIV */
		d = (I128)sa * ((I128)1<<35) + (a1 & M35);
		if(m == 0 || (d < 0 ? -d : d)>>35 >= (sm < 0 ? -(I128)sm : sm)) {
			flags |= F_OV|F_DCK;
			return 0;
		}
		q = d / sm;
		rem = d % sm;
		*r = (W)q & FW;
		*r1 = (W)rem & FW;
		return 1;
	}
	return 0;
}

/*
 * Floating point.  A number is sign, 8 bits of excess-200 exponent and
 * 27 bits of fraction; a negative number is the two's complement of the
 * whole word.  Work is done on the fraction as a signed integer with 34
 * more bits below it, the way AR and MQ hold it in the machine.
 */
#define FRAC 0777777777ULL
#define FONE ((I128)1<<61)		/* 1.0 as a working fraction */
#define FLSB ((I128)1<<34)		/* the last bit that is kept */
#define FLOW (FLSB-1)

static void
fpunpack(W w, int *e, I128 *f)
{
	if(w & SGN) {
		*e = ~w>>27 & 0377;
		*f = (I128)(w & FRAC) - (1<<27);
	} else {
		*e = w>>27 & 0377;
		*f = w & FRAC;
	}
}

/* Normalize (unless nonorm), round if asked, set the flags and make
 * the word.  *low gets the next 27 bits as a positive number with an
 * exponent 27 smaller, the second word of the long forms. */
static W
fppack(I128 s, int e, int round, int nonorm, W *low)
{
	I128 f;
	W w, l;
	int hold;

	if(low) *low = 0;
	if(s == 0)
		return 0;
	if(s >= FONE || s < -FONE) {
		s >>= 1;
		e++;
	}
	/* Whether a bad exponent is too big or too small is decided
	 * here, before normalizing: 200-577 can only get too big. */
	hold = (e>>8 ^ e>>7) & 1;
	if(nonorm == 2)			/* FSC: 600-777 is too small */
		nonorm = 0, hold = e & 0200 ? 0 : -1;
	if(nonorm == 3)			/* FDV knows */
		nonorm = 0, hold = -2;
	if(!nonorm)
		while(s != -(FONE>>1) && (s>>60 & 1) == (s < 0)) {
			s <<= 1;
			e--;
		}
	if(!nonorm && s < 0 && (s>>34 & FRAC) == 0) {	/* -1 is written as -1/2 times two */
		s >>= 1;
		e++;
	}
	if(round && s & FLSB>>1) {
		/* an exact half goes away from zero */
		if(s >= 0 || (s & FLOW) != FLSB>>1)
			s += FLSB;
		s &= ~FLOW;
		if(s >= FONE) {
			s >>= 1;
			e++;
		}
	}
	/* the exponent is kept in nine bits: 400-577 is too big,
	 * 600-777 is taken for negative, too small */
	if(hold == -1) hold = !(e & 0200);
	if(hold == -2) hold = e >= 0;
	if(e & 0400) flags |= hold ? F_OV|F_FOV : F_OV|F_FOV|F_FXU;
	f = s >> 34;
	if(nonorm && (f & FRAC) == 0)
		return 0;
	if(f < 0) w = SGN | (W)(~e & 0377)<<27 | (W)f & FRAC;
	else w = (W)(e & 0377)<<27 | (W)f;
	l = (W)(s & FLOW) >> 7;
	if(low && l && !((e-27) & 0400))
		*low = (W)((e-27) & 0377)<<27 | l;
	return w;
}

static W
fpadd(W a, W b, int round, int nonorm, W *low)
{
	int ea, eb, d;
	I128 x, y, t;

	fpunpack(a, &ea, &x);
	fpunpack(b, &eb, &y);
	if(ea < eb) {
		t = x; x = y; y = t;
		d = ea; ea = eb; eb = d;
	}
	d = ea - eb;
	x <<= 34;
	y <<= 34;
	y = d > 64 ? 0 : y >> d;	/* the smaller one moves right */
	return fppack(x + y, ea, round, nonorm, low);
}

/* 13x and 14x-17x.  Returns 0 if the opcode is not floating point. */
static int
fp(int op, int ac, uint32_t ea)
{
	W a, b, r, low;
	int e1, e2, n, mode, round, neg;
	I128 f1, f2, q, num;

	a = AC(ac);
	switch(op) {
	case 0130:	/* UFA */
		AC(ac+1) = fpadd(a, mem[ea], 0, 1, NULL);
		return 1;
	case 0131:	/* DFN */
		b = mem[ea];
		low = -b & FRAC;
		mem[ea] = b & ~FRAC | low;
		AC(ac) = (~a + (low == 0)) & FW;
		return 1;
	case 0132:	/* FSC */
		n = ea & 0377;
		if(ea & 0400000) n -= 0400;
		fpunpack(a, &e1, &f1);
		AC(ac) = fppack(f1<<34, e1 + n, 0, 2, NULL);
		return 1;
	}
	if(op < 0140 || op > 0177)
		return 0;

	mode = op & 3;
	round = op & 4;
	b = round && mode == 1 ? (W)ea<<18 : mem[ea];
	low = 0;
	switch(op & 070) {
	case 050:	/* FSB */
		b = -b & FW;
	case 040:	/* FAD */
		r = fpadd(a, b, round, 0, &low);
		break;
	case 060:	/* FMP */
		fpunpack(a, &e1, &f1);
		fpunpack(b, &e2, &f2);
		r = fppack(f1 * f2 << 7, e1 + e2 - 0200, round, 0, &low);
		break;
	default:	/* FDV */
		fpunpack(a, &e1, &f1);
		fpunpack(b, &e2, &f2);
		neg = (f1 < 0) != (f2 < 0);
		if(f1 < 0) f1 = -f1;
		if(f2 < 0) f2 = -f2;
		num = f1 << 27;
		if(!round && mode == 1) {	/* FDVL: two words of dividend */
			num = (I128)sx(a & SGN ? a | 0377000000000ULL : a & ~0377000000000ULL) << 27;
			num += AC(ac+1) & FRAC;
			if(num < 0) num = -num;
		}
		if(num == 0)			/* nothing to do, and nothing is done */
			return 1;
		if(f2 == 0 || num >= f2 << 28) {
			flags |= F_OV|F_FOV|F_DCK;
			return 1;
		}
		n = e1 - e2 + 0200;
		if(num >= f2 << 27) {
			num >>= 1;
			n++;
		}
		q = (num << 1) / f2;		/* one bit more, to round with */
		if(round) q++;
		q >>= 1;
		if(!round && mode == 1) {	/* the remainder */
			I128 rem = num - q * f2;
			low = 0;
			e2 = e1 - 27 + (n - (e1 - e2 + 0200));
			if(rem && !(e2 & 0400)) {
				if(a & SGN) rem = -rem;
				low = fppack(rem << 34, e2, 0, 1, NULL);
			}
		}
		r = fppack((neg ? -q : q) << 34, n, 0, 3, NULL);
		break;
	}
	if(mode >= 2) mem[ea] = r;
	if(mode != 2) AC(ac) = r;
	if(!round && mode == 1) AC(ac+1) = low;
	return 1;
}

void
exec(W inst)
{
	int op, ac, mode, t;
	uint32_t ea, a;
	W lastw, src, dst, r, r1, mask, half;

again:
	if(stopped) return;
	op = inst>>27 & 0777;
	ac = inst>>23 & 017;
	lastw = inst;
	ea = calcea(inst, &lastw);
	mode = op & 3;

	if(trace)
		fprintf(stderr, "%06o  %012"PRIo64"  ea %06o  ac%02o/%012"PRIo64"  fl %06o\n",
			(unsigned)((pc-1)&RT), inst, ea, ac, AC(ac), flags);

	switch(op >> 6) {
	case 0:
		if(!testmode && (op == 001)) { sys(ac, ea); return; }
		if(op >= 001 && op <= 037) {
			/* LUUO, the real thing */
			mem[040] = (W)op<<27 | (W)ac<<23 | ea;
			inst = mem[041];
			goto again;
		}
		die("illegal UUO", inst);
		return;

	case 1:
		switch(op) {
		case 0104:
			if(!testmode) { sys(ac, ea); return; }
			break;
		case 0133:	/* IBP */
			mem[ea] = ibp(mem[ea]);
			return;
		case 0134:	/* ILDB */
			mem[ea] = ibp(mem[ea]);
		case 0135:	/* LDB */
			AC(ac) = ldb(mem[ea]);
			return;
		case 0136:	/* IDPB */
			mem[ea] = ibp(mem[ea]);
		case 0137:	/* DPB */
			dpb(mem[ea], AC(ac));
			return;
		}
		if(!fp(op, ac, ea))
			die("unassigned opcode", inst);
		return;

	case 2:
		switch(op & 0770) {
		case 0200:	/* MOVE MOVS */
		case 0210:	/* MOVN MOVM */
			src = mode == 1 ? ea : mode == 2 ? AC(ac) : mem[ea];
			switch(op & 014) {
			case 004: src = swap(src); break;
			case 014: if(!(src & SGN)) break;
			case 010: src = add(~src & FW, 0, 1); break;
			}
			if(mode >= 2) mem[ea] = src;
			if(mode < 2 || mode == 3 && ac) AC(ac) = src;
			return;

		case 0220:	/* IMUL MUL */
		case 0230:	/* IDIV DIV */
			src = mode == 1 ? ea : mem[ea];
			r = r1 = 0;
			if(!muldiv(op, AC(ac), AC(ac+1), src, &r, &r1))
				return;
			if(mode >= 2) mem[ea] = r;
			if(mode != 2) {
				AC(ac) = r;
				if((op & 0774) != 0220) AC(ac+1) = r1;
			}
			return;

		case 0240:
			if(op == 0243) {	/* JFFO */
				if(AC(ac) == 0) { AC(ac+1) = 0; return; }
				for(t = 0, r = AC(ac); !(r & SGN); r <<= 1) t++;
				AC(ac+1) = t;
				pc = ea;
				return;
			}
			if(op == 0247) break;
			shift(op, ac, ea);
			return;

		case 0250:
			switch(op) {
			case 0250:	/* EXCH */
				r = AC(ac); AC(ac) = mem[ea]; mem[ea] = r;
				return;
			case 0251:	/* BLT */
				r = AC(ac);
				a = r>>18;
				t = r & RT;
				for(;;) {
					mem[t] = mem[a];
					if((uint32_t)t >= ea) break;
					a = (a+1) & RT;
					t = (t+1) & RT;
				}
				return;
			case 0252:	/* AOBJP */
			case 0253:	/* AOBJN */
				r = AC(ac) = (AC(ac) + 01000001) & FW;
				if(!(r & SGN) == !(op & 1)) pc = ea;
				return;
			case 0254:	/* JRST */
				if(ac & 014) {
					if(ac & 010) die("JRST 10, in user mode", inst);
					else {
						fflush(stdout);
						if(!quiet)
							fprintf(stderr, "HALT at user PC %06o\n", (unsigned)((pc-1)&RT));
						stopped = halted = 1;
						pc = ea;	/* where CONTINUE goes on */
					}
					return;
				}
				if(ac & 2)
					flags = (lastw>>18) & ~F_UIO | flags&F_UIO | F_USER;
				pc = ea;
				return;
			case 0255:	/* JFCL */
				t = ac<<14;	/* 10 -> OV, 4 -> CRY0, ... */
				if(flags & t) {
					flags &= ~t;
					pc = ea;
				}
				return;
			case 0256:	/* XCT */
				inst = mem[ea];
				goto again;
			case 0257:
				return;
			}
			break;

		case 0260:
			switch(op) {
			case 0260:	/* PUSHJ */
				r = AC(ac) = (AC(ac) + 01000001) & FW;
				mem[r & RT] = PCWORD(pc);
				flags &= ~F_BIS;
				pc = ea;
				return;
			case 0261:	/* PUSH */
				src = mem[ea];
				r = AC(ac) = (AC(ac) + 01000001) & FW;
				mem[r & RT] = src;
				return;
			case 0262:	/* POP */
				r = AC(ac);
				mem[ea] = mem[r & RT];
				AC(ac) = (r + 0777776777777ULL) & FW;
				return;
			case 0263:	/* POPJ */
				r = AC(ac);
				pc = mem[r & RT] & RT;
				AC(ac) = (r + 0777776777777ULL) & FW;
				return;
			case 0264:	/* JSR */
				mem[ea] = PCWORD(pc);
				flags &= ~F_BIS;
				pc = (ea+1) & RT;
				return;
			case 0265:	/* JSP */
				AC(ac) = PCWORD(pc);
				flags &= ~F_BIS;
				pc = ea;
				return;
			case 0266:	/* JSA */
				mem[ea] = AC(ac);
				AC(ac) = (W)ea<<18 | pc;
				pc = (ea+1) & RT;
				return;
			case 0267:	/* JRA */
				AC(ac) = mem[AC(ac)>>18];
				pc = ea;
				return;
			}
			break;

		case 0270:	/* ADD SUB */
			src = mode == 1 ? ea : mem[ea];
			if(op & 4) r = add(AC(ac), ~src & FW, 1);
			else r = add(AC(ac), src, 0);
			if(mode >= 2) mem[ea] = r;
			if(mode != 2) AC(ac) = r;
			return;
		}
		break;

	case 3:
		switch(op & 0770) {
		case 0300:	/* CAI */
		case 0310:	/* CAM */
			src = op & 010 ? mem[ea] : ea;
			if(cond(op, sx(AC(ac)) < sx(src) ? -1 : AC(ac) != src))
				pc = (pc+1) & RT;
			return;
		case 0320:	/* JUMP */
			if(cond(op, sx(AC(ac)))) pc = ea;
			return;
		case 0330:	/* SKIP */
			r = mem[ea];
			if(ac) AC(ac) = r;
			if(cond(op, sx(r))) pc = (pc+1) & RT;
			return;
		case 0340:	/* AOJ */
		case 0360:	/* SOJ */
			r = AC(ac) = add(AC(ac), op & 020 ? FW : 1, 0);
			if(cond(op, sx(r))) pc = ea;
			return;
		case 0350:	/* AOS */
		case 0370:	/* SOS */
			r = mem[ea] = add(mem[ea], op & 020 ? FW : 1, 0);
			if(ac) AC(ac) = r;
			if(cond(op, sx(r))) pc = (pc+1) & RT;
			return;
		}
		break;

	case 4:		/* Boole */
		src = mode == 1 ? ea : mem[ea];
		r = boole(op>>2 & 017, AC(ac), src);
		if(mode >= 2) mem[ea] = r;
		if(mode != 2) AC(ac) = r;
		return;

	case 5:		/* half words */
		src = mode == 1 ? ea : mode == 2 ? AC(ac) : mem[ea];
		dst = mode < 2 ? AC(ac) : mem[ea];
		if(op & 040)
			half = op & 4 ? src>>18 : src & RT;
		else
			half = op & 4 ? src & RT : src>>18;
		switch(op & 030) {
		case 000: break;
		case 010: dst = 0; break;
		case 020: dst = FW; break;
		case 030: dst = half & 0400000 ? FW : 0; break;
		}
		if(op & 040) r = dst&LT | half;
		else r = half<<18 | dst&RT;
		if(mode >= 2) mem[ea] = r;
		if(mode < 2 || mode == 3 && ac) AC(ac) = r;
		return;

	case 6:		/* tests */
		mask = op & 010 ? mem[ea] : ea;
		if(op & 1) mask = swap(mask);
		r = AC(ac);
		switch(op & 060) {
		case 020: AC(ac) = r & ~mask; break;
		case 040: AC(ac) = r ^ mask; break;
		case 060: AC(ac) = r | mask; break;
		}
		switch(op & 6) {
		case 2: if(r & mask) return; break;
		case 4: break;
		case 6: if(!(r & mask)) return; break;
		default: return;
		}
		pc = (pc+1) & RT;
		return;

	case 7:
		die("I/O instruction in user mode", inst);
		return;
	}
	die("unassigned opcode", inst);
}

/*
 * Loading
 */
static int
loadsav(FILE *f)
{
	unsigned char b[5];
	W w;
	int64_t n = 0;
	uint32_t a = 0;
	int start = -1;

	/* Two ways to put 36 bits into five bytes.  ld6 writes 7,7,7,7,8;
	 * the Lisp assembler writes 8,8,8,8,4.  The first word is negative,
	 * so its first byte tells them apart. */
	int dense = -1;

	while(fread(b, 1, 5, f) == 5) {
		if(dense < 0) dense = b[0] >> 7;
		if(dense)
			w = (W)b[0]<<28 | (W)b[1]<<20 | (W)b[2]<<12 |
			    (W)b[3]<<4 | b[4]&017;
		else
			w = (W)(b[0]&0177)<<29 | (W)(b[1]&0177)<<22 |
			    (W)(b[2]&0177)<<15 | (W)(b[3]&0177)<<8 |
			    (W)(b[4]&0177)<<1 | b[4]>>7;
		if(n < 0) {
			a = (a+1) & RT;
			mem[a] = w;
			n++;
		} else if(w & SGN) {
			n = sx(w)>>18;
			a = w & RT;
		} else {
			start = w & RT;
			break;
		}
	}
	return start;
}

static int
loadoct(FILE *f)
{
	char line[256];
	unsigned a, start = 0;
	W w;
	while(fgets(line, sizeof line, f)) {
		if(line[0] == 'd' && sscanf(line+1, "%o %"SCNo64, &a, &w) == 2)
			mem[a & RT] = w & FW;
		else if(line[0] == 'g') {
			sscanf(line+1, "%o", &start);
			break;
		}
	}
	return start;
}

/*
 * Vector test: each input line is
 *	inst ac5 ac6 m200 m300 flags
 * and one instruction is executed at 100.
 */
static void
vectest(FILE *f)
{
	W inst, a5, a6, m2, m3;
	unsigned fl;
	testmode = 1;
	while(fscanf(f, "%"SCNo64" %"SCNo64" %"SCNo64" %"SCNo64" %"SCNo64" %o",
			&inst, &a5, &a6, &m2, &m3, &fl) == 6) {
		memset(mem, 0, 01000 * sizeof(W));
		mem[5] = a5; mem[6] = a6;
		mem[0200] = m2; mem[0300] = m3;
		mem[0100] = inst;
		flags = fl;
		pc = 0101;
		stopped = 0;
		exec(inst);
		printf("%012"PRIo64" %012"PRIo64" %012"PRIo64" %012"PRIo64" %012"PRIo64" %06o %06o\n",
			mem[5], mem[6], mem[0200], mem[0300], mem[0301],
			pc, flags);
	}
}

/* returns the start address, -1 if there is none */
int
loadfile(const char *path)
{
	FILE *f;
	int start, c;
	size_t n;

	f = fopen(path, "rb");
	if(f == NULL) {
		perror(path);
		return -1;
	}
	c = getc(f);
	if(c == '#')		/* #!/usr/bin/env run10, and the program behind it */
		while(c = getc(f), c != EOF && c != '\n');
	else
		ungetc(c, f);
	n = strlen(path);
	if(n > 4 && strcmp(path+n-4, ".oct") == 0)
		start = loadoct(f);
	else {
		c = getc(f);
		ungetc(c, f);
		start = c == 'd' ? loadoct(f) : loadsav(f);
	}
	fclose(f);
	return start;
}

int ddtmain(int argc, char *argv[]);
static int dump;

int
main(int argc, char *argv[])
{
	int start;
	char *p;

	/* run10 -d prog, or called by the name ddt: the debugger */
	p = strrchr(argv[0], '/');
	p = p ? p+1 : argv[0];
	if(strcmp(p, "ddt") == 0)
		return ddtmain(argc, argv);
	if(argc > 1 && strcmp(argv[1], "-d") == 0)
		return ddtmain(argc-1, argv+1);

	while(argc > 1 && argv[1][0] == '-') {
		if(strcmp(argv[1], "-t") == 0) trace = 1;
		else if(strcmp(argv[1], "-D") == 0) dump = 1;
		else if(strcmp(argv[1], "-T") == 0) {
			vectest(stdin);
			return 0;
		} else goto usage;
		argc--; argv++;
	}
	if(argc < 2) {
	usage:
		fprintf(stderr, "usage: run10 [-t] prog [args]\n"
				"       run10 -d [prog [args]]	DDT; also as ddt\n"
				"       run10 -T <vectors\n");
		return 2;
	}
	hostargc = argc-1;
	hostargv = argv+1;

	start = loadfile(argv[1]);
	if(start < 0) {
		fprintf(stderr, "%s: can't load\n", argv[1]);
		return 2;
	}

	if(dump) {	/* the loaded program as "address word" lines, for other machines */
		int i;
		for(i = 0; i < 01000000; i++)
			if(mem[i]) printf("%o %llo\n", i, (unsigned long long)mem[i]);
		printf("start %o\n", start);
		return 0;
	}
	pc = start;
	while(!stopped) {
		W inst = mem[pc];
		pc = (pc+1) & RT;
		ninst++;
		exec(inst);
	}
	fflush(stdout);
	if(trace)
		fprintf(stderr, "%"PRIu64" instructions\n", ninst);
	return exitcode;
}
