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
#include <poll.h>
#include <signal.h>
#include <setjmp.h>
#include <sys/mman.h>
#include <termios.h>
#include <time.h>
#include "lds1/lds1.h"
#include "screen.h"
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

W *mem;			/* the memory of the core that is running */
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

static uint32_t compat;	/* where another system's calls are, in the core */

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
 * Cores and channels.
 *
 * A core is a PDP-10 with its own memory.  What a core reads and writes
 * are channels, known to it by small numbers; the other end of one is
 * a file of the host's or another core (doc/channels.md).
 *
 * The calls come further down, where uuo() is.
 *
 * A call that has to wait does not wait inside the call.  The core is
 * put back in front of it, with its byte pointer and its count saying
 * how far it got, and stopped; when there is reason to think it can go
 * on, it simply executes the call again.  So a core is never in the
 * middle of a call: whenever one looks at it, it is about to make it.
 * (ITS calls this PC lusering.)
 */
enum { NFD = 32, NCORE = 64, QUANTUM = 5000 };
enum { FD_FREE, FD_HOST, FD_CHAN };
enum { M_COUNT, M_WORD };
enum { C_RUN, C_WAIT, C_DEAD, C_HALT };	/* C_HALT: stopped by a HALT, under DDT */

typedef struct Core Core;
typedef struct End End;

/* one end of a channel between cores */
struct End {
	Core *core;
	End *peer;		/* nil once the other end is gone */
	int refs;		/* how many descriptors of the core mean it */
	int mark;		/* it has said that this is the end, for now */
	int maker;		/* this end is the one that made the core at the other */
};

typedef struct Fd Fd;
struct Fd {
	int type;
	int host;
	End *end;
};

struct Core {
	int id;
	W *m;
	uint32_t pc, flags;
	int state;
	int stopped, halted, exitcode;
	int argoff;		/* how many of the arguments are not its own */
	char **argv;		/* its arguments, if they are not the host's */
	int argc;
	char **kidargv;		/* and those of the cores it makes next */
	int kidargc;
	uint32_t size;		/* how many words it has */
	int held;		/* stopped by another core, or by a .BREAK of its own */
	int watched;		/* another core has looked into it: it stops where it would have ended */
	Fd fd[NFD];
	/* what it waits for: to read ('r') or write ('w') at an end, with the
	 * call's accumulator, so that the other side can serve itself; or
	 * for a descriptor of the host's to have something; or both ('a') */
	End *wend;
	int wdir;
	double wtime;		/* or for this time to come, if it is not 0 */
	uint32_t wbp, wcn;	/* where its byte pointer and its count are */
	int wmode;		/* M_COUNT, or M_WORD: one word, and it is at wbp */
	int whost[NFD], nwhost;
};

Core *cores[NCORE];
int ncores;
Core *cur;
int focus;		/* the core DDT is looking at */

/*
 * Time, in microseconds.  Left to themselves the cores run as fast as
 * the host lets them and the time is the host's.  Once a core has a
 * display (the LDS-1, lds1/), time is counted in instructions, 2.5
 * microseconds each, and the whole garden is held to that pace, so
 * that the display and its program see each other at the speed of 1970.
 */
static double now;
static double wallbase;		/* the host's clock when now was 0 */
static double lastpace;
int realtime = 1;		/* -f: do not hold simulated time to the host's */
static int authentic;		/* -a: with a display, time is counted as in 1970 */
static double timelimit;	/* -T: stop after this much of it */
static Core *dpcore;		/* the core that has the display */
static double wall(void);
static Core *rascore;		/* the core whose memory holds the raster */
static int coreimage;		/* the raster is a whole core, to look at */
static int noscreen;		/* -n: show nothing, say at the end what was drawn */

/* the screen wants looking after: its raster shown, its window's
 * events taken, and the pointer handed on as the display's tablet */
static void
screentick(void)
{
	int rx, ry, sx, sy, b;

	if(dpcore == NULL && rascore == NULL)
		return;
	screen_tick(dpcore ? now : wall() - wallbase);
	if(coreimage) {		/* say what the pointer is on */
		char buf[64];
		uint32_t a;
		screen_mouse(&rx, &ry, &sx, &sy, &b);
		a = (ry<<8 | rx>>2) & RT;
		snprintf(buf, sizeof buf, "%o/   %06o,,%06o", a,
			(unsigned)(rascore->m[a]>>18), (unsigned)(rascore->m[a] & RT));
		screen_title(buf);
	}
	if(dpcore) {
		screen_mouse(&rx, &ry, &sx, &sy, &b);
		lds1_tablet(sx, sy, b & 1 ? 2 : 1);
	}
}

static double
wall(void)
{
	struct timespec t;

	clock_gettime(CLOCK_MONOTONIC, &t);
	return t.tv_sec*1e6 + t.tv_nsec/1e3;
}

/* what time it is */
static double
clocknow(void)
{
	if(dpcore == NULL || !authentic)
		now = wall() - wallbase;
	return now;
}

/* with a display: wait until the host's clock has caught up */
static void
pace(void)
{
	double d;

	screentick();
	lastpace = now;
	if(!realtime)
		return;
	while((d = now - (wall() - wallbase)) > 2000) {
		usleep((useconds_t)(d > 5000 ? 5000 : d));
		screentick();
	}
}

static void
switchto(Core *c)
{
	if(cur == c)
		return;
	if(cur) {
		cur->pc = pc;
		cur->flags = flags;
		cur->stopped = stopped;
		cur->halted = halted;
		cur->exitcode = exitcode;
	}
	cur = c;
	mem = c->m;
	pc = c->pc;
	flags = c->flags;
	stopped = c->stopped;
	halted = c->halted;
	exitcode = c->exitcode;
}

/*
 * A core's memory.  The whole of it is always there to be addressed,
 * but the host gives real memory only to what is touched, and a core
 * can be made with fewer words than a moby: what lies beyond them is
 * closed, and a reference to it ends the core (fault(), below).
 * The size is in pages of 1000 (octal) words.
 */
enum { MOBY = 01000000 };

static W*
coremem(void)
{
	void *m = mmap(NULL, MOBY*sizeof(W), PROT_READ|PROT_WRITE, MAP_PRIVATE|MAP_ANONYMOUS, -1, 0);

	if(m == MAP_FAILED) {
		perror("memory for a core");
		exit(1);
	}
	return m;
}

static void
setsize(Core *c, uint32_t n)
{
	if(n == 0 || n > MOBY)
		n = MOBY;
	n = (n + 0777) & ~0777;
	mprotect(c->m, MOBY*sizeof(W), PROT_READ|PROT_WRITE);
	if(n < MOBY)
		mprotect(c->m + n, (MOBY - n)*sizeof(W), PROT_NONE);
	c->size = n;
}

uint32_t coresize(void) { return cur ? cur->size : MOBY; }
static void initfault(void);

static Core*
newcore(void)
{
	Core *c;
	int i;

	/* a core that is done can be had again */
	for(i = 1; i < ncores; i++)
		if(cores[i]->state == C_DEAD && i != focus && cores[i] != dpcore) {
			W *m;
			c = cores[i];
			m = c->m;
			memset(c, 0, sizeof(Core));
			c->m = m;
			setsize(c, MOBY);
			madvise(m, MOBY*sizeof(W), MADV_DONTNEED);	/* zeros again */
			c->id = i;
			c->flags = F_USER;
			return c;
		}
	if(ncores == NCORE)
		return NULL;
	c = calloc(1, sizeof(Core));
	c->m = coremem();
	c->size = MOBY;
	c->id = ncores;
	c->flags = F_USER;
	cores[ncores++] = c;
	return c;
}

