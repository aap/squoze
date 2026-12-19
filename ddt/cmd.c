/* : commands */
#include "fe.h"

#define MAXOPS 20

static char *ops[MAXOPS];
static int numops;

static void
splitops(char *lp)
{
	numops = 0;
	for(;;){
		while(isspace(*lp)) lp++;
		if(*lp == '\0' || numops == MAXOPS)
			return;
		ops[numops++] = lp;
		while(*lp && !isspace(*lp)) lp++;
		if(*lp) *lp++ = '\0';
	}
}

void
c_load(int argc, char *argv[])
{
	static char *args[MAXOPS];
	int i;
	if(argc < 2)
		err("?A? ");
	for(i = 1; i < argc; i++)	/* the line buffer is reused */
		args[i-1] = strdup(argv[i]);
	loadprog(argc-1, args);
}

void
c_listf(int argc, char *argv[])
{
	reset(0);
	putchar('\n');
	system("ls");
	raw(0);
}

void c_quit(int argc, char *argv[]) { quit(); }
/* the core being looked at as a picture on the screen, on and off */
void c_image(int argc, char *argv[]) { cpu_image(); }

struct {
	char *cmd;
	void (*f)(int, char **);
} cmdtab[] = {
	{ "load", c_load },
	{ "listf", c_listf },
	{ "image", c_image },
	{ "quit", c_quit },
	{ "kill", c_quit },
	{ nil, nil }
};

void
coloncmd(char *line)
{
	int i;

	splitops(line);
	if(numops < 1)
		return;
	for(i = 0; cmdtab[i].cmd; i++)
		if(strcasecmp(ops[0], cmdtab[i].cmd) == 0){
			cmdtab[i].f(numops, ops);
			return;
		}
	err("?? ");
}

void
docmd(char *cmd, char *line)
{
	char buf[256];
	snprintf(buf, sizeof(buf), "%s %s", cmd, line);
	coloncmd(buf);
}

char *helpstr =
"\n\
?         print help\n\
◊?        print colon command help\n\
◊G        start at start address\n\
<loc>◊G   start at <loc>\n\
<loc>◊0G  set PC to <loc>\n\
◊P        continue\n\
↑N        single step\n\
◊↑N       step to B's next operation (threaded code)\n\
◊W        where a B program is: its calls, innermost first\n\
<n>◊J     look at core n: what you examine, step and run is that one\n\
◊J        on to the next core\n\
◊◊V       all the cores: R can run, <n >n waits to read from or write to core n,\n\
          < waits for the outside, ? for the first of several, H halted, - done\n\
<loc>◊B   set breakpoint at <loc>\n\
◊B        remove all breakpoints\n\
↑Z        (while the program runs) back to DDT\n\
<inst>◊X  execute instruction inst\n\
◊F        print flags\n\
◊Q        last quantity\n\
+ - * |   add, subtract, multiply, divide\n\
SPACE ,   assembly field separators\n\
(word)    swap word and add to current full word\n\
/         open\n\
\\         open, don't set .\n\
[         open, constant typeout\n\
]         open, symbolic typeout\n\
!         open, no typeout\n\
TAB       deposit, open\n\
^         deposit, open previous\n\
↑J        deposit, open next\n\
↑M        deposit, close\n\
_         typeout symbolic\n\
=         typeout constant\n\
\"         typeout ASCII\n\
'         typeout SIXBIT\n\
◊S ◊◊S    symbolic mode\n\
◊C ◊◊C    constant mode\n\
◊\" ◊◊\"    ASCII mode\n\
◊' ◊◊'    SIXBIT mode\n\
◊H ◊◊H    half word mode\n\
◊◊Z       zero core\n\
◊L <file> [args]  load program (and its .sym)\n\
↑F        list files\n\
PC, FLAGS are registers; symbols come from the .sym file\n\
";

char *colhelpstr =
"\n\
:load <file> [args]    load program and symbols\n\
:listf                 list files in current directory\n\
:quit                  leave\n\
";
