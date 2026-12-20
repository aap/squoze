#include <fcntl.h>
#include <termios.h>
#include <unistd.h>
#include <setjmp.h>

#include "fe.h"

/*
 * DDT for run10.  This is the front end of the PDP-6/KA10 FPGA
 * (fpdpga/host/fe), with the backend replaced by the run10 interpreter
 * (be10.c) and symbols and breakpoints added.
 */

struct termios tiosaved;
char erasec, killc, intrc;
jmp_buf errjmp;

int
raw(int fd)
{
	struct termios tio;
	if(tcgetattr(fd, &tio) < 0) return -1;
	tiosaved = tio;
	cfmakeraw(&tio);
	if(tcsetattr(fd, TCSAFLUSH, &tio) < 0) return -1;
	return 0;
}

int
reset(int fd)
{
	if(tcsetattr(0, TCSAFLUSH, &tiosaved) < 0) return -1;
	return 0;
}

#define ALT 033

char
tyi(void)
{
	char c;
	read(0, &c, 1);
	return c;
}

#define CTL(c) ((c) & 037)

void
tyo_(char c)
{
	write(1, &c, 1);
}

void
tyo(char c)
{
	static char *alt = "◊";
	static char *ctrl = "↑";

	if(c < 040){
		switch(c){
		case ALT:
			write(1, alt, strlen(alt));
			return;
		case CTL('J'):
			write(1, &c, 1);
			c = CTL('M');
		case CTL('M'):
		case CTL('H'):
		case CTL('I'):
			write(1, &c, 1);
			break;
		default:
			write(1, ctrl, strlen(ctrl));
			c += 0100;
			write(1, &c, 1);
		}
	}else
		write(1, &c, 1);
}

#define ADDRMASK 03777777

enum {
	BUF_ERR = ~0,
	BUF_EMPTY = ~0-1,

	/* typeout modes */
	MODE_NONE = 0,
	MODE_NUM,
	MODE_HALF,
	MODE_SYM,
	MODE_ASCII,
	MODE_SIXBIT,
	MODE_SQUOZE,
	MODE_FLOAT,

	/* flags */
	CF = 1,		// one altmode
	CCF = 2,	// two altmodes

	/* fields */
	F_A = 1,
	F_I = 2,
	F_AC = 4,
	F_FW = 8,

	/* line modes */
	LM_COLON = 1,
	LM_LOAD,
	LM_DUMP,
	LM_MOUNT,
	LM_UNMOUNT
};

#define BUFLEN 200

char buf[BUFLEN+1];
char *bufstart;
int nbuf;

static int flags;
char ch;
int base = 8;
hword dot;
hword addr;
int opened;
word q;
word number;
int hasnum;
int permmode = MODE_SYM;
int curmode;
struct Assembler
{
	word fields[4];
	int f;

	word exp;
	int op;
	int gotexp;
};
struct Assembler as;
struct Assembler astack[8];
int asp;
hword starta;
int linemode;

void
typenum(word n)
{
	word d;
	d = n % base;
	n /= base;
	if(n)
		typenum(n);
	tyo(d + '0');
}

void
typestr(char *str)
{
	while(*str)
		tyo(*str++);
}

void
typestrnl(char *str)
{
	while(*str){
		if(*str == '\n')
			tyo('\r');
		tyo(*str++);
	}
}

void
typestrnl_(char *str)
{
	while(*str){
		if(*str == '\n')
			tyo_('\r');
		tyo_(*str++);
	}
}

void
err(char *str)
{
	typestr(str);
	longjmp(errjmp, 0);
}

void
num(void)
{
	number = number*base + ch-'0';
	hasnum = 1;
}

void
ins(void)
{
	buf[nbuf++] = ch;
	nbuf %= BUFLEN;
	buf[nbuf] = '\0';
}

word
parsenum(void)
{
	word w;
	char *c;

	w = 0;
	for(c = bufstart; c < &buf[nbuf]; c++){
		if(*c >= '0' && *c <= '9')
			w = w*base + *c-'0';
		else
			return BUF_ERR;
		w &= 0777777777777;
	}
	return w;
}

