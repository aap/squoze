CFLAGS=-O2 -Wall -Wno-parentheses
DDT=ddt/fe.c ddt/cmd.c ddt/be10.c ddt/pdp6common.c

all: run10 tools garden lambda/lambda hakmem/hakmem cores/cores lds1/cube lds1/page raster/sketch raster/image raster/blocks raster/type raster/term sh bench meta/meta2 lambda/diagram uddt hack/hack hack/latin hack/pdp6 midas/stink tops10/uuo.bin its/uuo.bin

# one program: run10 runs, run10 -d (or the name ddt) debugs
# The screen is SDL's, where there is one: a window, or the bare console
# with SDL_VIDEODRIVER=kmsdrm.  Without SDL nothing is shown.
SDL := $(shell sdl2-config --cflags --libs 2>/dev/null)
ifneq ($(SDL),)
SDL += -DSDL
endif
DP=screen.c lds1/lds1.c
run10: run10.c $(DDT) ddt/fe.h $(DP) screen.h lds1/lds1.h
	cc $(CFLAGS) -Wno-format -Wno-unused -o $@ run10.c $(DDT) $(DP) $(SDL) -lm

install: run10
	cp run10 $(HOME)/bin/run10.new && mv $(HOME)/bin/run10.new $(HOME)/bin/run10	# it may be running
	ln -sf run10 $(HOME)/bin/ddt

# The assembler and the B compiler are PDP-10 programs themselves (b/).
.PHONY: tools test
tools: run10
	$(MAKE) -s -C b

# A program you can just run: as10 writes the words in octal text
# behind #!/usr/bin/env run10, and prog.sym for DDT.
%: %.asm run10 tools
	./as10 $<

# The display (lds1/): a cube turning, its program in B.
lds1/cube: lds1/cube.b lds1/lds1.b lds1/lds1b.h run10 tools
	b/bcc -o lds1/cube lds1/cube.b lds1/lds1.b

# Latin and Greek in Hershey's letters.
lds1/page: lds1/page.b lds1/chars.b lds1/text.b lds1/hfont.b lds1/hmarks.b lds1/lds1.b lds1/lds1b.h run10 tools
	b/bcc -o lds1/page lds1/page.b lds1/chars.b lds1/text.b lds1/hfont.b lds1/hmarks.b lds1/lds1.b

# A raster in a core's memory, and the pointer drawing on it.
raster/sketch: raster/sketch.b raster/raster.b run10 tools
	b/bcc -o raster/sketch raster/sketch.b raster/raster.b
raster/image: raster/image.b run10 tools
	b/bcc -o raster/image raster/image.b
raster/blocks: raster/blocks.b run10 tools
	b/bcc -o raster/blocks raster/blocks.b
raster/type: raster/type.b raster/raster.b raster/font.b run10 tools
	b/bcc -o raster/type raster/type.b raster/raster.b raster/font.b
raster/term: raster/term.b raster/raster.b raster/font.b run10 tools
	b/bcc -o raster/term raster/term.b raster/raster.b raster/font.b

# DDT's table of instruction names, by itself, and Latin in it.
hack/hack: hack/hack.b run10 tools
	b/bcc -o hack/hack hack/hack.b

# The same in assembly, with DDT's own macros and decoder, assembled by
# the garden's MIDAS: Latin, and the PDP-6's instructions by group.
hack/latin hack/pdp6: hack/%: hack/%.midas midas/midas run10
	midas/midas $< $@.bin >/dev/null
	(printf '#!/usr/bin/env run10\n'; cat $@.bin) > $@ && chmod +x $@
	./run10 -Y $@.bin > $@.sym

# STINK, the linking loader, done again in B.
midas/stink: midas/stink.b b/bcc
	b/bcc -o $@ midas/stink.b

# The garden's MIDAS made here: assembled by itself, linked by STINK.
# The sources of MIDAS are not ours to keep here; NTS says where they are.
# What comes out is midas/midas.new, and is checked by having it
# assemble itself to the same files once more.
NTS=$(HOME)/src/nts
midas/midas.new: midas/midas midas/stink midas/gio.midas $(NTS)/syseng/midas.x50
	midas/midas midas/gio.midas midas/gio.rel >/dev/null
	midas/midas $(NTS)/syseng/midas.x50 midas/midas.rel >/dev/null
	midas/stink midas/midas.bin midas/gio.rel midas/midas.rel
	(printf '#!/usr/bin/env run10\n'; cat midas/midas.bin) > $@ && chmod +x $@
	$@ midas/gio.midas midas/gio2.rel >/dev/null && cmp midas/gio.rel midas/gio2.rel
	$@ $(NTS)/syseng/midas.x50 midas/midas2.rel >/dev/null && cmp midas/midas.rel midas/midas2.rel
	@echo "midas/midas.new assembles itself to the same"

# TOPS-10's calls, for programs written for TOPS-10 (run10 -p).
tops10/uuo.bin: tops10/uuo.midas midas/midas run10
	midas/midas tops10/uuo.midas $@ >/dev/null

its/uuo.bin: its/uuo.midas midas/midas run10
	midas/midas its/uuo.midas $@ >/dev/null

# DDT in the garden: a debugger that is a program here (b/prog/uddt.b).
uddt: b/prog/uddt.b run10 tools
	b/bcc -o uddt b/prog/uddt.b