static void
wake(Core *c)
{
	if(c && c->state == C_WAIT)
		c->state = C_RUN;
}

static void
closefd(Core *c, int n)
{
	Fd *f = &c->fd[n];
	End *e;

	if(f->type == FD_HOST) {
		if(f->host > 2)
			close(f->host);
	} else if(f->type == FD_CHAN) {
		e = f->end;
		if(--e->refs == 0) {
			if(e->peer) {
				e->peer->peer = NULL;
				wake(e->peer->core);	/* it sees the end */
			}
			free(e);
		}
	}
	f->type = FD_FREE;
}

static void
endcore(Core *c)
{
	int i;

	for(i = 0; i < NFD; i++)
		closefd(c, i);
	c->state = C_DEAD;
	if(c == rascore && !coreimage) {
		screen_raster(NULL, 0, 0, 0);
		rascore = NULL;
	}
}

/* the first core, with the host's standard files */
void
initcores(void)
{
	Core *c;
	int i;

	initfault();
	while(ncores > 0) {
		c = cores[--ncores];
		for(i = 0; i < NFD; i++)
			if(c->fd[i].type == FD_HOST && c->fd[i].host > 2)
				close(c->fd[i].host);
		munmap(c->m, MOBY*sizeof(W));
		free(c);
	}
	cur = NULL;
	focus = 0;
	c = newcore();
	for(i = 0; i < 3; i++) {
		c->fd[i].type = FD_HOST;
		c->fd[i].host = i;
	}
	switchto(c);
}

void exec(W inst);

/* A core that has just been made looks at channel 0 and executes what
 * comes, word by word: the read in mode loader of the PDP-6 with a
 * channel for the paper tape.  Whoever made it sends instructions,
 * and the last one is a jump.  It uses accumulator 1. */
static W rim[] = {
	0400040000000,	/* 20	SETZ 1,		channel 0 */
	0050040000023,	/* 21	.INW 1,23	a word, into 23 */
	0047000000000,	/* 22	 .EXIT 0	the channel is gone */
	0,		/* 23	the word, which is executed where it is */
	0254000000020,	/* 24	JRST 20 */
	0254000000020,	/* 25	JRST 20		if it skipped */
};

static int
freefd(Core *c)
{
	int i;

	for(i = 0; i < NFD; i++)
		if(c->fd[i].type == FD_FREE)
			return i;
	return -1;
}

static int
hostready(int fd)
{
	struct pollfd p;

	p.fd = fd;
	p.events = POLLIN;
	return poll(&p, 1, 0) != 0;
}

/* Is there something to read at this end without waiting: a core
 * waiting to write to it, or nobody any more. */
static int
chanready(End *e)
{
	End *p = e->peer;

	return p == NULL || p->mark || p->core->state == C_WAIT && p->core->wend == p && p->core->wdir == 'w';
}

/* the count of a transfer */
static W
todo(W n, int mode)
{
	return n;
}

static void
did(W *n, int mode)
{
	*n = (*n - 1) & FW;
}

/* Move what can be moved from a core that writes to one that reads.
 * Each keeps its place in its own pointer and count; one that moves
 * a single word (.INW, .OUTW) is through when the word has moved.
 * Says which of the two are through: 1 the writer, 2 the reader. */
static int
transfer(Core *wc, Core *rc)
{
	W *sv = mem;
	W *wb = &wc->m[wc->wbp], *wn = &wc->m[wc->wcn];
	W *rb = &rc->m[rc->wbp], *rn = &rc->m[rc->wcn];
	int wdone = 0, rdone = 0;
	W x;

	for(;;) {
		if(wc->wmode != M_WORD && todo(*wn, wc->wmode) == 0) wdone = 1;
		if(rc->wmode != M_WORD && todo(*rn, rc->wmode) == 0) rdone = 1;
		if(wdone || rdone)
			break;
		if(wc->wmode == M_WORD) {
			x = *wb;
			wdone = 1;
		} else {
			mem = wc->m;
			*wb = ibp(*wb);
			x = ldb(*wb);
			did(wn, wc->wmode);
		}
		if(rc->wmode == M_WORD) {
			*rb = x;
			rdone = 1;
		} else {
			mem = rc->m;
			*rb = ibp(*rb);
			dpb(*rb, x);
			did(rn, rc->wmode);
		}
	}
	mem = sv;
	return wdone | rdone<<1;
}

/* Read ('r') or write ('w') on a channel of the running core, with
 * the byte pointer at bpa and the count at cna in its memory, or the
 * one word at bpa.
 * 1: done.  0: it has to wait, and is set up to.  -1: errno.
 * 2: one word was wanted and the other end is gone. */
/*
 * A program asks its terminal for keys as they come, unechoed, by
 * typing the character 021 at it, and for whole lines again with
 * 023.  The terminal in the raster (raster/term.b) understands
 * this; here it is done for the host's terminal.
 */
static struct termios ttycooked;
static int ttyraw, ttysaved;
static int ttyasked;	/* a program has used the bare machine's teletype */

static void
ttyback(void)
{
	if(ttyraw)
		tcsetattr(0, TCSANOW, &ttycooked);
	ttyraw = 0;
}

static int
ttyask(int fd, int c)
{
	struct termios t;

	if(fd != 1 && fd != 2 || c != 021 && c != 023 || quiet)
		return 0;
	if(!isatty(0))
		return 1;
	if(!ttysaved) {
		tcgetattr(0, &ttycooked);
		atexit(ttyback);
		ttysaved = 1;
	}
	if(c == 023) {
		ttyback();
		return 1;
	}
	t = ttycooked;
	t.c_lflag &= ~(ICANON|ECHO);
	t.c_iflag &= ~(ICRNL|INLCR);
	t.c_cc[VMIN] = 1;
	t.c_cc[VTIME] = 0;
	tcsetattr(0, TCSANOW, &t);
	ttyraw = 1;
	return 1;
}

