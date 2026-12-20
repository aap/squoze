/*
 * lds1.c: a behavioural model of the Evans & Sutherland LDS-1 (1969), the
 * first hardware transform-clip-divide pipeline, attached to a PDP-10.
 *
 * The LDS-1 is an autonomous display processor on the PDP-10's memory port:
 * it fetches its own instructions and coordinates from core, transforms them
 * in the Matrix Multiplier, clips them in the Clipping Divider, divides for
 * perspective and the window-to-viewport map, and drives a calligraphic
 * scope.  Here the host is run10 and memory is run10's mem[]: cycle stealing
 * with the cycles free.  The scope is a stream of (move, draw, point) events
 * written in the Geometry Engine's screen-space word format, so geview and
 * gegs can show it.
 *
 * The model follows docs/ARCHITECTURE.md, which was distilled from the Nov
 * 1970 reference manual and the clipping divider maintenance manual; section
 * numbers in comments refer to it.  The channel control is modelled at the
 * instruction level, the matrix multiplier at the arithmetic level (18-bit
 * fractions, products rounded to 17 bits, 20-bit sums), and the clipper at
 * the level of its mathematical effect: midpoint bisection on the window
 * edges, round toward zero, then the ratio-and-proportion mapping to the
 * viewport.  Not modelled: interrupts (run10 has none), the memory mapper,
 * SBKL/tablet/lorgnette, the corner and angle counts, the hardware character
 * generator and the MEF/dashed-line options.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include "lds1.h"

#define RT 0777777u
#define H18(w) ((uint32_t)((w) >> 18) & RT)
#define L18(w) ((uint32_t)(w) & RT)
#define SX18(h) ((int32_t)(((h) & RT) ^ 0400000) - 0400000)
#define SX20(v) ((int32_t)((((uint32_t)(v)) & 0xfffff) ^ 0x80000) - 0x80000)
#define XWD(a, b) (((W)((a) & RT) << 18) | ((b) & RT))

static int ltrace;

/* channel control registers (3.1) */
enum { RAR, WAR, PC, SP, P1, P2, DSP, UR, RCR, WCR, DIR, RSR, SR, MAR, R16, NEXT };
#define R(n) (L.r[n])
#define INC(n) (L.r[n] = (L.r[n] + 1) & RT)
#define DEC(n) (L.r[n] = (L.r[n] - 1) & RT)

/* modes */
enum { PROG = 1, PEEL = 2 };

/* drawing actions (3.9) */
enum { ACT_SET, ACT_TO, ACT_FROM, ACT_DOT, ACT_BOX };
/* manners */
enum { MAN_ABS, MAN_REL, MAN_SA, MAN_SR };

/* SR bits as masks in the 18-bit register: condition c lives at bit 18+c */
#define SRBIT(c) (1u << (17 - (c)))
enum { C_RCRN = 010, C_WCRN = 011, C_HITF = 012, C_AICF = 013, C_STOPF = 017 };

typedef struct { int32_t c[4]; } Vec;	/* [X Zx Y Zy] = [L R B T] (5.1) */

static struct {
	uint32_t r[16];
	int mode, exeq, rept;
	int priv;		/* instruction came by DATAO */
	int grace;		/* one instruction after RESUME before conditions stop us again */
	/* stop flip-flops (7.3) */
	int iostop, progstop, hitstop, wcrstop, selstop;
	int stopint, alarmint, mapint, pi;
	/* DIR functions (3.2, Nov 1970) */
	int mma, no, d3, dt, soh, sowcr;
	/* character string interpreter (3.12) */
	W chr; int ptr, size, base, chfetch;
	/* matrix multiplier (4) */
	int32_t m[16][4];
	int moc, mom, tm, mcurve; int32_t q;
	/* clipping divider (5) */
	Vec save, view, wind, inst;
	W name;
	int stos, stom, ztos, ptom, ntom, curve, mef, dl, selfx, selfy;
	int hitcount, edgecount, cornercount, ang[4];
	uint32_t sel, permit, intens;
	int agree; int32_t beamx, beamy;
	/* the console (7.8) */
	int tabx, taby, tabs; double tabnext;
	int knob[8], sw, lights;
	/* time, in microseconds of 1970 */
	double t;
} L;

static int drawn, framed;
static double nextframe;


/* ------------------------------------------------------------------ memory */

/* the host (lds1.h) */
static Lds1Host H;
static W *mem;			/* lds1_attach's memory array */

static W memread(void *h, uint32_t a) { (void)h; return mem ? mem[a & RT] : 0; }
static void memwrite(void *h, uint32_t a, W w) { (void)h; if (mem) mem[a & RT] = w & 0777777777777ULL; }

void lds1_host(const Lds1Host *host) { H = *host; }
void lds1_attach(W *m) { mem = m; if (!H.read) { H.read = memread; H.write = memwrite; } }

static W rd(uint32_t a) { R(MAR) = a & RT; return H.read ? H.read(H.h, a & RT) & 0777777777777ULL : 0; }
static void wr(uint32_t a, W w) { R(MAR) = a & RT; if (H.write) H.write(H.h, a & RT, w & 0777777777777ULL); }

/* a word written by the clipper or matrix multiplier: WAR, WCR (5.7) */
static void wrout(W w)
{
	if (ltrace) fprintf(stderr, "  out %06o: %012llo\n", R(WAR), (unsigned long long)w);
	wr(R(WAR), w); INC(WAR); INC(WCR);
	if (L.sowcr && !(R(WCR) & 0400000)) L.wcrstop = 1;
}

/* ------------------------------------------------------------------ scope */

/* The scope is 12 bits each way, and wraps.  Lines and points go to the
 * host; a refresh display has no frames, but the host is told every 1/30 s
 * of display time so that a raster viewer can present. */
static int beamx, beamy;

static void scope_vertex(int code, int x, int y, int z)
{
	int sx = ((x & 07777) ^ 04000) - 04000;
	int sy = ((y & 07777) ^ 04000) - 04000;
	if (code == 17 && H.line) H.line(H.h, beamx, beamy, sx, sy, z);
	else if (code == 18 && H.point) H.point(H.h, sx, sy, z);
	beamx = sx; beamy = sy;
	drawn = 1;
}

static void scope_move(int x, int y, int z) { scope_vertex(16, x, y, z); }
static void scope_draw(int x, int y, int z) { scope_vertex(17, x, y, z); }
static void scope_point(int x, int y, int z) { scope_vertex(18, x, y, z); }

