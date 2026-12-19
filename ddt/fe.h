#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <ctype.h>
#include "pdp6common.h"

#define nil NULL

typedef uint64_t u64, word;
typedef uint32_t u32, hword;
typedef uint16_t u16;
typedef uint8_t u8;

#define LT 0777777000000
#define RT 0777777
#define FW (LT|RT)
#define F0 0400000000000

#define MAXMEM (256*1024)

/* registers live above memory */
#define PDP_REGS \
	X("PC", APR_PC)\
	X("FLAGS", APR_FLAGS)
#define PDP_REGS_TEST

enum {
	FAKEFAKE = 01000017,
#define X(str, name) name,
PDP_REGS
#undef X
	APR_END,
};

extern hword starta;
extern int started;
extern char *helpstr, *colhelpstr;
extern struct termios tiosaved;

char *findacsym(word v);
char *findsymval(word v);
char *bop(word wd);
void clearsyms(void);
void defsym(char *name, word value);

int hasinput(int fd);
int raw(int fd);
int reset(int fd);
void quit(void);
void err(char *str);
void typestr(char *str);
void typestrnl(char *str);

void c_listf(int argc, char *argv[]);
void coloncmd(char *line);
void docmd(char *cmd, char *line);

/* the backend, be10.c */
int isrunning(void);
int isstopped(void);
void deposit(hword a, word w);
word examine(hword a);
void cpu_start(hword a);
void cpu_readin(hword a);
void cpu_setpc(hword pc);
void cpu_stopinst(void);
void cpu_stopmem(void);
void cpu_cont(void);
void cpu_nextinst(void);
void cpu_nextmem(void);
void cpu_exec(word inst);
void cpu_ioreset(void);
void cpu_printflags(void);
void fe_svc(void);
void init6(void);
void deinit6(void);
void setbreak(hword a);
void clearbreaks(void);
void loadprog(int argc, char **argv);
void cpu_core(int n);
void cpu_cores(void);
void cpu_nextcore(void);
int cpu_focus(void);
void cpu_idle(void);
int cpu_image(void);
void typeaddr(hword a);
