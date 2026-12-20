/*
 * screen.c: the garden's screen, on SDL.
 *
 * SDL was chosen because the same program then runs in a window, on a
 * Linux console with no window system at all (SDL_VIDEODRIVER=kmsdrm),
 * and can be given to a graphics processor later.  Without SDL, or with
 * -n, nothing is shown and what is drawn is only counted.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <signal.h>
#include <termios.h>
#include "screen.h"

enum { MAXLINES = 200000, VSIZE = 768 };

static struct Line { short x0, y0, x1, y1; } lines[MAXLINES];
static int nlines;
static long frames, totlines;
static int none, quit;
static const uint64_t *ras;
static int rasw, rash, rasd;
static double lastshow;
static int mousex, mousey, mouseb;	/* in points of the picture */
static int zoom;		/* how many points of the screen a point of the raster is, each way */
static int fullscreen;
static int keyfd[2] = { -1, -1 };
static int ptrfd[2] = { -1, -1 };

void screen_none(void) { none = 1; }
int screen_quit(void) { return quit; }

void
screen_line(int x0, int y0, int x1, int y1)
{
	if(nlines < MAXLINES) {
		lines[nlines].x0 = x0; lines[nlines].y0 = y0;
		lines[nlines].x1 = x1; lines[nlines].y1 = y1;
		nlines++;
	}
	totlines++;
}

void screen_point(int x, int y) { screen_line(x, y, x, y); totlines--; }

void
screen_stats(long *f, long *l)
{
	*f = frames;
	*l = totlines;
}

#ifdef SDL
#include <SDL.h>

static SDL_Window *win;
static SDL_Renderer *ren;
static SDL_Texture *glow;	/* the refresh display: it fades */
static SDL_Texture *rtex;	/* the raster */
static int rtw, rth;
static int failed;

static void initcolours(void);

/* The pointer is drawn here and not left to the system: its own goes
 * missing on a console after a visit to another one, and this one is
 * the garden's.  # is the line, light, and . the inside, dark, so that
 * it shows on anything. */
static const char *arrow[] = {
	"#           ",
	"##          ",
	"#.#         ",
	"#..#        ",
	"#...#       ",
	"#....#      ",
	"#.....#     ",
	"#......#    ",
	"#.......#   ",
	"#........#  ",
	"#.........# ",
	"#......#####",
	"#...#..#    ",
	"#..# #..#   ",
	"#.#  #..#   ",
	"##    #..#  ",
	"#     #..#  ",
	"       ##   ",
};
enum { ARROWW = 12, ARROWH = 18 };
static SDL_Texture *ptex;
static int ptrx = -100, ptry = -100;	/* where it is on the screen */

static void
initpointer(void)
{
	Uint32 px[ARROWW*ARROWH];
	int x, y;

	for(y = 0; y < ARROWH; y++)
		for(x = 0; x < ARROWW; x++)
			px[y*ARROWW + x] = arrow[y][x] == '#' ? 0xFFFFFFFF :
				arrow[y][x] == '.' ? 0xFF000000 : 0;
	ptex = SDL_CreateTexture(ren, SDL_PIXELFORMAT_ARGB8888, SDL_TEXTUREACCESS_STATIC, ARROWW, ARROWH);
	SDL_UpdateTexture(ptex, NULL, px, ARROWW*sizeof(Uint32));
	SDL_SetTextureBlendMode(ptex, SDL_BLENDMODE_BLEND);
	SDL_ShowCursor(SDL_DISABLE);
}

/*
 * On a console with no window system SDL takes the keyboard away from
 * the terminal, and then control-C and the keys that change consoles
 * do nothing: a program that does not leave by itself has the machine.
 * So the terminal keeps its keyboard (what is typed goes to it too,
 * and is thrown away when we leave), a signal makes us leave in good
 * order, SDL is always shut down, and SQUOZE_LIFE=seconds ends the
 * program after that long whatever it is doing.
 */
static void
hardexit(int sig)
{
	(void)sig;
	_exit(3);
}

/* Shutting SDL down has been seen not to come back on a console.  It
 * gets two seconds; when the program is gone the system takes the
 * screen back by itself. */
static void
leave(void)
{
	signal(SIGALRM, hardexit);
	alarm(2);
	SDL_Quit();
	alarm(0);
	if(isatty(0))
		tcflush(0, TCIFLUSH);
}

static void wantquit(int sig) { (void)sig; quit = 1; }