typedef struct Symbol Symbol;
struct Symbol
{
	char *sym;
	word value;
};

Symbol symtab[] = {
	/* some more instructions */
	{ "HALT", 0254200000000 },

#define X(str, name) { str, name },
PDP_REGS
PDP_REGS_TEST
#undef X

	{ nil, 0 },
};

/* The program's symbols, from the .sym file next to it */
Symbol *usyms;
int nusyms;

void
clearsyms(void)
{
	nusyms = 0;
}

void
defsym(char *name, word value)
{
	usyms = realloc(usyms, (nusyms+1)*sizeof(Symbol));
	usyms[nusyms].sym = strdup(name);
	usyms[nusyms].value = value;
	nusyms++;
}

// for disasm
char *findacsym(word v) { return nil; }

/* symbol or symbol+offset for an address, nil if nothing is near */
char*
findsymval(word v)
{
	static char s[100];
	Symbol *best;
	int i;

	best = nil;
	for(i = 0; i < nusyms; i++)
		if(usyms[i].value <= v &&
		   (best == nil || usyms[i].value > best->value))
			best = &usyms[i];
	if(best == nil || v < 020 || v - best->value >= 01000)
		return nil;
	if(v == best->value)
		return best->sym;
	sprintf(s, "%s+%llo", best->sym, (unsigned long long)(v - best->value));
	return s;
}

void typeaddr(hword a);
void prword(int mode, word wd);

/* An operation of B's threaded code is a call of the interpreter,
 * JSP 16,b.something.  Its name, or nil. */
char*
bop(word wd)
{
	char *s;

	if((wd & LT) != 0265700000000)
		return nil;
	s = findsymval(wd & RT);
	if(s == nil || s[0] != 'b' || s[1] != '.' || strchr(s, '+'))
		return nil;
	return s;
}

/* $W: where a B program is.  Its frames hang together through the
 * display pointer (accumulator 14): 0(dp) is the caller's dp, 1(dp)
 * where to return to in the caller's code, the arguments begin at 2(dp). */
void
bwhere(void)
{
	hword dp, a, next;
	char *s;
	int i, n;

	dp = examine(014) & RT;
	a = examine(APR_PC);
	s = findsymval(a);
	if(s && s[0] == 'b' && s[1] == '.')	/* in the interpreter: where the code is */
		a = (examine(016) - 1) & RT;
	typestr("\r\n");
	for(n = 0; n < 40 && dp >= 020; n++){
		typeaddr(a);
		next = examine(dp) & RT;
		typestr("\t(");
		for(i = 2; i < 5 && (next < dp ? 1 : dp+i < next); i++){
			if(i > 2) typestr(", ");
			prword(MODE_NUM, examine(dp+i));
		}
		typestr(")\r\n");
		a = examine(dp+1) & RT;
		if(a == 0 || next >= dp || findsymval(a) == nil)
			break;
		dp = next;
	}
}

void
typeaddr(hword a)
{
	char *s;
	if(s = findsymval(a), s)
		typestr(s);
	else
		typenum(a);
}

/* the garden's calls, opcodes 040 and up */
static char *gcalls[] = { ".IN", ".OUT", ".CLOSE", ".CALL", ".SPAWN", ".JOIN", ".WAIT", ".EXIT", ".INW", ".OUTW", ".BREAK" };

word
parsesym(void)
{
	word i;

	if(strcmp(bufstart, ".") == 0)
		return dot;

	for(i = 0; i < nusyms; i++)
		if(strcmp(bufstart, usyms[i].sym) == 0)
			return usyms[i].value;
	for(i = 0; i < nusyms; i++)
		if(strcasecmp(bufstart, usyms[i].sym) == 0)
			return usyms[i].value;
	for(i = 0; symtab[i].sym; i++)
		if(strcasecmp(bufstart, symtab[i].sym) == 0)
			return symtab[i].value;

	for(i = 0; i < 0700; i++)
		if(mnemonics[i] && strcasecmp(mnemonics[i], bufstart) == 0)
			return i << 27;
	for(i = 0; i < 8; i++)
		if(strcasecmp(iomnemonics[i], bufstart) == 0)
			return (word)0700<<27 | i<<23;
	for(i = 0; i < 11; i++)
		if(strcasecmp(gcalls[i], bufstart) == 0)
			return (040+i) << 27;
	return BUF_ERR;
}

