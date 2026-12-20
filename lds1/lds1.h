/*
 * lds1.h: the Evans & Sutherland LDS-1 as a device of a PDP-10 or PDP-6.
 *
 * The model knows nothing of its host: memory, the priority interrupt
 * line and the scope are reached through the table below, which the host
 * fills in.  The same lds1.c serves run10 (the garden) and the PDP-6
 * emulator (blincolnlights); keep the copies identical.  See
 * ARCHITECTURE.md for the machine.
 */
#include <stdint.h>
#include <stdio.h>

typedef uint64_t W;

typedef struct Lds1Host Lds1Host;
struct Lds1Host {
	void *h;
	/* the memory port: 18-bit addresses, 36-bit words */
	W (*read)(void *h, uint32_t a);
	void (*write)(void *h, uint32_t a, W w);
	/* the priority interrupt request line: channel 1-7 asserted or dropped;
	 * may be null */
	void (*pi)(void *h, int chan, int on);
	/* the scope: 12-bit coordinates -2048..2047, y up; z is the intensity
	 * word's 12 bits, 0 brightest (or the clipped Z with ZTOS); any may be null */
	void (*line)(void *h, int x0, int y0, int x1, int y1, int z);
	void (*point)(void *h, int x, int y, int z);
	void (*refresh)(void *h);	/* 1/30 s of display time has passed */
	void (*lights)(void *h, int mask);	/* the console lamps changed */
};
void lds1_host(const Lds1Host *host);

/* the simple case: a memory array in this process, no interrupts, no scope
 * (or one set with lds1_host before) */
void lds1_attach(W *m);

/* control from the I/O bus */
void lds1_cono(uint32_t e);
uint32_t lds1_coni(void);
void lds1_datao(W word);

/* the display processor's own clock: run until the LDS-1 time (us) reaches t */
void lds1_run_until(double t);
void lds1_speed(double k);	/* 1: as it was; more: that many times quicker */
int lds1_running(void);		/* fetching instructions, not stopped */
double lds1_time(void);

/* end the current refresh now (the host is stopping or presenting) */
void lds1_present(void);
int lds1_interrupting(void);	/* the request line is up (CONI bit 32) */
void lds1_trace(int on);
void lds1_dump(FILE *f);
void lds1_powerup(void);

/* the console: tablet (scope coordinates; s = 0 away, 1 near, 2 touching),
 * SBKL knobs (0..1023), switches and lights (7.8) */
void lds1_tablet(int x, int y, int s);
void lds1_knob(int n, int v);
void lds1_switches(int mask);
int lds1_lights(void);