static void
safety(void)
{
	static const int sigs[] = { SIGINT, SIGTERM, SIGHUP, SIGQUIT };
	struct sigaction sa, old;
	const char *life;
	unsigned i;

	setenv("SDL_INPUT_LINUX_KEEP_KBD", "1", 0);
	SDL_SetHint(SDL_HINT_NO_SIGNAL_HANDLERS, "1");
	memset(&sa, 0, sizeof sa);
	sa.sa_handler = wantquit;
	for(i = 0; i < sizeof sigs/sizeof sigs[0]; i++)
		if(sigaction(sigs[i], NULL, &old) == 0 && old.sa_handler == SIG_DFL)
			sigaction(sigs[i], &sa, NULL);
	if((life = getenv("SQUOZE_LIFE")) != NULL && atoi(life) > 0) {
		signal(SIGALRM, hardexit);	/* nothing of SDL's from here: it may be in the middle of something */
		alarm(atoi(life));
	}
}

static int
scropen(void)
{
	int w, h;

	if(win)
		return 1;
	if(none || failed)
		return 0;
	safety();
	if(SDL_Init(SDL_INIT_VIDEO) < 0) {
		fprintf(stderr, "no screen: %s\n", SDL_GetError());
		failed = 1;
		return 0;
	}
	/* A raster can be shown larger, by whole numbers so that its
	 * points stay square and sharp: SQUOZE_ZOOM=n, and control-alt
	 * with page up and page down.  With nothing said it is 1 in a
	 * window, and on a console as large as fits. */
	zoom = getenv("SQUOZE_ZOOM") ? atoi(getenv("SQUOZE_ZOOM")) : 0;
	fullscreen = strcmp(SDL_GetCurrentVideoDriver(), "KMSDRM") == 0;
	w = ras ? rasw * (zoom > 0 ? zoom : 1) : 768;
	h = ras ? rash * (zoom > 0 ? zoom : 1) : 768;
	atexit(leave);
	win = SDL_CreateWindow("squoze", SDL_WINDOWPOS_UNDEFINED, SDL_WINDOWPOS_UNDEFINED,
		w, h, fullscreen ? SDL_WINDOW_FULLSCREEN_DESKTOP : SDL_WINDOW_RESIZABLE);
	if(win)
		ren = SDL_CreateRenderer(win, -1, 0);
	if(ren == NULL) {
		fprintf(stderr, "no screen: %s\n", SDL_GetError());
		failed = 1;
		return 0;
	}
	initcolours();
	initpointer();
	glow = SDL_CreateTexture(ren, SDL_PIXELFORMAT_ARGB8888, SDL_TEXTUREACCESS_TARGET, VSIZE, VSIZE);
	SDL_SetTextureBlendMode(glow, SDL_BLENDMODE_ADD);
	SDL_SetRenderTarget(ren, glow);
	SDL_SetRenderDrawColor(ren, 0, 0, 0, 255);
	SDL_RenderClear(ren);
	SDL_SetRenderTarget(ren, NULL);
	return 1;
}

/* Where the picture is: never stretched, a point of it is a point of
 * the screen, in the middle of whatever there is. */
static SDL_Rect
place(void)
{
	SDL_Rect r;
	int w, h;

	SDL_GetRendererOutputSize(ren, &w, &h);
	if(!ras) {
		r.w = r.h = VSIZE;
		r.x = (w - r.w)/2;
		r.y = (h - r.h)/2;
		return r;
	}
	if(zoom <= 0) {		/* nothing was said */
		zoom = 1;
		if(fullscreen)
			while((zoom+1)*rasw <= w && (zoom+1)*rash <= h)
				zoom++;
	}
	r.w = rasw*zoom;
	r.h = rash*zoom;
	/* in the middle; or, when it is larger than the screen, moved
	 * by the pointer so that all of it can be reached */
	r.x = r.w <= w ? (w - r.w)/2 : -(int)((long)(ptrx < 0 ? 0 : ptrx)*(r.w - w)/(w > 1 ? w - 1 : 1));
	r.y = r.h <= h ? (h - r.h)/2 : -(int)((long)(ptry < 0 ? 0 : ptry)*(r.h - h)/(h > 1 ? h - 1 : 1));
	return r;
}

/* SQUOZE_KEYLOG=file writes down what the keyboard says, for when a
 * key does not do what it should */