# A shell: a line is a program and its arguments.  raster/term sh
sh: b/prog/sh.b run10 tools
	b/bcc -o sh b/prog/sh.b

# META II: the compiler of compilers, compiled by itself (meta/README.md).
meta/meta2: meta/m2mach.s meta/meta2.s run10 tools
	./run10 b/lib/as10 meta/meta2 meta/m2mach.s meta/meta2.s

# The lambda machine, with its tour for DDT in front of it.
lambda/lambda: lambda/tour.asm lambda/lambda.asm run10 tools
	./run10 b/lib/as10 lambda/lambda lambda/tour.asm lambda/lambda.asm

# A lambda term as a picture.
lambda/diagram: lambda/diagram.b raster/raster.b raster/font.b run10 tools
	b/bcc -o lambda/diagram lambda/diagram.b raster/raster.b raster/font.b

test: all
	./run10 hakmem/hakmem | cmp - hakmem/hakmem.out && echo hakmem ok
	./run10 cores/cores 2>&1 | cmp - cores/cores.out && echo cores ok
	./run10 uddt bench < b/prog/uddt.in 2>&1 | cmp - b/prog/uddt.out && echo uddt ok
	midas/midas midas/test.mid midas/test.bin >/dev/null && cmp midas/test.bin midas/test.out && ./run10 -D midas/test.bin 2>/dev/null | grep -q '^102 254000000100' && echo midas ok
	midas/midas midas/one.mid midas/one.rel >/dev/null && midas/midas midas/two.mid midas/two.rel >/dev/null && midas/stink midas/onetwo.bin midas/one.rel midas/two.rel >/dev/null && (./run10 -D midas/onetwo.bin 2>/dev/null; ./run10 -Y midas/onetwo.bin) | cmp - midas/onetwo.out && echo "stink ok"
	./run10 -p tops10/uuo.bin tops10/hello.sav | grep -q 'HELLO FROM THE GARDEN' && (cd tops10/test && echo 'HELLO,HELLO_HELLO' | ../macro >/dev/null && cmp hello.rel hello.rel.tenex) && echo "tops10 ok"
	midas/midas midas/one.mid its/one.rel >/dev/null && midas/midas midas/two.mid its/two.rel >/dev/null && (cd its && ./stink onetwo.bin one.rel two.rel >/dev/null) && [ "$$(./run10 -D its/onetwo.bin 2>/dev/null | grep '^1')" = "$$(./run10 -D midas/onetwo.bin 2>/dev/null | grep '^1')" ] && echo "its stink ok"
	@./run10 -n -a -f -T 1 lds1/page 2>&1 | awk '/of text/ { s = $$5 } /refreshes/ { if(s == 79 && $$3 > 30000) print "page ok"; else { print "page FAILED:", s, $$0; exit 1 } }'
	(./run10 hack/hack hack/pdp6.hack < hack/test.in; ./run10 hack/hack hack/latin.hack < hack/latin.in) | cmp - hack/test.out && echo hack ok
	(hack/latin; hack/latin 222; hack/latin regam; hack/pdp6; hack/pdp6 515; hack/pdp6 pushj) | cmp - hack/midas.out && echo "latin ok"
	./run10 meta/meta2 < meta/meta2.m2 | cmp - meta/meta2.s && echo "meta ok"
	@cd meta && ./vc parabola.v1 && ./parabola | cmp - parabola.out && \
	./vc determinant.v2 && ./determinant < determinant.in | cmp - determinant.out && echo "valgol ok"; \
	r=$$?; rm -f valgol1 valgol2 valgol?.s valgol?.sym parabola parabola.s parabola.sym determinant determinant.s determinant.sym; exit $$r
	@cd meta && ./mc blc.m2 && ../run10 blc < invert.l > invert.blc && ../run10 blc < reverse.l > reverse.blc && \
	test "`echo 110100 | ../run10 ../lambda/lambda invert.blc`" = 001011 && \
	test "`echo 1101000 | ../run10 ../lambda/lambda reverse.blc`" = 0001011 && echo "blc ok"; \
	r=$$?; rm -f blc blc.s blc.sym invert.blc reverse.blc; exit $$r
	@./run10 -n -a -f -T 1 lds1/cube 2>&1 | awk '{ if($$1 >= 20 && $$3 >= 12*$$1) print "lds1 ok"; else { print "lds1 FAILED:", $$0; exit 1 } }'
	[ "`echo 1101000 | lambda/lambda lambda/reverse.blc`" = 0001011 ] && [ "`echo 110100 | lambda/lambda lambda/invert.blc`" = 001011 ] && echo lambda ok
	$(MAKE) -s -C b selfhost
	$(MAKE) -s -C b test

clean:
	rm -f run10 garden lambda/lambda hakmem/hakmem cores/cores lds1/cube lds1/page raster/sketch raster/image raster/blocks raster/type raster/term sh meta/meta2 bench lambda/diagram uddt hack/hack hack/latin hack/pdp6 hack/*.bin midas/stink midas/*.rel midas/midas.new midas/midas.bin midas/onetwo.bin tops10/uuo.bin tops10/test/hello.rel tops10/test/hello.lst *.sym */*.sym
	$(MAKE) -s -C b clean