static int
chanio(int dir, W ch, uint32_t bpa, uint32_t cna, int mode)
{
	W *b = &mem[bpa], *c = &mem[cna];
	unsigned char byte;
	int64_t r = 0;
	int t;
	Fd *f;
	End *e, *p;
	Core *k;

	if(ch >= NFD || (f = &cur->fd[ch])->type == FD_FREE) { errno = EBADF; return -1; }
	cur->wbp = bpa;
	cur->wcn = cna;
	cur->wmode = mode;
	if(f->type == FD_HOST) {
		if(mode == M_WORD) {
			if(dir == 'w') {
				byte = *b;
				if(ttyask(f->host, byte))
					return 1;
				return write(f->host, &byte, 1) == 1 ? 1 : -1;
			}
			if(!hostready(f->host)) {
				cur->whost[cur->nwhost++] = f->host;
				return 0;
			}
			r = read(f->host, &byte, 1);
			if(r < 0 && errno == EINTR) return 0;
			if(r <= 0) return 2;
			*b = byte;
			return 1;
		}
		while(todo(*c, mode)) {
			if(dir == 'r') {
				if(!hostready(f->host)) {
					cur->whost[cur->nwhost++] = f->host;
					return 0;
				}
				r = read(f->host, &byte, 1);
				if(r < 0 && errno == EINTR) return 0;
				if(r <= 0) break;
				*b = ibp(*b);
				dpb(*b, byte);
			} else {
				W nb = ibp(*b);
				byte = ldb(nb);
				r = ttyask(f->host, byte) ? 1 : write(f->host, &byte, 1);
				if(r <= 0) break;
				*b = nb;
			}
			did(c, mode);
		}
		return r < 0 ? -1 : 1;
	}
	e = f->end;
	if(mode != M_WORD && todo(*c, mode) == 0)
		return 1;
	if((p = e->peer) != NULL && dir == 'r' && p->mark) {
		p->mark = 0;		/* it said: that is all, for now */
		return mode == M_WORD ? 2 : 1;
	}
	if(p == NULL) {
		if(dir == 'r')
			return mode == M_WORD ? 2 : 1;	/* the other end is gone */
		errno = EPIPE;
		return -1;
	}
	k = p->core;
	if(k->state == C_WAIT && k->wend == p && k->wdir == (dir == 'r' ? 'w' : 'r')) {
		t = dir == 'r' ? transfer(k, cur) : transfer(cur, k);
		/* t: 1 the writer is through, 2 the reader */
		if(t & (dir == 'r' ? 1 : 2)) {
			/* A core with a count finds it at nothing when it makes
			 * its call again.  One that moved a word has no such
			 * place, so it is put behind its call here. */
			if(k->wmode == M_WORD) {
				k->pc = (k->pc+2) & RT;
				k->wend = NULL;
				k->wdir = 0;
			}
			wake(k);
		}
		if(t & (dir == 'r' ? 2 : 1))
			return 1;
	}
	cur->wend = e;
	cur->wdir = dir;
	if(k->state == C_WAIT && k->wdir == 'a')
		wake(k);	/* it waits for any of several, to read or to write */
	return 0;
}

static int
sysopen(char *path, W mode)
{
	int j, fd, fl;

	switch(mode & 3) {
	default: fl = O_RDONLY; break;
	case 1: fl = O_WRONLY|O_CREAT|O_TRUNC; break;
	case 2: fl = O_RDWR|O_CREAT; break;
	case 3: fl = O_WRONLY|O_CREAT|O_APPEND; break;
	}
	if((j = freefd(cur)) < 0) { errno = EMFILE; return -1; }
	if(strcmp(path, "KBD:") == 0)	/* the keys of the screen */
		fd = screen_keys();
	else if(strcmp(path, "MOUSE:") == 0)	/* and what its pointer does */
		fd = screen_pointer();
	else
		fd = open(path, fl, 0644);
	if(fd < 0) return -1;
	if(mode & 4)		/* something to run */
		fchmod(fd, 0755);
	cur->fd[j].type = FD_HOST;
	cur->fd[j].host = fd;
	return j;
}

/* a new core, empty but for the loader, and a channel to it */
static int
sysspawn(uint32_t size)
{
	End *e, *e2;
	Core *k;
	int j;

	if((j = freefd(cur)) < 0 || (k = newcore()) == NULL) { errno = EAGAIN; return -1; }
	e = calloc(1, sizeof(End));
	e2 = calloc(1, sizeof(End));
	e->core = cur;
	e->peer = e2;
	e->refs = 1;
	e->maker = 1;
	e2->core = k;
	e2->peer = e;
	e2->refs = 2;
	cur->fd[j].type = FD_CHAN;
	cur->fd[j].end = e;
	k->fd[0].type = k->fd[1].type = FD_CHAN;
	k->fd[0].end = k->fd[1].end = e2;
	k->fd[2].type = FD_HOST;
	k->fd[2].host = 2;
	setsize(k, size);
	if(cur->kidargv) {
		k->argv = cur->kidargv;
		k->argc = cur->kidargc;
	} else {
		k->argv = cur->argv;
		k->argc = cur->argc;
		k->argoff = cur->argoff;
	}
	memcpy(k->m + 020, rim, sizeof rim);
	k->pc = 020;
	return j;
}

/* two channels of the running core made one */
static int
sysjoin(W a, W b)
{
	End *e, *e2;

	if(a >= NFD || b >= NFD || a == b ||
	   cur->fd[a].type != FD_CHAN || cur->fd[b].type != FD_CHAN ||
	   cur->fd[a].end->refs != 1 || cur->fd[b].end->refs != 1) { errno = EBADF; return -1; }
	e = cur->fd[a].end;
	e2 = cur->fd[b].end;
	if(e->peer) e->peer->peer = e2->peer;
	if(e2->peer) e2->peer->peer = e->peer;
	if(e->peer) wake(e->peer->core);
	if(e2->peer) wake(e2->peer->core);
	free(e);
	free(e2);
	cur->fd[a].type = cur->fd[b].type = FD_FREE;
	return 0;
}

/* The place in a list of n channels at la of the first that can be
 * read without waiting; -2 if the core has to wait, -1 errno. */
/* A core has stopped itself.  Those at the other ends of its channels
 * are told the way the end of input is told: their next read there
 * comes back with nothing, once, and they can ask what happened. */
static void
tellholders(Core *c)
{
	int i;

	for(i = 0; i < NFD; i++)
		if(c->fd[i].type == FD_CHAN && c->fd[i].end->peer) {
			c->fd[i].end->mark = 1;
			wake(c->fd[i].end->peer->core);
		}
}

/* The core we may look into: one that we made, by the channel we
 * got when we made it.  A core cannot look into its maker, nor into
 * a core it was only joined to.  Nil if this is not such a channel. */
static Core*
peercore(W ch)
{
	Fd *f;

	if(ch >= NFD || (f = &cur->fd[ch])->type != FD_CHAN || f->end->peer == NULL) {
		errno = EBADF;
		return NULL;
	}
	if(!f->end->maker) {
		errno = EPERM;
		return NULL;
	}
	f->end->peer->core->watched = 1;
	return f->end->peer->core;
}

static int slice(Core *c, int n);
static sigjmp_buf faultjmp;
static volatile int inslice;
static int exited;	/* the stop was an .EXIT */

/* a write would go through, or find nobody there to wait for */
static int
chantakes(End *e)
{
	End *p = e->peer;

	return p == NULL || p->core->state == C_WAIT && p->core->wend == p && p->core->wdir == 'r';
}

static int
syswait(uint32_t la, W n)
{
	Fd *f;
	W i, d;

	for(i = 0; i < n; i++) {
		d = mem[(la + i) & RT];
		if(d & SGN) {
			/* with the sign: when it can be written, which is when
			 * the other end waits to read; the host always takes */
			d &= RT;
			if(d >= NFD || (f = &cur->fd[d])->type == FD_FREE) { errno = EBADF; return -1; }
			if(f->type == FD_HOST || chantakes(f->end))
				return i;
			continue;
		}
		if(d >= NFD || (f = &cur->fd[d])->type == FD_FREE) { errno = EBADF; return -1; }
		if(f->type == FD_HOST ? hostready(f->host) : chanready(f->end))
			return i;
		if(f->type == FD_HOST && cur->nwhost < NFD)
			cur->whost[cur->nwhost++] = f->host;
	}
	cur->wdir = 'a';
	return -2;
}