static void
keylog(SDL_Event *e)
{
	static FILE *f;
	static int tried;
	const char *n;

	if(!tried) {
		tried = 1;
		if((n = getenv("SQUOZE_KEYLOG")) != NULL)
			f = fopen(n, "w");
	}
	if(f == NULL)
		return;
	if(e->type == SDL_KEYDOWN || e->type == SDL_KEYUP)
		fprintf(f, "%s sym %x (%s) scancode %d mod %x\n", e->type == SDL_KEYDOWN ? "down" : "up  ",
			(unsigned)e->key.keysym.sym, SDL_GetKeyName(e->key.keysym.sym),
			e->key.keysym.scancode, e->key.keysym.mod);
	else if(e->type == SDL_TEXTINPUT)
		fprintf(f, "text %02x %02x\n", (unsigned char)e->text.text[0], (unsigned char)e->text.text[1]);
	fflush(f);
}

static int ctl;		/* a control key is down */

static void
key(int c)
{
	char b = c;

	if(keyfd[1] >= 0)
		write(keyfd[1], &b, 1);
}

/* Closing the window ends it all, and so does control-alt-backspace,
 * for where there is no window to close.  Escape does too as long as
 * nobody reads the keys. */
static void
input(void)
{
	SDL_Event e;
	SDL_Rect r;
	static int lastx, lasty;
	int x, y, k, i;
	Uint32 b;

	while(SDL_PollEvent(&e)) {
		keylog(&e);
		switch(e.type) {
		case SDL_QUIT:
			quit = 1;
			break;
		case SDL_TEXTINPUT:
			if(!ctl && !(SDL_GetModState() & (KMOD_CTRL|KMOD_ALT)))
				for(i = 0; e.text.text[i]; i++)
					key(e.text.text[i]);
			break;
		case SDL_KEYUP:
			k = e.key.keysym.sym;
			if(k == SDLK_LCTRL || k == SDLK_RCTRL || k == SDLK_CAPSLOCK)
				ctl = 0;
			break;
		case SDL_KEYDOWN:
			k = e.key.keysym.sym;
			/* Control is kept track of here: the key itself, and the
			 * one beside A where it belongs, whatever the host has
			 * made of that.  What SDL says of it is believed too. */
			if(k == SDLK_LCTRL || k == SDLK_RCTRL || k == SDLK_CAPSLOCK) {
				ctl = 1;
				break;
			}
			if(ctl)
				e.key.keysym.mod |= KMOD_LCTRL;
			if(k == SDLK_BACKSPACE && (e.key.keysym.mod & KMOD_CTRL) && (e.key.keysym.mod & KMOD_ALT))
				quit = 1;
			else if((k == SDLK_PAGEUP || k == SDLK_PAGEDOWN) && (e.key.keysym.mod & KMOD_CTRL) && (e.key.keysym.mod & KMOD_ALT)) {
				if(zoom < 1) zoom = 1;
				zoom += k == SDLK_PAGEUP ? 1 : -1;
				if(zoom < 1) zoom = 1;
				if(zoom > 16) zoom = 16;
				if(ras && !fullscreen)	/* the window as large as the picture, if the screen has room */
					SDL_SetWindowSize(win, rasw*zoom, rash*zoom);
			}
			else if(k == SDLK_ESCAPE && (keyfd[1] < 0 || e.key.repeat))
				quit = 1;	/* nobody reads the keys, or it is held down */
			else if(k == SDLK_RETURN || k == SDLK_KP_ENTER) key('\r');
			else if(k == SDLK_BACKSPACE) key('\b');
			else if(k == SDLK_TAB) key('\t');
			else if(k == SDLK_ESCAPE) key(033);
			else if(k == SDLK_DELETE) key(0177);
			else if((e.key.keysym.mod & KMOD_CTRL) && k >= '@' && k < 0177)
				key(k & 037);
			else if((e.key.keysym.mod & KMOD_ALT) && k >= ' ' && k < 0177) {
				/* alt with a key is altmode and then the key, a
				 * letter as a capital if shift is down */
				key(033);
				key((e.key.keysym.mod & KMOD_SHIFT) && k >= 'a' && k <= 'z' ? k - 040 : k);
			}
			break;
		}
	}
	/* SQUOZE_KEYS=text types it, a key a look, where nobody can: as
	 * the events a keyboard would make, so that what is tried is what
	 * a keyboard goes through */
	{
		static const char *t;
		SDL_Event ev;
		if(t == NULL && (t = getenv("SQUOZE_KEYS")) == NULL)
			t = "";
		if(*t && keyfd[1] >= 0) {
			int ch = *t++ & 0177;
			memset(&ev, 0, sizeof ev);
			if(ch >= 040 && ch < 0177) {
				ev.type = SDL_TEXTINPUT;
				ev.text.text[0] = ch;
			} else {
				ev.type = SDL_KEYDOWN;
				if(ch == 015 || ch == 012 && 0) ev.key.keysym.sym = SDLK_RETURN;
				else if(ch == 033) ev.key.keysym.sym = SDLK_ESCAPE;
				else if(ch == 0177) ev.key.keysym.sym = SDLK_DELETE;
				else {
					ev.key.keysym.sym = ch | 0140;
					ev.key.keysym.mod = KMOD_LCTRL;
				}
			}
			SDL_PushEvent(&ev);
		}
	}
	b = SDL_GetMouseState(&x, &y);
	ptrx = x;
	ptry = y;
	if(ptrx < 0) ptrx = 0;
	if(ptry < 0) ptry = 0;
	r = place();
	k = ras ? zoom : 1;
	mousex = (x - r.x)/k;
	mousey = (y - r.y)/k;
	if(mousex < 0) mousex = 0;
	if(mousey < 0) mousey = 0;
	if(mousex >= r.w/k) mousex = r.w/k - 1;
	if(mousey >= r.h/k) mousey = r.h/k - 1;
	k = (b & SDL_BUTTON_LMASK ? 1 : 0) | (b & SDL_BUTTON_MMASK ? 2 : 0) | (b & SDL_BUTTON_RMASK ? 4 : 0);
	/* an event when a button goes down or up, and while one is down
	 * when the pointer moves: the buttons, then x and y, six bits at
	 * a time, the high ones first */
	if(ptrfd[1] >= 0 && (k != mouseb || k && (mousex != lastx || mousey != lasty))) {
		char ev[5];
		ev[0] = k;
		ev[1] = mousex>>6; ev[2] = mousex & 077;
		ev[3] = mousey>>6; ev[4] = mousey & 077;
		write(ptrfd[1], ev, 5);
	}
	mouseb = k;
	lastx = mousex;
	lasty = mousey;
}