void lds1_present(void)
{
	if (!drawn) return;
	if (H.refresh) H.refresh(H.h);
	drawn = 0; framed++;
}

/* --------------------------------------------------- the interrupt line (7.6) */

static int stoppedp(void);
static int piup;

/* "stop" covers I/O stop, program stop, hit stop, WCR stop and the scope
 * select violation; alarms and map violations never happen here */
static void updatepi(void)
{
	int up = L.stopint && stoppedp() && L.pi;
	if (up != piup) {
		piup = up;
		if (ltrace) fprintf(stderr, "lds1: interrupt line %s, channel %d\n", up ? "up" : "down", L.pi);
		if (H.pi) H.pi(H.h, L.pi, up);
	}
}

int lds1_interrupting(void) { return piup; }

/* ------------------------------------------------------------- conditions */

static int32_t sx18r(int n) { return SX18(R(n)); }

static int cond(int c)
{
	switch (c) {
	case C_RCRN: return sx18r(RCR) < -1;
	case C_WCRN: return sx18r(WCR) < -1;
	default: return (R(SR) >> (17 - c)) & 1;
	}
}

static void setcond(int c, int v)
{
	if (c == C_RCRN || c == C_WCRN) { if (v) INC(c == C_RCRN ? RCR : WCR); return; }
	if (v) R(SR) |= SRBIT(c); else R(SR) &= ~SRBIT(c);
}

static void sethit(void)
{
	R(SR) |= SRBIT(C_HITF);
	if (L.soh) L.hitstop = 1;
}

/* --------------------------------------------------------- the clipper (5) */

static Vec vadd(Vec a, Vec b) { Vec r; int i; for (i = 0; i < 4; i++) r.c[i] = SX20(a.c[i] + b.c[i]); return r; }
static Vec vsub(Vec a, Vec b) { Vec r; int i; for (i = 0; i < 4; i++) r.c[i] = SX20(a.c[i] - b.c[i]); return r; }
static Vec vneg(Vec a) { Vec r; int i; for (i = 0; i < 4; i++) r.c[i] = SX20(-a.c[i]); return r; }
static int veq(Vec a, Vec b) { return memcmp(a.c, b.c, sizeof a.c) == 0; }

/* the half sum, rounded toward zero as the hardware's autoround does (5.4) */
static Vec vhalf(Vec a, Vec b)
{
	Vec r; int i;
	for (i = 0; i < 4; i++) {
		int32_t s = a.c[i] + b.c[i];
		r.c[i] = s / 2;		/* C division truncates toward zero */
	}
	return r;
}

/* window-edge coordinates (5.5 EDGE): e[0],e[2] must be >= 0, e[1],e[3] <= 0 */
static void edges(Vec p, int32_t e[4])
{
	if (L.d3) {
		e[0] = p.c[0] + p.c[1]; e[1] = p.c[0] - p.c[1] - 1;	/* X + Zx, X - Zx - 1 */
		e[2] = p.c[2] + p.c[3]; e[3] = p.c[2] - p.c[3] - 1;	/* Y + Zy, Y - Zy - 1 */
	} else {
		e[0] = p.c[0] - L.wind.c[0]; e[1] = p.c[0] - L.wind.c[1];
		e[2] = p.c[2] - L.wind.c[2]; e[3] = p.c[2] - L.wind.c[3];
	}
}

static unsigned outcode(Vec p)
{
	int32_t e[4]; unsigned o = 0;
	edges(p, e);
	if (e[0] < 0) o |= 1;
	if (e[1] > 0) o |= 2;
	if (e[2] < 0) o |= 4;
	if (e[3] > 0) o |= 8;
	return o;
}

/* Midpoint clipping (5.5 CLIP): move *a, which is outside, along the segment
 * toward b until it lies on the window boundary.  Returns 0 when the search
 * finds the line invisible (CLIP REJ), the number of iterations otherwise. */
static int bisect(Vec *a, Vec b)
{
	Vec lo = *a, hi = b;
	unsigned olo = outcode(lo), ob = outcode(b), om;
	int n;
	for (n = 1; n <= 24; n++) {
		Vec mid = vhalf(lo, hi);
		if (veq(mid, lo) || veq(mid, hi)) break;
		om = outcode(mid);
		if (om == 0) hi = mid;
		else if ((om & olo) && (om & ob)) return 0;	/* off on P's side on one edge, N's on another */
		else if (om & olo) { lo = mid; olo = om; }
		else hi = mid;
	}
	if (outcode(hi)) return 0;
	*a = hi;
	return n;
}

/* the window-to-viewport mapping with the perspective division (5.5 DIVI) */
static int32_t divmap(int32_t x, int32_t z, int32_t wl, int32_t wr, int32_t vl, int32_t vr)
{
	int64_t num, den;
	if (L.d3) { num = (int64_t)(x + z) * (vr - vl); den = 2 * (int64_t)z + 1; }
	else { num = (int64_t)(x - wl) * (vr - vl); den = wr - wl; }
	if (den == 0) return vl;
	/* round to nearest; the hardware bisects the viewport interval, exact to the scope */
	if ((num < 0) != (den < 0)) return vl - (int32_t)((-num + den / 2) / den);
	return vl + (int32_t)((num + den / 2) / den);
}

static void tosope(Vec p, int32_t *sx, int32_t *sy)
{
	*sx = divmap(p.c[0], p.c[1], L.wind.c[0], L.wind.c[1], L.view.c[0], L.view.c[1]);
	*sy = divmap(p.c[2], p.c[3], L.wind.c[2], L.wind.c[3], L.view.c[2], L.view.c[3]);
}

static int zvalue(Vec p)
{
	if (L.ztos) return (p.c[1] >> 8) & 0xfff;	/* depth cueing: the clipped Z */
	return L.intens & 0xfff;			/* 0 brightest, 7777 dimmest */
}

static void pagetomem(Vec p)
{
	wrout(XWD(p.c[0], p.c[2]));
	if (L.d3) wrout(XWD(p.c[1], p.c[3]));
}

