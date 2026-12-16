/* DDT backend: the run10 interpreter as the machine under the front end. */
#include "fe.h"
#include <unistd.h>
#include <signal.h>
#include <termios.h>
#include <sys/select.h>

/* run10.c */
extern word mem[];
extern uint32_t pc, flags;
extern int stopped, halted, quiet, exitcode, hostargc;
extern char **hostargv;
extern volatile int stopreq;
void exec(word inst);
int loadfile(const char *path);

#define NBREAK 8
static hword breaks[NBREAK];
static int nbreaks;
static int bstep;

int
hasinput(int fd)
{
	fd_set fds;
	struct timeval timeout;

	timeout.tv_sec = 0;
	timeout.tv_usec = 0;
	FD_ZERO(&fds);
	FD_SET(fd, &fds);
	return select(fd+1, &fds, NULL, NULL, &timeout) > 0;
}

void
deposit(hword a, word w)
{
	if(a < 01000000) mem[a] = w & FW;
	else if(a == APR_PC) pc = w & RT;
	else if(a == APR_FLAGS) flags = w & RT;
}

word
examine(hword a)
{
	if(a < 01000000) return mem[a];
	if(a == APR_PC) return pc;
	if(a == APR_FLAGS) return flags;
	return 0;
}

void
setbreak(hword a)
{
	if(nbreaks == NBREAK)
		err(" too many breakpoints ");
	/* A B function is a word pointing at the code behind it.
	 * It is the code that gets executed. */
	if(mem[a] == a+1)
		a++;
	breaks[nbreaks++] = a;
}

void clearbreaks(void) { nbreaks = 0; }

static int
isbreak(hword a)
{
	int i;
	for(i = 0; i < nbreaks; i++)
		if(breaks[i] == a)
			return i+1;
	return 0;
}

static void onsig(int sig) { stopreq = 1; }

/* Run until the program stops, with the terminal handed to it.
 * ^Z (or ^C) gets back to DDT. */
static void
go(int nsteps)
{
	struct termios tio;
	struct sigaction sa, osa1, osa2;
	int first, b;

	fflush(stdout);
	if(nsteps == 0){
		tio = tiosaved;
		tio.c_cc[VINTR] = 'Z' & 037;
		tio.c_cc[VQUIT] = 'C' & 037;
		tio.c_cc[VSUSP] = _POSIX_VDISABLE;
		tcsetattr(0, TCSAFLUSH, &tio);
		write(1, "\n", 1);
	}
	memset(&sa, 0, sizeof(sa));
	sa.sa_handler = onsig;		/* no SA_RESTART: a read comes back */
	sigaction(SIGINT, &sa, &osa1);
	sigaction(SIGQUIT, &sa, &osa2);

	stopped = halted = 0;
	stopreq = 0;
	exitcode = 0;
	quiet = 1;
	b = 0;
	for(first = 1; !stopped && !stopreq; first = 0){
		if(!first && (b = isbreak(pc), b))
			break;
		word inst = mem[pc];
		pc = (pc+1) & RT;
		exec(inst);
		if(nsteps && --nsteps == 0)
			break;
		if(bstep && bop(mem[pc]))
			break;
	}
	fflush(stdout);

	sigaction(SIGINT, &osa1, nil);
	sigaction(SIGQUIT, &osa2, nil);
	if(tio.c_cc[VSUSP] == _POSIX_VDISABLE || nsteps == 0){
		tcsetattr(0, TCSAFLUSH, &tiosaved);
		raw(0);
	}
	if(b){
		char s[20];
		sprintf(s, "\r\n$%dB; ", b);
		typestr(s);
	}else if(stopped && !halted){
		char s[30];
		sprintf(s, "\r\nexit %d ", exitcode);
		typestr(s);
	}
}

int isrunning(void) { return 0; }
int isstopped(void) { return 0; }
void cpu_start(hword a) { pc = a; go(0); }
void cpu_setpc(hword a) { pc = a; }
void cpu_cont(void) { go(0); }
void cpu_nextinst(void) { go(1); }
/* $^N: on to the next operation of B's threaded code */
void
cpu_nextmem(void)
{
	bstep = 1;
	go(50000000);
	bstep = 0;
}
void cpu_stopinst(void) {}
void cpu_stopmem(void) {}
void cpu_ioreset(void) {}
void cpu_readin(hword a) { err(" no read-in here "); }

void
cpu_exec(word inst)
{
	stopped = 0;
	exec(inst);
	fflush(stdout);
}

void
cpu_printflags(void)
{
	static char *names[] = { "OV", "CRY0", "CRY1", "FOV", "BIS", "USER",
		"UIO", nil, nil, nil, nil, "FXU", "DCK" };
	int i;
	typestr("\r\n");
	for(i = 0; i < 13; i++)
		if(names[i] && flags & 0400000>>i){
			typestr(names[i]);
			typestr(" ");
		}
	typestr("\r\n");
}

void fe_svc(void) { usleep(2000); }
void init6(void) {}
void deinit6(void) {}

/* Load a program and the symbols in the .sym file next to it.
 * Lines are "type name value" as ld6 prints them (type 10 is a
 * label), which link.lisp writes too. */
void
loadprog(int argc, char **argv)
{
	char path[1024], name[100], *p;
	unsigned type;
	unsigned long long v;
	FILE *f;
	int start;

	memset(mem, 0, 01000000*sizeof(word));
	start = loadfile(argv[0]);
	if(start < 0){
		printf("can't load %s\r\n", argv[0]);
		return;
	}
	hostargc = argc;
	hostargv = argv;
	starta = start;
	pc = start;
	flags = 010000;

	clearsyms();
	snprintf(path, sizeof(path)-4, "%s", argv[0]);
	p = strrchr(path, '.');
	if(p == nil || strchr(p, '/'))
		p = path + strlen(path);
	strcpy(p, ".sym");
	if(f = fopen(path, "r"), f == nil)
		return;
	while(fscanf(f, "%o %99s %llo", &type, name, &v) == 3)
		if(type == 010 && v >= 020)
			defsym(name, v);
	fclose(f);
}