static void
calling(void)
{
	fflush(stdout);
	cur->nwhost = 0;
	cur->wend = NULL;
	cur->wdir = 0;
}

/* SLEEP: milliseconds.  Given by address, the word is made minus the
 * time to wake up at, as ITS does it, so that the call can be made
 * again and knows how long is left; given as a number, the core
 * remembers. */
static int
syssleep(W ms, uint32_t a)
{
	double t = clocknow();

	if(a) {
		W v = mem[a];
		if(v == 0)
			return 1;
		if(!(v & SGN)) {
			v = (W)(t/1000) + v;
			mem[a] = (FW+1 - v) & FW;
		} else
			v = (FW+1 - v) & FW;
		if(t/1000 >= (double)v) {
			mem[a] = 0;
			return 1;
		}
		cur->wtime = (double)v * 1000;
		return 0;
	}
	if(cur->wtime == 0)
		cur->wtime = t + (double)ms * 1000;
	if(t >= cur->wtime) {
		cur->wtime = 0;
		return 1;
	}
	return 0;
}

/* back in front of the call, to make it again later */
static void
waitcall(void)
{
	pc = (pc-1) & RT;
	cur->state = C_WAIT;
}

static W
sixbit(const char *s)
{
	W w = 0;
	int i;

	for(i = 0; i < 6; i++)
		w = w<<6 | (*s ? (*s++ - 040) & 077 : 0);
	return w;
}

/*
 * The calls as the PDP-10 has them: an instruction for each of the
 * things a core does with its own channels,
 *
 *	.IN ac,E	.OUT ac,E	the channel is in ac; at E the byte
 *					pointer and the count, which move
 *					along as it goes
 *	.INW ac,E	.OUTW ac,E	one word, to or from E itself
 *	.CLOSE ac,			the channel in ac
 *	.SPAWN ac,			a new core; the channel to it into ac
 *	.JOIN ac,E			the channels in ac and at E made one
 *	.WAIT ac,E			the first of ac channels listed at E
 *					that can be read; its place into ac
 *	.EXIT E				done, with E for the world to see
 *
 * which skip when they have done it (.CLOSE and .EXIT have nothing to
 * skip for), and one by which it asks for things by name, as on ITS:
 *
 *	.CALL [	SETZ
 *		SIXBIT /NAME/
 *		arguments
 *		SETZ last argument ]
 *
 * An argument is an address; with 1000 in the left half the address
 * itself is the argument, with 2000 it is where a result goes, with
 * 3000 where the error code goes.  OPEN name-pointer,mode gives a
 * channel; TIME gives seconds; SLEEP takes milliseconds; ARG n,
 * byte-pointer,room gives the length of the n-th argument.
 */
enum { U_IN = 040, U_OUT, U_CLOSE, U_CALL, U_SPAWN, U_JOIN, U_WAIT, U_EXIT, U_INW, U_OUTW, U_BREAK };

static void
call(uint32_t blk)
{
	W name, w, in[8];
	uint32_t ina[8], out[8], erra;
	char path[1024];
	int nin, nout, i, r, t;
	uint32_t a;

	nin = nout = 0;
	erra = 0;
	name = mem[(blk+1) & RT];
	if(name != sixbit("SLEEP"))
		cur->wtime = 0;
	for(i = 2; i < 20; i++) {
		w = mem[(blk+i) & RT];
		a = calcea(w, NULL);
		t = w>>27 & 7;
		if(t == 0 && nin < 8) { ina[nin] = a; in[nin++] = mem[a]; }
		else if(t == 1 && nin < 8) { ina[nin] = 0; in[nin++] = a; }
		else if(t == 2 && nout < 8) out[nout++] = a;
		else if(t == 3) erra = a;
		if(w & SGN)
			break;
	}
	r = 0;
	errno = EINVAL;
	if(name == sixbit("OPEN") && nin >= 1) {
		W bp = in[0];
		for(i = 0; i < (int)sizeof(path)-1; i++) {
			bp = ibp(bp);
			if((path[i] = ldb(bp)) == 0) break;
		}
		path[i] = 0;
		r = sysopen(path, nin > 1 ? in[1] : 0);
		if(r >= 0 && nout > 0) mem[out[0]] = r;
	} else if(name == sixbit("RASTER") && nin >= 3) {
		/* a raster of w by h points in our memory is the screen, of a
		 * depth of 1 if none is given (screen.h) */
		uint32_t a = in[0] & RT;
		int w = in[1], h = in[2], d = nin > 3 ? in[3] : 1;
		W n;
		if(w <= 0 || h <= 0 || w > 4096 || h > 4096 || d != 1 && d != 9 && d != 3
		|| rascore && rascore != cur)
			r = -1;
		else {
			n = d == 1 ? (W)((w+31)/32)*h : d == 9 ? (W)((w+3)/4)*h : (W)((w+2)/3)*((h+2)/3);
			if(a + n > cur->size)
				r = -1;
			else {
				rascore = cur;
				coreimage = 0;
				screen_raster(cur->m + a, w, h, d);
			}
		}
	} else if(name == sixbit("MOUSE")) {
		/* where the pointer is on the raster, and its buttons */
		int rx, ry, sx, sy, b;
		screen_mouse(&rx, &ry, &sx, &sy, &b);
		if(nout > 0) mem[out[0]] = rx;
		if(nout > 1) mem[out[1]] = ry;
		if(nout > 2) mem[out[2]] = b;
	} else if(name == sixbit("TIME")) {
		if(nout > 0) mem[out[0]] = (W)time(NULL) & FW;
	} else if(name == sixbit("SLEEP") && nin >= 1) {
		if(!syssleep(in[0], ina[0])) {
			waitcall();
			return;
		}
	} else if(name == sixbit("PEEK") && nin >= 2) {
		/* Looking into the core at the other end of a channel.
		 * Its words; and beyond them 1000000 is where it is (its
		 * PC) and 1000001 its flags. */
		Core *k = peercore(in[0]);
		if(k == NULL) r = -1;
		else if(in[1] < k->size) { if(nout > 0) mem[out[0]] = k->m[in[1]]; }
		else if(in[1] == 01000000) { if(nout > 0) mem[out[0]] = k->pc; }
		else if(in[1] == 01000001) { if(nout > 0) mem[out[0]] = k->flags; }
		else { errno = EFAULT; r = -1; }
	} else if(name == sixbit("POKE") && nin >= 3) {
		Core *k = peercore(in[0]);
		if(k == NULL) r = -1;
		else if(in[1] < k->size) k->m[in[1]] = in[2] & FW;
		else if(in[1] == 01000000) {
			/* a new place to be: if it was in a call, it is not now */
			k->pc = in[2] & RT;
			if(k->state == C_WAIT) {
				k->state = C_RUN;
				k->wend = NULL;
				k->wdir = 0;
				k->nwhost = 0;
				k->wtime = 0;
			}
		} else if(in[1] == 01000001) k->flags = in[2] & RT;
		else { errno = EFAULT; r = -1; }
	} else if(name == sixbit("HOLD") && nin >= 1) {
		Core *k = peercore(in[0]);
		if(k == NULL) r = -1;
		else k->held = 1;
	} else if(name == sixbit("FREE") && nin >= 1) {
		Core *k = peercore(in[0]);
		if(k == NULL) r = -1;
		else k->held = 0;
	} else if(name == sixbit("STEP") && nin >= 1) {
		/* one instruction of it, now */
		Core *k = peercore(in[0]), *me = cur;
		if(k == NULL) r = -1;
		else if(k->state == C_RUN) {
			sigjmp_buf save;
			memcpy(save, faultjmp, sizeof save);
			k->held = 0;
			slice(k, 1);
			if(k->state != C_DEAD)
				k->held = 1;
			memcpy(faultjmp, save, sizeof save);
			inslice = 1;
			switchto(me);
		}
	} else if(name == sixbit("STATE") && nin >= 1) {
		/* 0 it runs, 1 it waits in a call, 2 it is gone, 3 it is
		 * held; and where it is */
		Fd *f;
		Core *k;
		if(in[0] >= NFD || (f = &cur->fd[in[0]])->type != FD_CHAN) { errno = EBADF; r = -1; }
		else if(f->end->peer == NULL) { if(nout > 0) mem[out[0]] = 2; }
		else {
			k = f->end->peer->core;
			if(nout > 0) mem[out[0]] = k->state == C_DEAD ? 2 : k->held ? 3 : k->state == C_WAIT ? 1 : 0;
			if(nout > 1) mem[out[1]] = k->pc;
		}
	} else if(name == sixbit("END") && nin >= 1) {
		/* that is all we have to say on this channel, for now: the
		 * other end's next read comes back with nothing, as at the
		 * end of a file, and after that the channel is as it was */
		Fd *f;
		if(in[0] >= NFD || (f = &cur->fd[in[0]])->type == FD_FREE) {
			errno = EBADF;
			r = -1;
		} else if(f->type == FD_CHAN && f->end->peer) {
			f->end->mark = 1;
			wake(f->end->peer->core);
		}
	} else if(name == sixbit("ARGS") && nin >= 1) {
		/* a line of words: the arguments of the cores made from now
		 * on, the first of them the program's name */
		char buf[1024], *t, **av;
		W bp = in[0];
		int n = 0;
		for(i = 0; i < (int)sizeof buf - 1; i++) {
			bp = ibp(bp);
			if((buf[i] = ldb(bp) & 0177) == 0)
				break;
		}
		buf[i] = 0;
		av = calloc(64, sizeof(char*));
		for(t = strtok(buf, " \t\n"); t && n < 63; t = strtok(NULL, " \t\n"))
			av[n++] = strdup(t);
		cur->kidargv = av;
		cur->kidargc = n;
	} else if(name == sixbit("SHIFT") && nin >= 1) {
		/* the first n arguments are not ours any more, nor those of
		 * the cores we make: a program that runs another gives it
		 * the rest */
		cur->argoff += in[0];
	} else if(name == sixbit("ARG") && nin >= 3) {
		char **av = cur->argv ? cur->argv : hostargv;
		int n = in[0] + cur->argoff;
		if(n >= (cur->argv ? cur->argc : hostargc))
			r = -1;
		else {
			W bp = in[1];
			for(i = 0; i < (int)in[2] && av[n][i]; i++) {
				bp = ibp(bp);
				dpb(bp, av[n][i]);
			}
			if(ina[1]) mem[ina[1]] = bp;	/* the pointer moves along */
			if(nout > 0) mem[out[0]] = i;
		}
	} else {
		errno = ENOSYS;
		r = -1;
	}
	if(r < 0) {
		if(erra) mem[erra] = errno;
		return;
	}
	pc = (pc+1) & RT;
}