/* one visible line segment from p to n, both already inside */
static void emit_line(Vec p, Vec n, int nclipped)
{
	int32_t px, py, nx, ny;
	if (L.ptom) { pagetomem(p); pagetomem(n); }
	if (L.ntom) wrout(L.name);
	tosope(p, &px, &py); tosope(n, &nx, &ny);
	if (L.stom) { wrout(XWD(px, py)); wrout(XWD(nx, ny)); }
	if (L.stos && (L.sel & L.permit)) {
		if (!L.agree || px != L.beamx || py != L.beamy) scope_move(px, py, zvalue(p));
		scope_draw(nx, ny, zvalue(n));
		L.t += 5 + 45.0 * (abs(nx - px) > abs(ny - py) ? abs(nx - px) : abs(ny - py)) / 8192;
	}
	L.agree = !nclipped; L.beamx = nx; L.beamy = ny;
}

static void clipline(Vec p, Vec n)
{
	unsigned op = outcode(p), on = outcode(n);
	Vec p0 = p;
	int it = 0, r;
	L.t += 2.5;
	if (op & on) { L.t += 0.5; return; }	/* trivial rejection */
	if (op) { if ((r = bisect(&p, n)) == 0) return; it += r; }
	if (on) { if ((r = bisect(&n, p0)) == 0) return; it += r; }
	L.t += 0.5 * (it + 4);
	sethit(); L.hitcount++;
	if (op && on) L.edgecount++;
	emit_line(p, n, on != 0);
}

/* 5.6: in CURVE mode a line crossing Z = 0 is drawn in both pyramids */
static void line(Vec p, Vec n)
{
	if (L.d3 && L.curve) {
		int zp = p.c[1] < 0, zn = n.c[1] < 0;
		if (zp) clipline(vneg(p), vneg(n)); else clipline(p, n);
		if (zp != zn) { L.agree = 0; if (zn) clipline(vneg(p), vneg(n)); else clipline(p, n); }
		return;
	}
	clipline(p, n);
}

static void dot(Vec n)
{
	int32_t x, y;
	L.t += 3.5;
	if (outcode(n)) return;
	sethit(); L.hitcount++;
	if (L.ptom) pagetomem(n);
	if (L.ntom) wrout(L.name);
	tosope(n, &x, &y);
	if (L.stom) wrout(XWD(x, y));
	if (L.stos && (L.sel & L.permit)) { scope_point(x, y, zvalue(n)); L.t += 5; }
	L.agree = 1; L.beamx = x; L.beamy = y;
}

/* 5.8: boxing, the symbol-instancing computation */
static void box(Vec master)
{
	Vec *I = &L.inst, *Wn = &L.wind, *V = &L.view, nv, nw;
	int a;
	L.t += 1;
	for (a = 0; a < 4; a += 2) {
		int32_t il = I->c[a], ir = I->c[a + 1], wl = Wn->c[a], wrr = Wn->c[a + 1];
		int32_t ml = master.c[a], mr = master.c[a + 1], vl = V->c[a], vr = V->c[a + 1];
		int32_t lo = il > wl ? il : wl, hi = ir < wrr ? ir : wrr;
		int64_t wd = wrr - wl, id = ir - il;
		if (lo > hi) return;		/* no area in common: nothing happens */
		nv.c[a] = wd ? vl + (int32_t)((int64_t)(lo - wl) * (vr - vl) / wd) : vl;
		nv.c[a + 1] = wd ? vl + (int32_t)((int64_t)(hi - wl) * (vr - vl) / wd) : vr;
		nw.c[a] = id ? ml + (int32_t)((int64_t)(lo - il) * (mr - ml) / id) : ml;
		nw.c[a + 1] = id ? ml + (int32_t)((int64_t)(hi - il) * (mr - ml) / id) : mr;
	}
	L.t += 12;
	L.view = nv; L.wind = nw; L.agree = 0;
}

/* a four-component register just loaded in 2D: AIC = overlaps WINDOW (5.5 TAIC) */
static void setaic(Vec r)
{
	int aic = !(r.c[1] < L.wind.c[0] || r.c[0] > L.wind.c[1] || r.c[3] < L.wind.c[2] || r.c[2] > L.wind.c[3]);
	setcond(C_AICF, aic);
}

/* the data item as the clipper sees it: D in storage order (5.5 DATA step) */
static Vec datavec(W w0, W w1)
{
	Vec d;
	if (L.d3) { d.c[0] = SX18(H18(w0)); d.c[2] = SX18(L18(w0)); d.c[1] = SX18(H18(w1)); d.c[3] = SX18(L18(w1)); }
	else { d.c[0] = d.c[1] = SX18(H18(w0)); d.c[2] = d.c[3] = SX18(L18(w0)); }
	return d;
}

/* the clipper's SELF (graph) mode: INSTANCE supplies one increment, the data
 * the other coordinate; the result is the new absolute point (5.3) */
static Vec selfdata(Vec d)
{
	Vec s = L.save, r;
	r.c[0] = r.c[1] = SX20(s.c[0] + (L.selfx ? L.inst.c[0] : d.c[0]));
	r.c[2] = r.c[3] = SX20(s.c[2] + (L.selfy ? L.inst.c[2] : d.c[2]));
	return r;
}

/* one drawing item arriving at the clipper (3.10) */
static void clipper_item(int act, int man, Vec d)
{
	Vec s = L.save, p, n;
	if (ltrace)
		fprintf(stderr, "  clipper: act %d man %d data [%d %d %d %d] save [%d %d %d %d]\n", act, man,
			d.c[0], d.c[1], d.c[2], d.c[3], s.c[0], s.c[1], s.c[2], s.c[3]);
	if ((L.selfx || L.selfy) && man == MAN_REL) { d = selfdata(d); man = MAN_ABS; }
	switch (man) {
	case MAN_ABS: p = d; n = d; break;
	case MAN_REL: p = vadd(s, d); n = p; break;
	case MAN_SA: p = vneg(d); n = d; break;
	case MAN_SR: p = vsub(s, d); n = vadd(s, d); break;
	}
	switch (act) {
	case ACT_SET:
		if (man == MAN_SA || man == MAN_SR) break;
		L.save = n; L.agree = 0; L.t += 3;
		if (!outcode(n)) sethit();
		break;
	case ACT_TO:
		if (man == MAN_ABS || man == MAN_REL) { p = s; L.save = n; }
		line(p, n);
		break;
	case ACT_FROM:
		if (man == MAN_ABS || man == MAN_REL) n = s;
		line(p, n);
		break;
	case ACT_DOT:
		if (man == MAN_ABS || man == MAN_REL) L.save = n;
		dot(n);
		break;
	case ACT_BOX: {
		Vec master;
		if (man == MAN_ABS || man == MAN_REL) { master.c[0] = s.c[0]; master.c[2] = s.c[2]; master.c[1] = n.c[0]; master.c[3] = n.c[2]; }
		else { master.c[0] = p.c[0]; master.c[2] = p.c[2]; master.c[1] = n.c[0]; master.c[3] = n.c[2]; }
		box(master);
		break;
	}
	}
}

