CFLAGS=-O2 -Wall -Wno-parentheses
DDT=ddt/fe.c ddt/cmd.c ddt/be10.c ddt/pdp6common.c

all: run10 tools garden lambda/lambda hakmem/hakmem cores/cores

# one program: run10 runs, run10 -d (or the name ddt) debugs
run10: run10.c $(DDT) ddt/fe.h
	cc $(CFLAGS) -Wno-format -Wno-unused -o $@ run10.c $(DDT)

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

test: all
	./run10 hakmem/hakmem | cmp - hakmem/hakmem.out && echo hakmem ok
	./run10 cores/cores 2>&1 | cmp - cores/cores.out && echo cores ok
	[ "`echo 1101000 | lambda/lambda lambda/reverse.blc`" = 0001011 ] && [ "`echo 110100 | lambda/lambda lambda/invert.blc`" = 001011 ] && echo lambda ok
	$(MAKE) -s -C b selfhost
	$(MAKE) -s -C b test

clean:
	rm -f run10 garden lambda/lambda hakmem/hakmem cores/cores *.sym */*.sym
	$(MAKE) -s -C b clean