void
trimbuf(void)
{
	bufstart = buf;
	while(isspace(*bufstart)) bufstart++;
	while(&buf[nbuf] > bufstart && isspace(buf[nbuf-1])) nbuf--;
	buf[nbuf] = '\0';
}

/* parse input buffer, error if can't parse
 * return 0 if empty */
int
parse(word *t)
{
	word w;

	// this should be unnecessary now
	trimbuf();

	w = parsenum();
	if(bufstart >= &buf[nbuf])
		return 0;
	if((w = parsenum()) == BUF_ERR && (w = parsesym()) == BUF_ERR)
		err("?U? ");
	nbuf = 0;
	*t = w;
	return 1;
}

void
resetexp(void)
{
	as.fields[0] = 0;
	as.fields[1] = 0;
	as.fields[2] = 0;
	as.fields[3] = 0;
	as.f = 0;

	as.exp = 0;
	as.op = 0;
	as.gotexp = 0;
}

void
pushexp(void)
{
	astack[asp] = as;
	asp++;
	if(asp >= 8)
		err(" XXX ");
	resetexp();
}

void
popexp(void)
{
	if(asp < 0)
		err(" XXX ");
	asp--;
	as = astack[asp];
}

/* combine word t into current expression */
void
combine(word t)
{
	switch(as.op){
	case '+':
	default:
		as.exp += t;
		break;
	case '-':
		as.exp -= t;
		break;
	case '*':
		as.exp *= t;
		break;
	case '|':
		as.exp /= t;
		break;
	}
	as.gotexp = 1;
	as.op = 0;
}

/* assemble storage word and set *w
 * if no word, don't change *w and return 0 */
int
endword(word *w)
{
	word t;

	if(!parse(&t)){
		if(!as.gotexp)
			return 0;
		t = 0;
	}
	combine(t);
	if(as.f & (F_FW|F_AC)){
		// add to address field
		as.fields[3] += as.exp;
		as.f |= F_A;
	}else{
		as.fields[0] += as.exp;
		as.f |= F_FW;
	}
	t = as.fields[0];
	if(as.f & F_AC){
		if((t & 0700000000000) == 0700000000000)
			t += (as.fields[1]&0774)<<24;
		else
			t += (as.fields[1]&017)<<23;
	}
	if(as.f & F_I)
		if((t & 020000000) == 0)
			t += as.fields[2]&020000000;
	if(as.f & F_A)
		t = (t&LT) + ((t+as.fields[3])&RT);
	t &= LT|RT;
	*w = t;
	resetexp();
	return 1;
}