/* clipper registers by group-3 address (5.1) */
static W clipreg_word(int reg, int half)	/* half 0 = LB word, 1 = RT word */
{
	Vec *v;
	switch (reg) {
	case 000: case 001: v = &L.save; half = reg & 1; break;
	case 002: case 003: v = &L.view; half = reg & 1; break;
	case 004: case 005: v = &L.wind; half = reg & 1; break;
	case 006: case 007: v = &L.inst; half = reg & 1; break;
	case 010: return L.name;
	case 011: {
		uint32_t d = (L.stos << 15) | (L.stom << 14) | (L.ztos << 13) | (L.ptom << 12) | (L.ntom << 11)
			| (L.curve << 9) | (L.mef << 7) | (L.dl << 5) | (L.selfx << 2) | (L.selfy << 1);
		return XWD(d, 0);
	}
	case 012: {
		uint32_t l = ((L.edgecount & 15) << 12) | ((L.cornercount & 15) << 8) | (L.hitcount & 0377);
		uint32_t r = ((L.ang[0] & 15) << 12) | ((L.ang[1] & 15) << 8) | ((L.ang[2] & 15) << 4) | (L.ang[3] & 15);
		return XWD(l, r);
	}
	case 013: return XWD((L.sel << 10) | (L.permit << 1), L.intens << 6);
	case 014: v = &L.save; break;
	case 015: v = &L.view; break;
	case 016: v = &L.wind; break;
	default: v = &L.inst; break;
	}
	return XWD(v->c[half], v->c[2 + half]);
}

static void clipreg_load(int reg, int man, W w0, W w1)
{
	Vec *v = NULL, d = datavec(w0, w1), s = L.save, r;
	int four = reg >= 014;
	switch (reg) {
	case 000: case 001: v = &L.save; break;
	case 002: case 003: v = &L.view; L.agree = 0; break;
	case 004: case 005: v = &L.wind; L.agree = 0; break;
	case 006: case 007: v = &L.inst; break;
	case 010: L.name = w0; return;
	case 011: {	/* CDIR, J/K pairs with take bits (5.3) */
#define BIT(n) ((int)((w0 >> (35 - (n))) & 1))
		if (BIT(7)) { L.stos = BIT(2); L.stom = BIT(3); L.ztos = BIT(4); L.ptom = BIT(5); L.ntom = BIT(6); }
		if (BIT(8) && BIT(9)) L.curve ^= 1; else if (BIT(8)) L.curve = 1; else if (BIT(9)) L.curve = 0;
		if (BIT(10) && BIT(11)) L.mef ^= 1; else if (BIT(10)) L.mef = 1; else if (BIT(11)) L.mef = 0;
		if (BIT(12) && BIT(13)) L.dl ^= 1; else if (BIT(12)) L.dl = 1; else if (BIT(13)) L.dl = 0;
		if (BIT(17)) { L.selfx = BIT(15); L.selfy = BIT(16); }
#undef BIT
		return;
	}
	case 012: L.hitcount = L.edgecount = L.cornercount = 0; memset(L.ang, 0, sizeof L.ang); return;
	case 013:
		if ((w0 >> 27) & 1) L.sel = (w0 >> 28) & 0377;
		if (L.priv) L.permit = (w0 >> 19) & 0377;
		L.intens = (L18(w0) >> 6) & 0xfff;
		if (L.sel & ~L.permit) L.selstop = 1;	/* TUT TUT FORBID */
		return;
	case 014: v = &L.save; break;
	case 015: v = &L.view; L.agree = 0; break;
	case 016: v = &L.wind; L.agree = 0; break;
	default: v = &L.inst; break;
	}
	if (L.d3) {	/* two words, absolute only (3.8) */
		if (four) *v = d;
		else { v->c[reg & 1] = d.c[0]; v->c[2 + (reg & 1)] = d.c[2]; }
		return;
	}
	if (!four) {	/* one two-component register: [first, second] = [L,B] or [R,T] */
		int h = reg & 1;
		int32_t a = SX18(H18(w0)), b = SX18(L18(w0));
		switch (man) {
		case MAN_ABS: v->c[h] = a; v->c[2 + h] = b; break;
		case MAN_REL: v->c[h] = SX20(s.c[h] + a); v->c[2 + h] = SX20(s.c[2 + h] + b); break;
		default: break;	/* size manners are for four-component registers */
		}
		return;
	}
	switch (man) {	/* four components from one word (3.8) */
	case MAN_ABS: r.c[0] = s.c[0]; r.c[2] = s.c[2]; r.c[1] = d.c[0]; r.c[3] = d.c[2]; break;
	case MAN_REL: r.c[0] = s.c[0]; r.c[2] = s.c[2]; r.c[1] = SX20(s.c[1] + d.c[0]); r.c[3] = SX20(s.c[3] + d.c[2]); break;
	case MAN_SA: r.c[0] = SX20(-d.c[0]); r.c[1] = d.c[0]; r.c[2] = SX20(-d.c[2]); r.c[3] = d.c[2]; break;
	default: r.c[0] = SX20(s.c[0] - d.c[0]); r.c[1] = SX20(s.c[1] + d.c[0]); r.c[2] = SX20(s.c[2] - d.c[2]); r.c[3] = SX20(s.c[3] + d.c[2]); break;
	}
	*v = r;
	setaic(r);
}

/* ------------------------------------------------- the matrix multiplier (4) */

/* an 18-bit fraction times an 18-bit component, rounded to 17 bits (2.3) */
static int64_t fmul(int32_t v, int32_t e) { return ((int64_t)v * e + (1 << 16)) >> 17; }

/* row vector v (4 components) times the matrix whose rows start at row r */
static void mmprod(const int32_t v[4], int r, int32_t out[4])
{
	int j, i;
	for (j = 0; j < 4; j++) {
		int64_t s = 0;
		for (i = 0; i < 4; i++) s += fmul(v[i], L.m[r + i][j]);
		out[j] = SX20(s);
	}
}