/* SQUOZE_SHOT=file.bmp keeps the picture as it was after a second,
 * to look at what a machine with no screen would have shown */
static void
shot(void)
{
	static int n;
	const char *f = getenv("SQUOZE_SHOT");
	SDL_Surface *s;
	int w, h;

	const char *at = getenv("SQUOZE_SHOT_AT");	/* or after so many sixtieths */

	if(f == NULL || ++n != (at ? atoi(at) : 60))
		return;
	SDL_GetRendererOutputSize(ren, &w, &h);
	s = SDL_CreateRGBSurfaceWithFormat(0, w, h, 32, SDL_PIXELFORMAT_ARGB8888);
	if(s && SDL_RenderReadPixels(ren, NULL, SDL_PIXELFORMAT_ARGB8888, s->pixels, s->pitch) == 0)
		SDL_SaveBMP(s, f);
	SDL_FreeSurface(s);
}

/* nine bits are a colour: three of red, three of green, three of
 * blue, which is three octal digits */
static Uint32 colour[01000];

static void
initcolours(void)
{
	int i;

	for(i = 0; i < 01000; i++)
		colour[i] = 0xFF000000 | (i>>6 & 7)*255/7 << 16 | (i>>3 & 7)*255/7 << 8 | (i & 7)*255/7;
}

/* two parts of a and one of b */
static Uint32
mix(Uint32 a, Uint32 b)
{
	Uint32 r = 0xFF000000;
	int s;

	for(s = 0; s < 24; s += 8)
		r |= ((2*(a>>s & 255) + (b>>s & 255))/3) << s;
	return r;
}

