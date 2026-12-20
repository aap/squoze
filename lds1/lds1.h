/*
 * lds1.h: the Evans & Sutherland LDS-1 as a device of run10.
 *
 * The LDS-1 reads and writes the memory of the core that uses it directly,
 * and is driven through I/O device 130 (DP).  See ARCHITECTURE.md.
 */
#include <stdint.h>
#include <stdio.h>

typedef uint64_t W;

/* the host: the memory of the core that uses the device */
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

/* the scope: what is drawn goes to the garden's screen */
void lds1_present(void);
void lds1_trace(int on);
void lds1_dump(FILE *f);
void lds1_powerup(void);

/* the console: tablet (scope coordinates; s = 0 away, 1 near, 2 touching),
 * SBKL knobs (0..1023), switches and lights (7.8) */
void lds1_tablet(int x, int y, int s);
void lds1_knob(int n, int v);
void lds1_switches(int mask);
int lds1_lights(void);