static int32_t t18(int32_t v) { return SX18(v); }

/* transform a data item: the vector for the clipper (20-bit components) and,
 * with MOM, the 18-bit result words to memory */
static Vec mm_transform(int man, W w0, W w1)
{
	int32_t v[4], o[4];
	Vec d;
	if (L.d3) { v[0] = SX18(H18(w0)); v[1] = SX18(L18(w0)); v[2] = SX18(H18(w1)); v[3] = SX18(L18(w1)); }
	else { v[0] = SX18(H18(w0)); v[1] = SX18(L18(w0)); v[2] = v[3] = 0; }
	if (L.d3) mmprod(v, 0, o);
	else {	/* [X Y W] against the 3x2 top left; W = 1 for absolute data, 0 for relative */
		int j;
		for (j = 0; j < 2; j++) {
			int64_t s = fmul(v[0], L.m[0][j]) + fmul(v[1], L.m[1][j]);
			if (man == MAN_ABS) s += L.m[2][j];
			o[j] = SX20(s);
		}
		o[2] = o[3] = 0;
	}
	L.t += 6;
	if (L.mom) { wrout(XWD(t18(o[0]), t18(o[1]))); if (L.d3) wrout(XWD(t18(o[2]), t18(o[3]))); }
	/* [X' Y' Z' W'] is the clipper's [X Y Zx Zy] */
	if (L.d3) { d.c[0] = o[0]; d.c[2] = o[1]; d.c[1] = o[2]; d.c[3] = o[3]; }
	else { d.c[0] = d.c[1] = o[0]; d.c[2] = d.c[3] = o[1]; }
	return d;
}

static void mmrow_load(int row, int rel, W w0, W w1)
{
	int32_t e[4] = { SX18(H18(w0)), SX18(L18(w0)), SX18(H18(w1)), SX18(L18(w1)) };
	int i, n = L.d3 ? 4 : 2;
	for (i = 0; i < n; i++) L.m[row & 15][i] = rel ? t18(L.m[row & 15][i] + e[i]) : e[i];
}

static W mmrow_word(int row, int half)
{
	return XWD(L.m[row & 15][2 * half], L.m[row & 15][2 * half + 1]);
}

static void mdir_load(W w)
{
#define BIT(n) ((int)((w >> (35 - (n))) & 1))
	if (BIT(8) && BIT(9)) L.moc ^= 1; else if (BIT(8)) L.moc = 1; else if (BIT(9)) L.moc = 0;
	if (BIT(10) && BIT(11)) L.mom ^= 1; else if (BIT(10)) L.mom = 1; else if (BIT(11)) L.mom = 0;
	if (BIT(12)) L.tm = (BIT(13) << 1) | BIT(14);
	if (BIT(15) && BIT(16)) L.mcurve ^= 1; else if (BIT(15)) L.mcurve = 1; else if (BIT(16)) L.mcurve = 0;
	if (BIT(17)) L.q = SX18(L18(w));
#undef BIT
}

static W mdir_word(void)
{
	uint32_t l = (L.moc << 9) | (!L.moc << 8) | (L.mom << 7) | (!L.mom << 6) | (1 << 5) | (L.tm << 3)
		| (L.mcurve << 2) | (!L.mcurve << 1) | 1;
	return XWD(l, L.q);
}

/* 4.5: one step of the curve difference equation; returns the point to draw */
static Vec mm_curve_step(int act)
{
	int i, j;
	Vec d = { { 0, 0, 0, 0 } };
	if (act == ACT_BOX) {		/* NEWCRV: A += Q B; B += Q C; C += Q D */
		for (i = 0; i < 12; i++) for (j = 0; j < 4; j++) L.m[i][j] = t18(L.m[i][j] + fmul(L.m[i + 4][j], L.q));
		L.t += 6;
		return d;
	}
	if (act != ACT_SET) {		/* draw and dot iterate first; set sends the current point */
		if (L.d3) {
			for (i = 0; i < 3; i++) for (j = 0; j < 4; j++) L.m[i][j] = t18(L.m[i][j] + fmul(L.m[i + 1][j], L.q));
		} else {
			int32_t x = L.m[3][0], y = L.m[3][1];
			L.m[3][0] = t18(fmul(x, L.m[0][0]) + fmul(y, L.m[1][0]));
			L.m[3][1] = t18(fmul(x, L.m[0][1]) + fmul(y, L.m[1][1]));
		}
	}
	L.t += 6;
	if (L.d3) { d.c[0] = L.m[0][0]; d.c[2] = L.m[0][1]; d.c[1] = L.m[0][2]; d.c[3] = L.m[0][3]; }
	else { d.c[0] = d.c[1] = t18(L.m[3][0] + L.m[2][0]); d.c[2] = d.c[3] = t18(L.m[3][1] + L.m[2][1]); }
	return d;
}

/* -------------------------------------------------- the channel control (3) */

static void modechange(int x)
{
	if (!x) return;
	L.exeq = (x >> 3) & 1;
	L.rept = (x >> 2) & 1;
	if ((x & 3) == 1) L.mode = PROG;
	else if ((x & 3) == 2) L.mode = PEEL;
}

static int curmode(void) { return (L.exeq << 3) | (L.rept << 2) | L.mode; }

/* 3.9: the DS and SS codes are the states; act, then step */
static int ds_action(int ds)
{
	switch (ds) {
	case 6: case 3: case 4: return ACT_SET;
	case 7: case 2: return ACT_TO;
	case 5: return ACT_FROM;
	case 1: return ACT_DOT;
	default: return ACT_BOX;
	}
}
static int ds_next(int ds)
{
	switch (ds) { case 6: return 7; case 7: return 6; case 3: return 2; case 4: return 5; default: return ds; }
}
static int ss_manner(int ss)
{
	switch (ss) {
	case 7: case 3: case 5: return MAN_REL;
	case 6: case 2: case 4: return MAN_ABS;
	case 1: return MAN_SR;
	default: return MAN_SA;
	}
}
static int ss_next(int ss)
{
	switch (ss) { case 7: return 6; case 6: return 7; case 3: return 2; case 4: return 5; default: return ss; }
}