static void
show(void)
{
	Uint32 *px;
	SDL_Rect dst, frame;
	int pitch, x, y, i;
	struct Line *l;

	if(!scropen())
		return;
	SDL_SetRenderDrawColor(ren, 0, 0, 0, 255);
	SDL_RenderClear(ren);
	dst = place();
	frame.x = dst.x - 2; frame.y = dst.y - 2;	/* a line around it shows where it is */
	frame.w = dst.w + 4; frame.h = dst.h + 4;
	SDL_SetRenderDrawColor(ren, 70, 70, 70, 255);
	SDL_RenderDrawRect(ren, &frame);
	if(ras) {
		if(rtex == NULL || rtw != rasw || rth != rash) {
			if(rtex) SDL_DestroyTexture(rtex);
			rtex = SDL_CreateTexture(ren, SDL_PIXELFORMAT_ARGB8888, SDL_TEXTUREACCESS_STREAMING, rasw, rash);
			rtw = rasw; rth = rash;
		}
		if(SDL_LockTexture(rtex, NULL, (void**)&px, &pitch) == 0) {
			for(y = 0; y < rash; y++) {
				Uint32 *row = (Uint32*)((char*)px + y*pitch);
				const uint64_t *m;
				uint64_t wd = 0;
				if(rasd == 1) {
					m = ras + y*((rasw + 31)/32);
					for(x = 0; x < rasw; x++)
						row[x] = m[x>>5]>>(35 - (x&31)) & 1 ? 0xFFE8F0D8 : 0xFF000000;
				} else if(rasd == 9) {
					m = ras + y*((rasw + 3)/4);
					for(x = 0; x < rasw; x++)
						row[x] = colour[m[x>>2]>>(27 - 9*(x&3)) & 0777];
				} else {
					/* a word is a block of 3 by 3: two colours, and for
					 * each point which of the two or of the two between */
					Uint32 pal[4];
					m = ras + (y/3)*((rasw + 2)/3);
					for(x = 0; x < rasw; x++) {
						if(x % 3 == 0) {
							wd = m[x/3];
							pal[0] = colour[wd>>27 & 0777];
							pal[3] = colour[wd>>18 & 0777];
							pal[1] = mix(pal[0], pal[3]);
							pal[2] = mix(pal[3], pal[0]);
						}
						row[x] = pal[wd>>(16 - 2*((y%3)*3 + x%3)) & 3];
					}
				}
			}
			SDL_UnlockTexture(rtex);
		}
		SDL_RenderCopy(ren, rtex, NULL, &dst);
	}
	/* the refresh display: what is there fades, what is drawn glows */
	SDL_SetRenderTarget(ren, glow);
	SDL_SetRenderDrawBlendMode(ren, SDL_BLENDMODE_BLEND);
	SDL_SetRenderDrawColor(ren, 0, 0, 0, 110);
	SDL_RenderFillRect(ren, NULL);
	SDL_SetRenderDrawBlendMode(ren, SDL_BLENDMODE_NONE);
	SDL_SetRenderDrawColor(ren, 110, 255, 150, 255);
	for(i = 0; i < nlines; i++) {
		l = &lines[i];
		SDL_RenderDrawLine(ren, (l->x0+2048)*VSIZE/4096, (2047-l->y0)*VSIZE/4096,
			(l->x1+2048)*VSIZE/4096, (2047-l->y1)*VSIZE/4096);
	}
	SDL_SetRenderTarget(ren, NULL);
	if(!ras)
		SDL_RenderCopy(ren, glow, NULL, &dst);
	else {
		/* lines over a raster: in the middle of the screen, as they
		 * are without one */
		SDL_Rect g;
		int ow, oh;
		SDL_GetRendererOutputSize(ren, &ow, &oh);
		g.w = g.h = VSIZE;
		g.x = (ow - VSIZE)/2;
		g.y = (oh - VSIZE)/2;
		SDL_RenderCopy(ren, glow, NULL, &g);
	}
	if(ptex) {
		SDL_Rect pr = { ptrx, ptry, ARROWW, ARROWH };
		SDL_RenderCopy(ren, ptex, NULL, &pr);
	}
	shot();
	SDL_RenderPresent(ren);
	input();
}
#else
static void show(void) {}
#endif

void
screen_present(void)
{
	frames++;
	show();
	nlines = 0;
}

void
screen_raster(const uint64_t *m, int w, int h, int depth)
{
	ras = m;
	rasw = w;
	rash = h;
	rasd = depth;
}

void
screen_tick(double usec)
{
	if(usec - lastshow < 16666)
		return;
	lastshow = usec;
	if(ras) {
		frames++;
		show();
	}
#ifdef SDL
	else if(win)
		input();
#endif
}

void
screen_mouse(int *rx, int *ry, int *sx, int *sy, int *buttons)
{
	*rx = mousex;
	*ry = mousey;
	*sx = mousex*4096/VSIZE - 2048;
	*sy = 2047 - mousey*4096/VSIZE;
	*buttons = mouseb;
}

/* The keys, as characters to read, and what the pointer does, as
 * events of five: descriptors of the host's. */
static int
source(int *fd)
{
	if(fd[0] < 0) {
		if(pipe(fd) < 0)
			return -1;
		fcntl(fd[1], F_SETFL, O_NONBLOCK);
	}
	return dup(fd[0]);
}

int screen_keys(void) { return source(keyfd); }
int screen_pointer(void) { return source(ptrfd); }

void
screen_title(const char *s)
{
#ifdef SDL
	if(win)
		SDL_SetWindowTitle(win, s);
#endif
}