void
prword(int mode, word wd)
{
	int i;
	char c;
	char s[7];
	double f;

	switch(mode){
	case MODE_ASCII:
		tyo(ALT);
		tyo('0' + (wd&1));
		tyo('"');
		for(i = 0; i < 5; i++){
			c = (wd >> ((7*(4-i))+1)) & 0177;
			if(c < 040 || c == 0177){
				tyo('^');
				tyo(c ^ 0100);
			}else
				tyo(c);
		} 
		tyo(ALT);
		break;

	case MODE_SIXBIT:
		tyo(ALT);
		tyo('1');
		tyo('\'');
		for(i = 0; i < 6; i++){
			c = (wd >> (6*(5-i))) & 077;
			tyo(c + 040);
		} 
		tyo(ALT);
		break;

	case MODE_SQUOZE:
		tyo(ALT);
		typenum(unrad50(wd, s));
		tyo('&');
		typestr(s);
		tyo(ALT);
		break;

		break;

	case MODE_SYM:
		if((wd & LT) == 0 && findsymval(wd))
			typestr(findsymval(wd));
		else if(bop(wd))
			typestr(bop(wd));	/* B's threaded code: b.x for JSP 16,b.x */
		else if((wd>>27) >= 040 && (wd>>27) <= 052){
			/* the garden's calls */
			char sbuf[100], *sy;
			int n = sprintf(sbuf, "%s ", gcalls[(wd>>27) - 040]);
			if((wd>>27) == 043 && (wd & 037000000) == 0){
				/* a call by name: the name is the second word of its block */
				word nm = examine(((wd & RT) + 1) & RT);
				int i;
				sbuf[n++] = '[';
				for(i = 30; i >= 0; i -= 6)
					if(nm>>i & 077)
						sbuf[n++] = (nm>>i & 077) + 040;
				sbuf[n++] = ']';
				sbuf[n] = 0;
				typestr(sbuf);
			}else{
			if((wd>>27) != 043 && (wd>>27) != 047)
				n += sprintf(sbuf+n, "%o,", (int)(wd>>23 & 017));
			if(wd & 020000000) n += sprintf(sbuf+n, "@");
			sy = findsymval(wd & RT);
			if(sy && (wd & RT) >= 020) n += sprintf(sbuf+n, "%s", sy);
			else if((wd & RT) || (wd>>27) == 047) n += sprintf(sbuf+n, "%o", (int)(wd & RT));
			if(wd>>18 & 017) n += sprintf(sbuf+n, "(%o)", (int)(wd>>18 & 017));
			typestr(sbuf);
			}
		}
		else
			typestr(disasm(wd));
		break;

	case MODE_HALF:
		tyo('(');
		typenum(wd&0777777);
		tyo(')');
		typenum((wd>>18)&0777777);
		break;

	case MODE_FLOAT:
		f = pdptod(wd);
		printf("%lf", f);
		fflush(stdout);
		break;

	default:
		typenum(wd);
	}
}

void
typeout(int mode)
{
	endword(&q);
	prword(mode, q);
	typestr("   ");
}

void
propen(hword a)
{
	prword(curmode, a);
	tyo('/');
}

void
aclose(int ins)
{
	// this is a bit ugly...
	// we don't want ^M to set Q if no location is open
	word t;
	t = q;
	if(endword(&q) && opened && ins)
		deposit(addr, q);
	addr = q & ADDRMASK;
	if(!opened)
		q = t;
	opened = 0;
}

void
aopen(int mode)
{
	opened = 1;
	q = examine(addr);
	typestr("   ");
	if(mode != MODE_NONE)
		typeout(mode);
}

void
modechange(int mode)
{
	curmode = mode;
	if(flags & CCF){
		permmode = mode;
		typestr("   ");
	}
}

void
runline(void)
{
	/* TODO: this can be improved */
	switch(linemode){
	case LM_COLON:
		coloncmd(buf);
		break;
	case LM_LOAD:
		docmd("load", buf);
		break;
	case LM_DUMP:
		docmd("dump", buf);
		break;
	case LM_MOUNT:
		docmd("mount", buf);
		break;
	case LM_UNMOUNT:
		docmd("unmount", buf);
		break;
	}
}

void
zerocore(void)
{
	hword a;
	for(a = 0; a < MAXMEM; a++)
		deposit(a, 0);
	typestr("\r\n");
}

void
quit(void)
{
	reset(0);
	putchar('\n');

	deinit6();
	exit(0);
}

int started;