/* a vector arriving at the clipper, twice with DO TWICE (X and Y swapped) */
static void toclipper(int act, int man, Vec d)
{
	clipper_item(act, man, d);
	if (L.dt && !L.d3) {
		Vec e = d; e.c[0] = e.c[1] = d.c[2]; e.c[2] = e.c[3] = d.c[0];
		clipper_item(act, man, e);
	}
}

/* send one data item from memory down the pipe */
static void senditem(int act, int man, W w0, W w1)
{
	if (L.mma) {
		Vec d = mm_transform(man, w0, w1);
		if (L.moc) toclipper(act, man, d);
		return;
	}
	toclipper(act, man, datavec(w0, w1));
}

static void execute(W inst, uint32_t addr);

/* one item of the drawing instruction held in RSR (3.9) */
static void drawitem(void)
{
	uint32_t rsr = R(RSR);
	int grp = 4 + ((rsr >> 15) & 3), ds = (rsr >> 12) & 7, ss = (rsr >> 9) & 7;
	int wasrept = L.rept;
	int act = ds_action(ds), man = ss_manner(ss);
	W w0 = 0, w1 = 0;
	int k, nw = L.d3 ? 2 : 1;

	switch (grp) {
	case 4:			/* draw direct */
		w0 = rd(R(RAR)); INC(RAR);
		if (L.d3) { w1 = rd(R(RAR)); INC(RAR); }
		L.t += nw;
		senditem(act, man, w0, w1);
		break;
	case 5: {		/* draw indirect: a pointer word, two items */
		W pw = rd(R(RAR)); INC(RAR); L.t += 1;
		R(P1) = H18(pw); R(P2) = L18(pw);
		for (k = 0; k < 2; k++) {
			int preg = k ? P2 : P1;
			w0 = rd(R(preg)); INC(preg);
			if (L.d3) { w1 = rd(R(preg)); INC(preg); }
			L.t += nw;
			senditem(act, man, w0, w1);
			if (k == 0) {	/* the state machines step per item */
				ds = ds_next(ds); ss = ss_next(ss);
				act = ds_action(ds); man = ss_manner(ss);
			}
		}
		break;
	}
	case 6: {		/* draw internal: the matrix multiplier's curve generator */
		Vec d = mm_curve_step(act);
		if (act != ACT_BOX) toclipper(act, man, d);
		break;
	}
	case 7: {		/* character string interpreter (3.12) */
		int code;
		if (L.chfetch) { L.chr = rd(R(RAR)); INC(RAR); L.chfetch = 0; L.t += 1; }
		if (L.ptr > 047 || L.ptr < 0) L.ptr = 36 - L.size;
		code = (int)(L.chr >> L.ptr) & ((1 << L.size) - 1);
		L.ptr -= L.size;
		R(NEXT) = code << 10;
		execute(rd(L.base + code), L.base + code);
		if (L.ptr < 0) { L.ptr = 36 - L.size; L.chfetch = 1; }
		break;
	}
	}
	ds = ds_next(ds); ss = ss_next(ss);
	R(RSR) = (rsr & ~(077 << 9)) | (ds << 12) | (ss << 9);
	if (wasrept) {
		INC(RCR);
		if (!(R(RCR) & 0400000)) L.rept = 0;	/* RCR no longer negative: done */
	}
}

/* 3.8: group 3, external register transmission */
static void transmit(W inst)
{
	int kind = (inst >> 31) & 3;	/* 0 load 1 store 2 retrieve 3 sink */
	int dev = (inst >> 27) & 017, reg = (inst >> 23) & 017, i = (inst >> 22) & 1;
	int count = (inst >> 18) & 017, n;
	uint32_t ad = L18(inst);
	int ptr = (kind == 0 || kind == 1) ? RAR : DSP;
	int nw = L.d3 ? 2 : 1;
	if (count == 0) count = 16;
	if (!i) R(ptr) = ad;

	/* special meanings of store/retrieve with DEV 5 and 6 (4.6) */
	if (dev == 6 && (kind == 1 || kind == 2)) {	/* PUSHMM / POPMM */
		int push = kind == 1;	/* 326 = push, the safer reading (section 11) */
		for (n = 0; n < count; n++) {
			int row = (reg + n) & 15;
			if (push) memcpy(L.m[row], L.m[n & 3], sizeof L.m[0]);
			else memcpy(L.m[n & 3], L.m[row], sizeof L.m[0]);
		}
		L.t += 2 * count;
		return;
	}
	if (dev == 5 && kind == 1) {	/* NOMM: normalize A */
		int maxshift = count == 16 ? 16 : count, s, r, c, done = 0;
		if (!L.d3) return;
		for (s = 0; s < maxshift && !done; s++) {
			for (r = 0; r < 4; r++) for (c = 0; c < 4; c++) if (abs(L.m[r][c]) >= 0100000) done = 1;
			if (!done) for (r = 0; r < 4; r++) for (c = 0; c < 4; c++) L.m[r][c] = t18(L.m[r][c] * 2);
		}
		L.t += 2 * maxshift;
		return;
	}

	for (n = 0; n < count; n++) {
		W w0 = 0, w1 = 0;
		int r = (reg + (kind == 2 ? -n : n)) & 15;	/* retrieve runs backwards */
		L.t += 2 * nw;
		if (kind == 0 || kind == 2) {		/* into the external register */
			if (kind == 0) { w0 = rd(R(RAR)); INC(RAR); if (L.d3) { w1 = rd(R(RAR)); INC(RAR); } }
			else { if (L.d3) { DEC(DSP); w1 = rd(R(DSP)); } DEC(DSP); w0 = rd(R(DSP)); }
			switch (dev) {
			case 0: case 1: case 2: case 3: clipreg_load(r, dev, w0, w1); break;
			case 4: mmrow_load(r, 0, w0, w1); break;
			case 5:
				if (kind == 2) { memcpy(L.m[r & 3], L.m[r], sizeof L.m[0]); mmrow_load(r, 0, w0, w1); }	/* RTMMS: slide */
				else mmrow_load(r, 1, w0, w1);
				break;
			case 6: {	/* LOMMP: vector x matrix containing ROW -> row of A */
				int32_t v[4] = { SX18(H18(w0)), SX18(L18(w0)), SX18(H18(w1)), SX18(L18(w1)) }, o[4];
				int base = reg & 014, j;
				if (!L.d3) { v[2] = 0200000 - 1; v[3] = 0; }
				mmprod(v, base, o);
				for (j = 0; j < 4; j++) L.m[((reg & 3) + n) & 3][j] = t18(o[j]);
				L.t += 4;
				break;
			}
			case 7: mdir_load(w0); break;
			case 014:
				if ((r & 1) == 0) L.chr = w0;
				else { L.ptr = (w0 >> 30) & 077; L.size = (w0 >> 24) & 017; L.base = L18(w0); if (!L.size) L.size = 8; }
				break;
			case 016:	/* SBKL: lights are register 6 */
				if (r == 6) {	/* word bit 0 is lamp 0 */
					int b, l = (int)((w0 >> 28) & 0377), old = L.lights;
					L.lights = 0;
					for (b = 0; b < 8; b++) if (l & (0200 >> b)) L.lights |= 1 << b;
					if (L.lights != old && H.lights) H.lights(H.h, L.lights);
				}
				break;
			default: break;
			}
		} else {				/* out of the external register */
			int two = 0;
			switch (dev) {
			case 0: case 1: case 2: case 3:
				w0 = clipreg_word(r, 0);
				if (r >= 014) { w1 = clipreg_word(r, 1); two = 1; }
				break;
			case 4: case 5:
				w0 = mmrow_word(r, 0); w1 = mmrow_word(r, 1); two = L.d3;
				if (dev == 5 && kind == 3) memcpy(L.m[r], L.m[r & 3], sizeof L.m[0]);	/* SKMMS: slide */
				break;
			case 7: w0 = mdir_word(); break;
			case 014: w0 = (r & 1) ? XWD((L.ptr << 12) | (L.size << 6), L.base) : L.chr; break;
			case 016:	/* SBKL: knob pairs 0-3, 10 bits in bits 6-15 of each half; switches 4 */
				if (r < 4) w0 = XWD(L.knob[2 * r] << 2, L.knob[2 * r + 1] << 2);
				else if (r == 4) w0 = XWD((L.sw >> 8) & 0377, L.sw & 0377);
				else if (r == 6) w0 = XWD(L.lights << 10, 0);
				break;
			default: break;
			}
			if (L.d3 && !two) two = 1;	/* every item is two words in 3D */
			if (kind == 1) { wr(R(RAR), w0); INC(RAR); if (two) { wr(R(RAR), w1); INC(RAR); } }
			else { wr(R(DSP), w0); INC(DSP); if (two) { wr(R(DSP), w1); INC(DSP); } }
		}
	}
	/* no mode change: the X field of a group 3 instruction is the count */
}