static void
uuo(int op, int ac, uint32_t ea)
{
	int r;

	calling();
	if(op != U_CALL)
		cur->wtime = 0;
	switch(op) {
	case U_IN:
	case U_OUT:
		r = chanio(op == U_IN ? 'r' : 'w', AC(ac), ea, (ea+1) & RT, M_COUNT);
		if(r == 0)
			waitcall();
		else if(r > 0)
			pc = (pc+1) & RT;
		return;
	case U_BREAK:
		/* stop here, in front of this instruction, until another
		 * core lets us go: what a debugger puts where it wants to
		 * look.  The core at the other end of a channel sees it as
		 * the end of what there is to read, for now. */
		pc = (pc-1) & RT;
		cur->held = 1;
		tellholders(cur);
		return;
	case U_INW:
	case U_OUTW:
		r = chanio(op == U_INW ? 'r' : 'w', AC(ac), ea, ea, M_WORD);
		if(r == 0)
			waitcall();
		else if(r == 1)
			pc = (pc+1) & RT;
		return;
	case U_CLOSE:
		if(AC(ac) < NFD && cur->fd[AC(ac)].type != FD_FREE)
			closefd(cur, AC(ac));
		return;
	case U_CALL:
		call(ea);
		return;
	case U_SPAWN:
		if((r = sysspawn(ea)) >= 0) {
			AC(ac) = r;
			pc = (pc+1) & RT;
		}
		return;
	case U_JOIN:
		if(sysjoin(AC(ac), mem[ea]) >= 0)
			pc = (pc+1) & RT;
		return;
	case U_WAIT:
		r = syswait(ea, AC(ac));
		if(r == -2)
			waitcall();
		else if(r >= 0) {
			AC(ac) = r;
			pc = (pc+1) & RT;
		}
		return;
	case U_EXIT:
		exited = 1;
		stopped = 1;
		exitcode = ea & 0377;
		return;
	}
}

/* A core has touched memory it has not got.  The signal comes in the
 * middle of an instruction; we leave it there and end the core. */
static sigjmp_buf faultjmp;
static volatile int inslice;
static volatile uint32_t faultaddr;

static void
fault(int sig, siginfo_t *si, void *x)
{
	W *a = si->si_addr;

	(void)x;
	if(inslice && cur && a >= cur->m && a < cur->m + MOBY) {
		faultaddr = a - cur->m;
		siglongjmp(faultjmp, 1);
	}
	signal(sig, SIG_DFL);	/* it is ours: let it happen again */
}

static void
initfault(void)
{
	struct sigaction sa;

	memset(&sa, 0, sizeof sa);
	sa.sa_sigaction = fault;
	sa.sa_flags = SA_SIGINFO;
	sigaction(SIGSEGV, &sa, NULL);
}

/* Let a core run for a while.  Says how many instructions it did. */
static int
slice(Core *c, int n)
{
	W inst;
	volatile int done = 0;

	switchto(c);
	if(sigsetjmp(faultjmp, 1)) {
		inslice = 0;
		fflush(stdout);
		fprintf(stderr, "?core %d: no memory at %o, it has %o words; at PC %06o\n",
			c->id, (unsigned)faultaddr, c->size, (unsigned)((pc-1) & RT));
		if(quiet) {
			pc = (pc-1) & RT;
			c->state = C_HALT;	/* DDT can look at it */
		} else if(c->watched) {
			pc = (pc-1) & RT;
			c->held = 1;		/* and so can the core that watches it */
			tellholders(c);
		} else {
			if(c->id == 0)
				exitcode = 1;
			endcore(c);
		}
		return done;
	}
	inslice = 1;
	while(n-- > 0 && c->state == C_RUN && !stopped && !c->held) {
		inst = mem[pc];
		pc = (pc+1) & RT;
		ninst++;
		done++;
		exec(inst);
		if(c == dpcore && authentic) {	/* the display keeps step with its program */
			now += 2.5;
			lds1_run_until(now);
		}
	}
	inslice = 0;
	if(stopped && c->state != C_DEAD) {
		if(halted && quiet)
			c->state = C_HALT;	/* DDT may want to go on from there */
		else if(c->watched && !exited && c->id != 0) {
			/* a HALT, or something it could not do: the core
			 * that watches it finds it stopped there */
			if(!halted)
				pc = (pc-1) & RT;
			stopped = halted = 0;
			c->held = 1;
			tellholders(c);
		} else
			endcore(c);
		exited = 0;
	}
	return done;
}

