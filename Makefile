CFLAGS=-O2 -Wall -Wno-parentheses
DDT=ddt/fe.c ddt/cmd.c ddt/be10.c ddt/pdp6common.c

all: run10 tools garden lambda/lambda hakmem/hakmem cores/cores lds1/cube raster/sketch raster/image raster/blocks raster/type raster/term sh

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

# A shell: a line is a program and its arguments.  raster/term sh
sh: b/prog/sh.b run10 tools
	b/bcc -o sh b/prog/sh.b

test: all
	./run10 hakmem/hakmem | cmp - hakmem/hakmem.out && echo hakmem ok
	./run10 cores/cores 2>&1 | cmp - cores/cores.out && echo cores ok
	@./run10 -n -f -T 1 lds1/cube 2>&1 | awk '{ if($$1 >= 20 && $$3 >= 12*$$1) print "lds1 ok"; else { print "lds1 FAILED:", $$0; exit 1 } }'
	[ "`echo 1101000 | lambda/lambda lambda/reverse.blc`" = 0001011 ] && [ "`echo 110100 | lambda/lambda lambda/invert.blc`" = 001011 ] && echo lambda ok
	$(MAKE) -s -C b selfhost
	$(MAKE) -s -C b test

clean:
	rm -f run10 garden lambda/lambda hakmem/hakmem cores/cores lds1/cube raster/sketch raster/image raster/blocks raster/type raster/term sh *.sym */*.sym
	$(MAKE) -s -C b clean