static void dir_load(uint32_t v)
{
#define JK(j, k, f) do { if ((v & (j)) && (v & (k))) L.f ^= 1; else if (v & (j)) L.f = 1; else if (v & (k)) L.f = 0; } while (0)
	JK(0100000, 040000, mma);
	JK(020000, 010000, no);
	JK(04000, 02000, d3);
	JK(01000, 0400, dt);
	JK(010, 04, soh);
	JK(02, 01, sowcr);
#undef JK
	if (L.d3) L.dt = 0;
}

static void execute(W inst, uint32_t addr)
{
	int grp = (inst >> 33) & 7;
	int reg = (inst >> 23) & 017, i = (inst >> 22) & 1, x = (inst >> 18) & 017;
	uint32_t imm = L18(inst);

	if (ltrace)
		fprintf(stderr, "lds1 %06o: %012llo  pc %06o rar %06o rcr %06o sp %06o mode %o%s\n",
			addr, (unsigned long long)inst, R(PC), R(RAR), R(RCR), R(SP), curmode(), L.priv ? " (datao)" : "");

	switch (grp) {
	case 0: {	/* load immediate, push, mode (3.5) */
		int p = (inst >> 32) & 1, m = (inst >> 31) & 1, s = m && !p;	/* 020 = LIS */
		uint32_t pushed;
		R(P2) = R(reg);
		if (!i && reg != MAR) R(reg) = imm;
		if (reg == DIR) dir_load(imm);
		if (reg == SR && !i && (R(SR) & SRBIT(C_STOPF))) L.progstop = 1;
		pushed = R(P2);
		if (p) {
			W w = ((W)reg << 23) | pushed;
			if (m) w |= (W)curmode() << 18;
			DEC(SP);
			wr(R(SP), w);
			L.t += 1;
		}
		if (s) R(RAR) = (addr + 1) & RT;	/* LIS option */
		L.t += 2.5;
		modechange(x);
		break;
	}
	case 2: {	/* conditional load, condition modification (3.6) */
		int a = (inst >> 32) & 1, j = (inst >> 31) & 1, k = (inst >> 30) & 1;
		int c = cond(x), load;
		load = a ? !i : (c != i);
		if (load) {
			R(reg) = imm;
			if (reg == DIR) dir_load(imm);
		}
		if (j && k) setcond(x, !cond(x)); else if (j) setcond(x, 1); else if (k) setcond(x, 0);
		if (R(SR) & SRBIT(C_STOPF)) L.progstop = 1;
		L.t += 2.5;
		break;
	}
	case 3:
		transmit(inst);
		break;
	case 4: case 5: case 6: case 7:
		if (!i) R(reg) = imm;
		R(RSR) = (inst >> 18) & 0377777;	/* bits 1-17 */
		if (grp == 7) { L.chfetch = 1; }
		modechange(x);
		drawitem();
		break;
	default:
		L.t += 2.5;
		break;
	}
}

static int stoppedp(void)
{
	return L.iostop || L.progstop || L.hitstop || L.wcrstop || L.selstop;
}

int lds1_running(void) { return !stoppedp(); }
double lds1_time(void) { return L.t; }

/* one instruction, or one item of a repeat */
static void step(void)
{
	W inst; uint32_t a;
	if (L.rept) { drawitem(); return; }
	if (L.exeq) { a = R(RAR); inst = rd(a); INC(RAR); L.exeq = 0; }
	else if (L.mode == PEEL) { a = R(SP); inst = rd(a); INC(SP); }
	else { a = R(PC); inst = rd(a); INC(PC); }
	execute(inst, a);
}

/* how many times faster than the real one everything in the display
 * goes: 1 for the display as it was */
static double speed = 1;
void lds1_speed(double k) { speed = k > 0 ? k : 1; }