/* The cores have had a turn: most did most instructions, of which
 * ndp were the display's core's and are counted already. */
static void
elapse(int most, int ndp)
{
	int i;

	if(dpcore && authentic) {
		if(most > ndp)
			now += (most - ndp) * 2.5;
		lds1_run_until(now);
		if(now - lastpace > 5000)
			pace();
	} else if(dpcore) {
		/* the garden's own pace: the cores as fast as they go, the
		 * display given the time that has really passed */
		clocknow();
		lds1_run_until(now);
		screentick();
	} else {
		clocknow();
		screentick();
	}
	for(i = 0; i < ncores; i++)
		if(cores[i]->state == C_WAIT && cores[i]->wtime && cores[i]->wtime <= now)
			wake(cores[i]);
}

/* Nobody can run.  If there is something to wait for (the host, a
 * time, the display going on by itself) wait for it, and say so. */
static int
idle(void)
{
	struct pollfd p[NCORE*4];
	double first, step;
	int i, j, n, dp;

	n = 0;
	first = 0;
	for(i = 0; i < ncores; i++) {
		if(cores[i]->state != C_WAIT)
			continue;
		for(j = 0; j < cores[i]->nwhost && n < NCORE*4; j++) {
			p[n].fd = cores[i]->whost[j];
			p[n++].events = POLLIN;
		}
		if(cores[i]->wtime && (first == 0 || cores[i]->wtime < first))
			first = cores[i]->wtime;
	}
	dp = dpcore && lds1_running();
	if(n == 0 && first == 0 && !dp)
		return 0;
	if(dpcore && authentic) {
		/* a millisecond of the display's time, or up to the first waker */
		step = 1000;
		if(first && first - now < step)
			step = first > now ? first - now : 0;
		now += step;
		lds1_run_until(now);
		pace();
		if(n)
			poll(p, n, 0);
	} else {
		int ms;
		clocknow();
		ms = first ? (first > now ? (int)((first - now)/1000) + 1 : 0) : -1;
		if(rascore && (ms < 0 || ms > 16))
			ms = 16;	/* the screen is to be looked after meanwhile */
		if(dpcore && (ms < 0 || ms > 4))
			ms = 4;		/* and the display goes on drawing */
		poll(p, n, ms);
		clocknow();
		if(dpcore)
			lds1_run_until(now);
		screentick();
	}
	for(i = 0; i < ncores; i++)
		if(cores[i]->state == C_WAIT && (cores[i]->nwhost || cores[i]->wtime && cores[i]->wtime <= now))
			wake(cores[i]);
	return 1;
}

static void
deadlock(void)
{
	Core *c;
	int i;

	fflush(stdout);
	fprintf(stderr, "?everybody waits\n");
	for(i = 0; i < ncores; i++) {
		c = cores[i];
		if(c->state != C_WAIT)
			continue;
		fprintf(stderr, " core %d at %06o", c->id, c->pc);
		if(c->wend && c->wend->peer)
			fprintf(stderr, " to %s core %d", c->wdir == 'r' ? "read from" : "write to", c->wend->peer->core->id);
		fprintf(stderr, "\n");
	}
}

/* Run all the cores until they are done, and the display until its
 * program stops.  The first core's exit code is the garden's. */
static int
runcores(void)
{
	int i, n, most, ndp, alive;

	for(;;) {
		most = ndp = alive = 0;
		for(i = 0; i < ncores; i++) {
			if(cores[i]->state == C_RUN && !cores[i]->held) {
				n = slice(cores[i], QUANTUM);
				if(n > most) most = n;
				if(cores[i] == dpcore) ndp = n;
			}
			if(cores[i]->state != C_DEAD)
				alive = 1;
		}
		if(most)
			elapse(most, ndp);
		if(timelimit && clocknow() >= timelimit || screen_quit())
			break;
		if(!alive && !(dpcore && lds1_running()))
			break;
		if(!most && !idle()) {
			/* cores held with nobody left to let them go are over */
			n = 0;
			for(i = 0; i < ncores; i++)
				if(cores[i]->held && cores[i]->state != C_DEAD) {
					switchto(cores[i]);
					endcore(cores[i]);
					n++;
				}
			if(n)
				continue;
			deadlock();
			switchto(cores[0]);
			return 3;
		}
	}
	if(dpcore)
		lds1_present();
	if(noscreen) {
		long f, l;
		screen_stats(&f, &l);
		fprintf(stderr, "%ld refreshes, %ld lines\n", f, l);
	}
	switchto(cores[0]);
	return exitcode;
}

/* For DDT, which watches one core: one instruction of it if it can
 * run (1), or the others get on with theirs (0), or nothing at all
 * can happen (-1). */
int
tick(void)
{
	Core *c;
	int i, n, most, ran;

	/* the watched core first, so that what it has just done to the
	 * others has had its effect when DDT looks */
	c = cores[focus];
	ran = 0;
	if(c->state == C_RUN) {
		slice(c, 1);
		ran = 1;
	}
	most = 0;
	for(i = 0; i < ncores; i++)
		if(i != focus && cores[i]->state == C_RUN && !cores[i]->held) {
			n = slice(cores[i], 200);
			if(n > most) most = n;
		}
	if(ran || most)
		elapse(most > ran ? most : ran, c == dpcore ? ran : 0);
	switchto(c);
	if(ran)
		return 1;
	if(c->state == C_DEAD || c->state == C_HALT || most)
		return 0;
	if(idle()) {
		switchto(c);
		return 0;
	}
	return -1;
}

/* DDT wants the core it watches to go on: to try again whatever it was
 * waiting for, or to leave the HALT behind. */
void
retry(void)
{
	Core *c = cores[focus];
	int i;

	if(c->state == C_DEAD && focus == 0)	/* started again after it was done */
		for(i = 0; i < 3; i++)
			if(c->fd[i].type == FD_FREE) {
				c->fd[i].type = FD_HOST;
				c->fd[i].host = i;
			}
	c->state = C_RUN;
}

/* A core's whole memory as a picture: 1024 by 1024 points of colour,
 * four to a word, 400 words to a line.  The first three octal digits
 * of a word are its first point, so an instruction's operation is a
 * colour. */
void
showcore(Core *c)
{
	if(c == NULL) {
		if(coreimage) {
			coreimage = 0;
			rascore = NULL;
			screen_raster(NULL, 0, 0, 0);
		}
		return;
	}
	if(rascore && !coreimage)
		return;		/* a program has the screen */
	coreimage = 1;
	rascore = c;
	screen_raster(c->m, 1024, c->size/0400, 9);	/* a smaller core is a lower picture */
}

/* DDT's :image, and what it does while it waits for a key */
int
ddtimage(void)
{
	if(coreimage)
		showcore(NULL);
	else
		showcore(cores[focus]);
	return coreimage;
}

void
ddtidle(void)
{
	screentick();
}

