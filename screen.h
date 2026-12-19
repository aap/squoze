/*
 * screen.h: the garden's screen on the host.
 *
 * One window, or the whole console.  Two kinds of thing are shown on it:
 * lines and points from a refresh display, which glow and fade, and a
 * raster of one bit a point that lies in a core's memory.
 */
#include <stdint.h>

void screen_none(void);		/* never open one: count what is drawn */
int screen_quit(void);		/* the window was closed */

/* a refresh display: coordinates -2048..2047, y upwards */
void screen_line(int x0, int y0, int x1, int y1);
void screen_point(int x, int y);
void screen_present(void);	/* what was drawn since last time is one refresh */

/* a raster: w by h points at m, every line beginning a new word.
 * depth 1: a bit a point, 32 to a word from the left, the low four
 *	bits of a word not used
 * depth 9: a colour a point, 4 to a word, three bits each of red,
 *	green and blue: three octal digits
 * depth 3: a word is a block of 3 by 3 points: two colours in the left
 *	half, and in the right for each point two bits that choose one
 *	of them or one of the two colours between
 * A nil m takes it away. */
void screen_raster(const uint64_t *m, int w, int h, int depth);
void screen_title(const char *s);

/* called often: shows the raster sixty times a second, takes the input */
void screen_tick(double usec);

/* the pointer: in points of the raster (from the top left) and in scope
 * coordinates, and its buttons */
void screen_mouse(int *rx, int *ry, int *sx, int *sy, int *buttons);

/* the keys as characters: a descriptor to read them from */
int screen_keys(void);
/* and the pointer's events: five characters each, the buttons, then x
 * and y in two characters of six bits */
int screen_pointer(void);

void screen_stats(long *frames, long *lines);