int
ddtmain(int argc, char *argv[])
{
	char chu;
	word t;

	init6();
	if(argc > 1)
		loadprog(argc-1, argv+1);

	raw(0);
	erasec = tiosaved.c_cc[VERASE];
	killc = tiosaved.c_cc[VKILL];
	intrc = tiosaved.c_cc[VINTR];

	setjmp(errjmp);
	nbuf = 0;
	opened = 0;
	resetexp();
	flags = 0;
	curmode = permmode;
	number = 0;
	hasnum = 0;
	linemode = 0;

	for(;;){
		if(hasinput(0)){
			ch = tyi();
		}else{
			cpu_idle();	/* the screen, if there is one, is looked after */
			if(started && (!isrunning() || isstopped())){
				t = examine(APR_PC);
				/* TODO: maybe do something different on stop? */
				typestrnl("\n");
				if(cpu_focus()){	/* not the first core: say which */
					char cb[16];
					sprintf(cb, "%d: ", cpu_focus());
					typestr(cb);
				}
				typeaddr(t);
				if(!isrunning())
					typestr(">>");
				else
					typestr("<<");
				t = examine(t);
				prword(MODE_SYM, t);
				typestr("   ");

				/* show AC or E */
				if((t&0700000000000) == 0700000000000){
					t = t&RT;
				}else{
					t = t>>23 & 017;
				}
				dot = t;
				prword(MODE_SYM, dot);
				typestr("/   ");
				t = examine(t);
				prword(MODE_SYM, t);
				q = t;
				typestr("    ");
				
				started = 0;
			}
			fe_svc();
		//	usleep(1000);
			continue;
		}

		chu = toupper(ch);
		if(ch == erasec || ch == CTL('H') || ch == CTL('?')){
			/* can't backspace in all cases */
			if((flags & CF) || nbuf <= 0)
				err("\r\n");
			typestr("\b \b");
			nbuf--;
		}else if(ch == killc)
			err("");
		else if(ch == intrc)
			break;
		else if(linemode){
			if(ch == '\r' || ch == '\n'){
				typestrnl("\n");
				runline();
				err("");
			}else{
				tyo(ch);
				ins();
			}
		}else{
			tyo(ch);

			if((flags & CF) == 0 &&
			   (ch >= 'A' && ch <= 'Z' ||
			    ch >= 'a' && ch <= 'z')){
				ins();
			}else switch(chu){
			case ':':
				linemode = LM_COLON;
				nbuf = 0;
				break;
			case 'L':
				tyo(' ');
				linemode = LM_LOAD;
				nbuf = 0;
				break;
			case 'Y':
				tyo(' ');
				linemode = LM_DUMP;
				nbuf = 0;
				break;

			case CTL('F'):
				c_listf(0, nil);
				break;

			case '?':
				typestrnl_(flags & CF ? colhelpstr : helpstr);
				break;

			case CTL('D'):
				err("XXX? ");
				break;

			case '.': case '%': case '$':
				ins();
				break;

			case '0': case '1': case '2': case '3':
			case '4': case '5': case '6': case '7':
			case '8': case '9':
				if(flags & CF){
					num();
					goto keepflags;
				}
				ins();
				break;

			case 'W':
				bwhere();
				break;

			case 'J':
				if(endword(&t))
					cpu_core(t & RT);
				else
					cpu_nextcore();
				break;

			case 'V':
				if(flags & CCF)
					cpu_cores();
				else
					err(" ?? ");
				break;

			case 'F':
				cpu_printflags();
				break;

			case 'B':
				/* loc$B sets a breakpoint, $B removes them all */
				if(endword(&t))
					setbreak(t & RT);
				else
					clearbreaks();
				break;

			case 'G':
				if(!endword(&t))
					t = starta;
				if(flags & CCF)
					starta = t;
				if(hasnum && number == 0)
					cpu_setpc(t);
				else
					cpu_start(t);
				started = 1;
				break;

			case 'R':
				if(!endword(&t))
					t = starta;
				if(flags & CCF)
					starta = t;
				cpu_readin(t);
				started = 1;
				break;

			case CTL('Z'):
				nbuf = 0;
				if(flags & CF)
					cpu_stopmem();
				else
					cpu_stopinst();
				break;

			case 'P':
				endword(&t);
				cpu_cont();
				started = 1;
				break;

			case CTL('N'):
				endword(&t);
				if(flags & CF)
					cpu_nextmem();
				else
					cpu_nextinst();
				started = 1;
				break;

			case 'X':
				if(!endword(&t))
					t = q;
				cpu_exec(t);
				typestrnl("\n");
				break;

			case 'I':
				nbuf = 0;
				cpu_ioreset();
				break;

			case 'Q':
				combine(q);
				break;

			case 'Z':
				if(flags & CCF)
					zerocore();
				else
					err(" ?? ");
				break;

			case ALT:
				if(flags & CF)
					flags |= CCF;
				flags |= CF;
				goto keepflags;

			/* expressions */
			case '+':
			case '-':
			case '*':
			case '|':
				if(!parse(&t)){
					if(ch == '-')
						as.op = '-';
					break;
				}
				combine(t);
				as.op = ch;
				break;
			case '(':
				if(parse(&t))
					combine(t);
				pushexp();
				break;
			case ')':
				t = 0;
				endword(&t);
				popexp();
				if(as.op == 0){
					t = (t&LT)>>18 | (t&RT)<<18;
					as.fields[0] += t;
					as.gotexp = 1;
				}else{
					combine(t);
				}
				as.op = 0;
				break;

			/* word assembly */
			case ' ':
				if(!parse(&t))
					break;
				combine(t);
				if(as.f & F_FW){
					// add to address field
					// if we have a full word already
					as.fields[3] += as.exp;
					as.f |= F_A;
				}else{
					as.fields[0] += as.exp;
					as.f |= F_FW;
				}
				as.exp = 0;
				break;
			case ',':
				if(!parse(&t))
					break;
				combine(t);
				if(as.f & F_AC){
					// add to address field
					// if we have an AC already
					as.fields[3] += as.exp;
					as.f |= F_A;
				}else{
					as.fields[1] += as.exp;
					as.f |= F_AC;
				}
				as.exp = 0;
				break;
			case '@':
				as.fields[2] += 020000000;
				as.f |= F_I;
				as.gotexp = 1;
				break;

			/* opening */
			case '/':
				aclose(0);
				dot = addr;
				aopen(curmode);
				break;
			case '\\':
				aclose(0);
				aopen(curmode);
				break;
			case '[':
				if(flags & CF){
					tyo(' ');
					linemode = LM_MOUNT;
					nbuf = 0;
					break;
				}
				aclose(0);
				dot = addr;
				aopen(MODE_NUM);
				break;
			case ']':
				if(flags & CF){
					tyo(' ');
					linemode = LM_UNMOUNT;
					nbuf = 0;
					break;
				}
				aclose(0);
				dot = addr;
				aopen(MODE_SYM);
				break;
			case '!':
				aclose(0);
				dot = addr;
				aopen(MODE_NONE);
				break;

			case CTL('I'):
				typestrnl("\n");
				aclose(1);
				dot = addr;
				propen(addr);
				aopen(curmode);
				break;
			case '^':
				typestrnl("\n");
				aclose(1);
				dot = (dot-1) & ADDRMASK;
				addr = dot;
				propen(addr);
				aopen(curmode);
				break;
			case CTL('J'):
				tyo('\r');
				aclose(1);
				dot = (dot+1) & ADDRMASK;
				addr = dot;
				propen(addr);
				aopen(curmode);
				break;

			case CTL('M'):
				tyo('\n');
				aclose(1);
				curmode = permmode;
				break;

			/* typeout */
			case '_':
				typeout(MODE_SYM);
				break;
			case '=':
				typeout(MODE_NUM);
				break;
			case ';':
				typeout(MODE_FLOAT);
				break;
			case '"':
				if(flags & CF)
					modechange(MODE_ASCII);
				else
					typeout(MODE_ASCII);
				break;
			case '\'':
				if(flags & CF)
					modechange(MODE_SIXBIT);
				else
					typeout(MODE_SIXBIT);
				break;
			case '&':
				if(flags & CF)
					modechange(MODE_SQUOZE);
				else
					typeout(MODE_SQUOZE);
				break;
			case 'S':
				modechange(MODE_SYM);
				break;
			case 'C':
				modechange(MODE_NUM);
				break;
			case 'H':
				modechange(MODE_HALF);
				break;

			default:
				err(" ?? ");
				break;
			}
		}
		flags = 0;
		number = 0;
		hasnum = 0;
keepflags:;
	}

	quit();

	return 0;
}