/* DDT turns to another core. */
int
setfocus(int n)
{
	if(n < 0 || n >= ncores)
		return -1;
	focus = n;
	switchto(cores[n]);
	if(coreimage)
		showcore(cores[n]);
	return 0;
}

/* What a core is doing, in a few characters, for DDT's list: R it
 * can run, <n it waits to read from core n, >n to write to it, < for
 * something from outside, ? for the first of several, H halted,
 * - done.  Nil when there is no such core. */
char*
coresays(int n, uint32_t *where)
{
	static char s[32];
	Core *c;

	if(n < 0 || n >= ncores)
		return NULL;
	c = cores[n];
	*where = c == cur ? pc : c->pc;
	switch(c->state) {
	case C_RUN: return "R";
	case C_DEAD: return "-";
	case C_HALT: return "H";
	}
	if(c->wend && c->wend->peer) {
		sprintf(s, "%c%d", c->wdir == 'r' ? '<' : '>', c->wend->peer->core->id);
		return s;
	}
	if(c->wdir == 'a')
		return "?";
	return "<";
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
		/* A program of another system has its calls where ours are.
		 * With that system's calls loaded into its core (-p), what
		 * it does below them goes to them, as an LUUO would, and
		 * ours are for them to use. */
		if(compat && op >= 040 && ((pc-1) & RT) < compat) {
			mem[compat] = (W)op<<27 | (W)ac<<23 | ea;
			mem[compat+1] = pc;
			pc = compat + 2;
			return;
		}
		if(!testmode && op >= 040 && op <= 052) { uuo(op, ac, ea); return; }
		if(op >= 001 && op <= 037 || mem[041] != 0 && !testmode) {
			/* LUUO, the real thing.  The operations we have no use
			 * for ourselves, 000 and 053 to 077, go the same way if
			 * the program has put something at 41 to take them: the
			 * programs of the bare machine and of ITS use them for
			 * their own purposes (MIDAS reports its errors so). */
			mem[040] = (W)op<<27 | (W)ac<<23 | ea;
			inst = mem[041];
			goto again;
		}
		die("illegal UUO", inst);
		return;

	case 1:
		switch(op) {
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
						if(!quiet && !(cur->watched && cur->id != 0))	/* a watched core's watcher says so */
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
		/* Device 130 is the display.  The first core to speak to it has
		 * it, and its memory is the memory the display works in. */
		if(!testmode && (inst>>24 & 0774) == 0130 && (dpcore == NULL || dpcore == cur)) {
			if(dpcore == NULL) {
				clocknow();
				dpcore = cur;
				lds1_attach(cur->m);
			}
			switch(inst>>23 & 7) {
			case 3: lds1_datao(mem[ea]); break;			/* DATAO */
			case 4: lds1_cono(ea); break;				/* CONO */
			case 5: mem[ea] = lds1_coni(); break;			/* CONI */
			case 6: if((lds1_coni() & ea) == 0) pc = (pc+1) & RT; break;	/* CONSZ */
			case 7: if((lds1_coni() & ea) != 0) pc = (pc+1) & RT; break;	/* CONSO */
			}
			return;
		}
		/* Device 120 is the teletype of the bare machine, for the
		 * programs that were written for one (DDT): what a core reads
		 * and types, by the instructions that asked the hardware.  A
		 * program that stands waiting for a key, CONSO TTY,40 and a
		 * jump back, is made to wait as a call would. */
		if(!testmode && (inst>>24 & 0774) == 0120) {
			Fd *f = &cur->fd[0];
			int ready = f->type == FD_HOST ? hostready(f->host) :
				f->type == FD_CHAN ? chanready(f->end) : 0;
			W st = 010 | (ready ? 040 : 0), save;
			int r;
			if(!ttyasked) {
				ttyasked = 1;
				ttyask(1, 021);		/* keys as they come */
			}
			calling();
			switch(inst>>23 & 7) {
			case 1:		/* DATAI */
				/* what is in the teletype's buffer: with no key
				 * there, nothing, and no waiting.  DDT reads so
				 * when it starts, to be rid of a leftover. */
				if(!ready) {
					mem[ea] = 0;
					break;
				}
				r = chanio('r', 0, ea, ea, M_WORD);
				if(r == 0) waitcall();
				else if(r != 1) { stopped = 1; exited = 1; }	/* no more typing */
				else if(mem[ea] == 012 && f->type == FD_HOST && !ttyraw)
					mem[ea] = 015;	/* a line's end from a file */
				break;
			case 3:		/* DATAO */
				save = mem[ea];
				mem[ea] &= 0177;
				if(chanio('w', 1, ea, ea, M_WORD) == 0) waitcall();
				mem[ea] = save;
				break;
			case 5: mem[ea] = st; break;				/* CONI */
			case 6: if((st & ea) == 0) pc = (pc+1) & RT; break;	/* CONSZ */
			case 7:							/* CONSO */
				if(st & ea)
					pc = (pc+1) & RT;
				else if(ea & 040) {
					if(f->type == FD_HOST && cur->nwhost < NFD)
						cur->whost[cur->nwhost++] = f->host;
					cur->wdir = 'a';
					waitcall();
				}
				break;
			}
			return;
		}
		/* the processor and its interrupts (devices 0 and 4): a
		 * program may set them as it likes, there are none */
		if(!testmode && (inst>>24 & 0770) == 0) {
			switch(inst>>23 & 7) {
			case 5: mem[ea] = 0; break;
			case 6: pc = (pc+1) & RT; break;
			}
			return;
		}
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
/*
 * A program as ITS keeps it and as it comes from there: the file in
 * the "evacuate" form that carries 36-bit words in octets (the nts
 * tools' and its-build's), the words in SBLK format as MIDAS and STINK
 * write them.  That is, perhaps, a loader, which ends with JRST 1;
 * blocks of -count,,address, the words, and a checksum; a word that
 * is not negative, the instruction to start with; and the symbols.
 */
static size_t
evacuate(const unsigned char *b, size_t n, W *out, size_t max)
{
	size_t i = 0, nw = 0;
	int eof = 0, have = 0, bits, o, k, ns, seq[2];
	W w, left = 0;

	while(!eof && nw < max) {
		w = 0;
		bits = 0;
		if(have) { w = left; bits = 7; have = 0; }
		while(bits < 36) {
			if(i < n)
				o = b[i++];
			else {
				o = -1;
				eof = 1;
				if(bits == 0)
					return nw;
			}
			ns = 0;
			if(o == 012) { seq[0] = 015; seq[1] = 012; ns = 2; }
			else if(o == 015) { seq[0] = 012; ns = 1; }
			else if(o <= 0176) { seq[0] = o & 0177; ns = 1; }
			else if(o == 0177) { seq[0] = 0177; seq[1] = 7; ns = 2; }
			else if(o == 0207) { seq[0] = 0177; seq[1] = 0177; ns = 2; }
			else if(o == 0212) { seq[0] = 0177; seq[1] = 015; ns = 2; }
			else if(o == 0215) { seq[0] = 0177; seq[1] = 012; ns = 2; }
			else if(o <= 0355) { seq[0] = 0177; seq[1] = o - 0200; ns = 2; }
			else if(o == 0356) { seq[0] = 015; ns = 1; }
			else if(o == 0357) { seq[0] = 0177; ns = 1; }
			else {
				if(bits)
					return 0;	/* not such a file */
				w = o & 017;
				for(k = 0; k < 4; k++)
					w = w<<8 | (i+k < n ? b[i+k] : 0);
				i += 4;
				bits = 36;
			}
			for(k = 0; k < ns; k++) {
				w = w<<7 | seq[k];
				bits += 7;
			}
			if(bits == 35) {
				w <<= 1;
				bits++;
			} else if(bits == 42) {
				left = w & 0177;
				have = 1;
				w = (w>>7)<<1;
			}
		}
		out[nw++] = w & FW;
	}
	return nw;
}

/* a name of six characters as MIDAS packs it */
static void
unsquoze(W w, char *s)
{
	static const char tab[] = " 0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ.$%";
	char t[7];
	int i;

	w &= 037777777777;
	for(i = 5; i >= 0; i--) {
		t[i] = tab[w % 050];
		w /= 050;
	}
	t[6] = 0;
	for(i = 5; i >= 0 && t[i] == ' '; i--)
		t[i] = 0;
	for(i = 0; t[i] == ' '; i++);
	strcpy(s, t + i);
}

/* -1: not such a file.  With syms, the symbols are written there as
 * DDT reads them, and nothing is loaded. */
static int
loadsblk(FILE *f, FILE *syms)
{
	static unsigned char buf[4<<20];
	static W w[01000000];
	size_t n, nw, i, k, cnt;
	uint32_t a;
	W sum;
	int start;
	char name[8];

	n = fread(buf, 1, sizeof buf, f);
	/* or the words written out, twelve octal digits to a line, as the
	 * garden's MIDAS does it (midas/gio.midas) */
	for(k = 0; k < 12 && k < n && buf[k] >= '0' && buf[k] <= '7'; k++);
	if(k == 12 && n > 12 && buf[12] == '\n') {
		nw = 0;
		for(i = 0; i + 12 < n && nw < 01000000; i += 13) {
			W x = 0;
			for(k = 0; k < 12; k++)
				x = x<<3 | (buf[i+k] - '0');
			w[nw++] = x;
		}
	} else
		nw = evacuate(buf, n, w, 01000000);
	i = 0;
	for(k = 0; k < nw && k < 400; k++)
		if(w[k] == 0254000000001) {	/* JRST 1: the loader is over */
			i = k + 1;
			break;
		}
	if(i >= nw || !(w[i] & SGN))
		return -1;
	/* the first block's checksum says whether we have understood */
	for(start = -1; i < nw && (w[i] & SGN); i += cnt + 2) {
		cnt = 01000000 - (w[i]>>18);
		a = w[i] & RT;
		if(i + cnt + 1 >= nw)
			return -1;
		sum = 0;
		for(k = i; k <= i + cnt; k++)
			sum = ((sum<<1 | sum>>35) + w[k]) & FW;
		if(sum != w[i + cnt + 1])
			return -1;
		if(syms == NULL)
			for(k = 0; k < cnt; k++)
				mem[(a + k) & RT] = w[i + 1 + k];
	}
	if(i < nw)
		start = w[i++] & RT;
	/* the symbols: a block for address 0, names and values in pairs */
	/* MIDAS writes them a few to a block, STINK all in one */
	while(syms && i < nw && (w[i] & SGN) && w[i] != FW) {
		cnt = 01000000 - (w[i]>>18);
		for(k = 0; k + 1 < cnt && i + 2 + k < nw; k += 2) {
			unsquoze(w[i + 1 + k], name);
			if(name[0] && (w[i + 1 + k]>>32) != 0)	/* no flags: a program's name */
				fprintf(syms, " 10 %s %llo\n", name, (unsigned long long)(w[i + 2 + k] & RT));
		}
		i += cnt + 2;
	}
	return start;
}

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
		if(c == 'd')
			start = loadoct(f);
		else if((start = loadsblk(f, NULL)) < 0) {	/* from ITS; or else ours */
			rewind(f);
			start = loadsav(f);
		}
	}
	fclose(f);
	return start;
}

