#include "lds1/lds1b.h"
/* A cube turning in perspective: the display program built and the
   matrix computed by B, the LDS-1 drawing.  The same picture as
   the cube of the LDS-1 reference manual, with sin and cos. */

dlist[32];
carmat[8];
edges[48];
stack[20];
sink[40];
vp; cd; md;

/* an edge: two points [X,Y],[Z,W] */
edge(p, x1, y1, z1, x2, y2, z2) {
	p[0] = xy(x1, y1); p[1] = xy(z1, ONE);
	p[2] = xy(x2, y2); p[3] = xy(z2, ONE);
}

main() {
	extrn dlist, carmat, edges, stack, sink, vp, cd, md;
	auto d, show, a, c, s, h;

	h = 300;
	edge(edges,    -h,-h,-h,  h,-h,-h);
	edge(edges+4,   h,-h,-h,  h, h,-h);
	edge(edges+8,   h, h,-h, -h, h,-h);
	edge(edges+12, -h, h,-h, -h,-h,-h);
	edge(edges+16, -h,-h, h,  h,-h, h);
	edge(edges+20,  h,-h, h,  h, h, h);
	edge(edges+24,  h, h, h, -h, h, h);
	edge(edges+28, -h, h, h, -h,-h, h);
	edge(edges+32, -h,-h,-h, -h,-h, h);
	edge(edges+36,  h,-h,-h,  h,-h, h);
	edge(edges+40,  h, h,-h,  h, h, h);
	edge(edges+44, -h, h,-h, -h, h, h);

	vp = xy(03777, 03777);
	cd = xy(CDPLAIN, 0);
	md = xy(JMOC, 0);

	/* the display program */
	d = dlist;
	*d++ = ins(LI, SP, 0, 0, stack + 20);
	*d++ = ins(LI, DSP, 0, 0, sink);
	*d++ = ins(LOCLSA, VIEW, 0, 1, &vp);
	*d++ = ins(LOCLA, CDIR, 0, 1, &cd);
	*d++ = ins(LI, DIR, 0, 0, J3D | JMMA);
	*d++ = ins(LOMDIR, 0, 0, 1, &md);
	show = d;
	*d++ = ins(LOMM, 0, 0, 4, carmat);
	*d++ = ins(LI, RCR, 0, 0, -24);
	*d++ = ins(LINAA, 0, 0, RPTM, edges);
	*d++ = ins(LI, PC, 0, 0, show);

	/* a first matrix, then start */
	a = 0.;
	while(1) {
		c = frac(cos(a));
		s = frac(sin(a));
		carmat[0] = xy(c, 0);  carmat[1] = xy(frac(#-sin(a)), frac(#-sin(a)));
		carmat[2] = xy(0, ONE); carmat[3] = 0;
		carmat[4] = xy(s, 0);  carmat[5] = xy(c, c);
		carmat[6] = 0;         carmat[7] = xy(900, 900);
		if(a #== 0.) lds1start(dlist);
		a = a #+ 0.05;
		msleep(33);
	}
}