void lds1_run_until(double t)
{
	while (L.t < t) {
		double t0 = L.t;
		if (stoppedp()) { L.t = t; break; }
		step();
		L.t = t0 + (L.t - t0) / speed;	/* the garden's display is quicker than 1969's */
		if (L.grace) L.grace = 0;
		else {
			if (R(SR) & SRBIT(C_STOPF)) L.progstop = 1;
			if (L.soh && (R(SR) & SRBIT(C_HITF))) L.hitstop = 1;
			if (L.sowcr && !(R(WCR) & 0400000) && R(WCR)) L.wcrstop = 1;
		}
		updatepi();
		/* the tablet writes [X | Y] at WAR while PF4 is set, every 20 ms (7.8) */
		if ((R(SR) & SRBIT(4)) && L.t >= L.tabnext) {
			wrout(XWD(L.tabx, L.taby));	/* 18-bit halves, sign and all */
			L.tabnext = L.t + 20000;
			if (!(R(WCR) & 0400000)) R(SR) &= ~SRBIT(4);
		}
		/* a refresh display has no frames; the raster viewer gets one per 1/30 s */
		if (L.t >= nextframe) { lds1_present(); nextframe = L.t + 33333.0; }
	}
	if (L.t >= nextframe) { lds1_present(); nextframe = L.t + 33333.0; }
}

/* ----------------------------------------------------------- the I/O bus (7) */

static void sysclear(void)
{
	memset(L.r, 0, sizeof L.r);
	L.mode = PROG; L.exeq = L.rept = 0;
	L.mma = L.no = L.d3 = L.dt = L.soh = L.sowcr = 0;
	L.iostop = 1; L.progstop = L.hitstop = L.wcrstop = L.selstop = 0;
	L.agree = 0; L.rept = 0; L.chfetch = 0;
}

void lds1_powerup(void)
{
	memset(&L, 0, sizeof L);
	sysclear();
	piup = 0;
	L.sel = 1; L.permit = 0377;	/* scope 0 selected and all scopes permitted, as a panel would */
	L.stos = 1;
	L.size = 8; L.ptr = 28;
	nextframe = 33333.0;
}

void lds1_cono(uint32_t e)
{
#define B(n) ((e >> (35 - (n))) & 1)
	if (B(18)) sysclear();
	if (B(19)) L.alarmint = 1;
	if (B(20)) L.alarmint = 0;
	if (B(22)) L.mapint = 1;
	if (B(23)) L.mapint = 0;
	if (B(24)) L.iostop = 1;
	if (B(25)) L.stopint = 1;
	if (B(26)) L.stopint = 0;
	if (B(27)) { L.iostop = L.progstop = L.hitstop = L.wcrstop = L.selstop = 0; L.grace = 1; }
	if (B(28)) L.progstop = 0;
	if (B(29)) R(SR) &= ~SRBIT(C_HITF);
	if (B(30) && L.iostop) { L.iostop = 0; step(); L.iostop = 1; }
	/* the manual's figure says bit 32 allows the assignment, but its own
	 * start-up routine, CONO DP,515304, assigns channel 4 with bit 32
	 * clear; so a non-zero channel is taken either way */
	if (B(32) || (e & 7)) L.pi = e & 7;
#undef B
	updatepi();
}

uint32_t lds1_coni(void)
{
	uint32_t s = 0;
	if (L.alarmint) s |= 0100000;
	if (L.mapint) s |= 020000;
	if (stoppedp()) s |= 04000;	/* stopped and ready */
	if (L.stopint) s |= 02000;
	if (L.wcrstop) s |= 01000;
	if (L.iostop) s |= 0400;
	if (L.progstop) s |= 0200;
	if (L.hitstop) s |= 0100;
	if (L.selstop) s |= 040;
	if (piup) s |= 04;		/* the LDS-1 caused an interrupt */
	s |= L.pi & 7;
	return s;
}

void lds1_datao(W word)
{
	if (!stoppedp()) return;	/* accepted only when stopped and ready */
	L.priv = 1;
	execute(word, 0777777);
	L.priv = 0;
	updatepi();
}

void lds1_trace(int on) { ltrace = on; }

/* ------------------------------------------------------------- the console */

void lds1_tablet(int x, int y, int s)
{
	L.tabx = x; L.taby = y; L.tabs = s;
	/* tablet Z in PF5 (near) and PF6 (touching) */
	R(SR) &= ~(SRBIT(5) | SRBIT(6));
	if (s >= 1) R(SR) |= SRBIT(5);
	if (s >= 2) R(SR) |= SRBIT(6);
}

void lds1_dump(FILE *f)
{
	static const char *names[] = { "RAR", "WAR", "PC", "SP", "P1", "P2", "DSP", "UR", "RCR", "WCR", "DIR", "RSR", "SR", "MAR", "R16", "NEXT" };
	int i;
	fprintf(f, "lds1:");
	for (i = 0; i < 16; i++) fprintf(f, " %s=%06o", names[i], R(i));
	fprintf(f, "\n  mode %o exeq %d rept %d stops io%d prog%d hit%d wcr%d sel%d  dir mma%d 3d%d dt%d soh%d sowcr%d\n",
		L.mode, L.exeq, L.rept, L.iostop, L.progstop, L.hitstop, L.wcrstop, L.selstop, L.mma, L.d3, L.dt, L.soh, L.sowcr);
	fprintf(f, "  cdir stos%d stom%d ztos%d ptom%d ntom%d curve%d self%d%d  sel %o permit %o\n",
		L.stos, L.stom, L.ztos, L.ptom, L.ntom, L.curve, L.selfx, L.selfy, L.sel, L.permit);
	fprintf(f, "  save [%d %d %d %d] view [%d %d %d %d] wind [%d %d %d %d] inst [%d %d %d %d] aic %d hit %d\n",
		L.save.c[0], L.save.c[1], L.save.c[2], L.save.c[3], L.view.c[0], L.view.c[1], L.view.c[2], L.view.c[3],
		L.wind.c[0], L.wind.c[1], L.wind.c[2], L.wind.c[3], L.inst.c[0], L.inst.c[1], L.inst.c[2], L.inst.c[3],
		cond(C_AICF), cond(C_HITF));
}

void lds1_knob(int n, int v) { if (n >= 0 && n < 8) L.knob[n] = v & 01777; }
void lds1_switches(int mask) { L.sw = mask & 0177777; }
int lds1_lights(void) { return L.lights; }