int ddtmain(int argc, char *argv[]);
static int wantimage;
static char *compatfile;
static int dump;

/* The display's view of the garden: memory is attached when a core first
 * speaks to device 130 (lds1_attach), what it draws goes to the screen,
 * and run10 has no priority interrupts. */
static void dp_line(void *h, int x0, int y0, int x1, int y1, int z) { (void)h; (void)z; screen_line(x0, y0, x1, y1); }
static void dp_point(void *h, int x, int y, int z) { (void)h; (void)z; screen_point(x, y); }
static void dp_refresh(void *h) { (void)h; screen_present(); }
static Lds1Host gardenhost = { NULL, NULL, NULL, NULL, dp_line, dp_point, dp_refresh, NULL };

int
main(int argc, char *argv[])
{
	int start;
	char *p;

	initcores();
	wallbase = wall();
	lds1_host(&gardenhost);
	lds1_powerup();
	lds1_speed(32);		/* until -a says otherwise */

	/* run10 -d prog, or called by the name ddt: the debugger */
	p = strrchr(argv[0], '/');
	p = p ? p+1 : argv[0];
	if(strcmp(p, "ddt") == 0)
		return ddtmain(argc, argv);
	if(argc > 1 && strcmp(argv[1], "-d") == 0)
		return ddtmain(argc-1, argv+1);

	while(argc > 1 && argv[1][0] == '-') {
		if(strcmp(argv[1], "-t") == 0) trace = 1;
		/* the screen, and how time passes */
		else if(strcmp(argv[1], "-L") == 0) lds1_trace(1);
		else if(strcmp(argv[1], "-f") == 0) realtime = 0;
		else if(strcmp(argv[1], "-a") == 0) authentic = 1;
		else if(strcmp(argv[1], "-T") == 0 && argc > 2) { timelimit = atof(argv[2]) * 1e6; argc--; argv++; }
		else if(strcmp(argv[1], "-n") == 0) { noscreen = 1; screen_none(); }
		else if(strcmp(argv[1], "-Y") == 0 && argc > 2) {
			/* the symbols of a program from ITS, as DDT wants them */
			FILE *f = fopen(argv[2], "rb");
			if(f == NULL) { perror(argv[2]); return 1; }
			return loadsblk(f, stdout) < 0;
		}
		else if(strcmp(argv[1], "-i") == 0) wantimage = 1;
		else if(strcmp(argv[1], "-p") == 0 && argc > 2) { compatfile = argv[2]; argc--; argv++; }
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
				"       for a program with a picture:\n"
				"       -n  no screen, say at the end what was drawn\n"
				"       -i  the core as a picture: 1024 by 1024, four points of colour to a word\n"
				"       -a  as in 1970: 2.5 microseconds an instruction, the display at its own speed\n"
				"       -f  with -a, not held to the clock   -T seconds  stop then   -L  trace the display\n"
				"       run10 -d [prog [args]]	DDT; also as ddt\n"
				"       run10 -T <vectors\n");
		return 2;
	}
	hostargc = argc-1;
	hostargv = argv+1;

	start = loadfile(argv[1]);
	if(start >= 0 && compatfile) {
		if(loadfile(compatfile) < 0)
			return 1;
		compat = 0700000;
	}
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
	if(authentic)
		lds1_speed(1);
	if(wantimage)
		showcore(cores[0]);
	start = runcores();
	fflush(stdout);
	if(trace)
		fprintf(stderr, "%"PRIu64" instructions\n", ninst);
	return start;
}
