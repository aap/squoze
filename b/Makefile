# B for run10.
#
# Everything here is built by PDP-10 programs under run10: the
# preprocessor (bp), the compiler (bc), its assembler pass (ba) and the
# assembler (as10), all written in B.  boot/ has what it takes to start:
# as10 as a program, and the assembly of all of them.
R=../run10

# no built-in rules: boot/as10 is not to be made from boot/as10.s by cc
MAKEFLAGS += -r
.SUFFIXES:
TOOLS=bc ba bp as10
RT=brt.s bi.s

all: lib/as10

lib/as10: boot/as10 boot/bc.s boot/ba.s boot/bp.s boot/as10.s boot/printf.s boot/printn.s boot/core.s $(RT)
	mkdir -p lib
	cp boot/printf.s boot/printn.s boot/core.s lib
	for n in $(TOOLS); do \
		$(R) boot/as10 lib/$$n $(RT) boot/$$n.s lib/printf.s lib/printn.s || exit 1; \
	done
	@cmp -s lib/as10 boot/as10 || echo "boot/as10 is no longer what the seed assembles to (the runtime changed?): make reboot"

# Compile everything with itself three times; the second and third
# generation must be identical, programs and all.
selfhost: all
	./stage.sh lib gen1
	./stage.sh gen1 gen2
	./stage.sh gen2 gen3
	for n in bc ba bp as10 printf printn core; do cmp gen2/$$n.s gen3/$$n.s || exit 1; done
	for n in $(TOOLS); do cmp gen2/$$n gen3/$$n || exit 1; done
	@for n in bc ba bp as10 printf printn core; do cmp -s gen3/$$n.s boot/$$n.s || echo "boot/$$n.s is out of date (make reboot)"; done
	@echo selfhost ok

# after changing the sources: adopt the new generation
reboot: selfhost
	cp gen3/bc.s gen3/ba.s gen3/bp.s gen3/as10.s gen3/printf.s gen3/printn.s gen3/core.s gen3/as10 boot
	rm -rf gen1 gen2 gen3 lib
	$(MAKE) all

# Compile the programs in prog/ and compare with their recorded output,
# as threaded code and, if there is a Lisp, as native code.
test: all
	@$(MAKE) -s progs
	@if command -v sbcl >/dev/null; then $(MAKE) -s progs BCC="./bcc -n" && $(MAKE) -s native; else echo "no sbcl: native code not tested"; fi

BCC=./bcc
progs:
	@for p in garden queens primes life mandel wc defs float logic math sieve chan small sh; do \
		case $$p in \
		math) $(BCC) -o prog/math prog/math.b prog/mathb.b;; \
		sieve) $(BCC) prog/sift.b && $(BCC) prog/sieve.b;; \
		chan) $(BCC) prog/chanc.b && $(BCC) prog/chan.b;; \
		small) $(BCC) prog/sift.b && $(BCC) prog/small.b;; \
		sh) $(BCC) prog/wc.b && $(BCC) prog/garden.b && $(BCC) prog/sh.b;; \
		*) $(BCC) prog/$$p.b;; \
		esac || exit 1; \
		case $$p in \
		garden) $(R) prog/$$p 7;; \
		wc) $(R) prog/$$p < prog/garden.b;; \
		sh) printf 'prog/wc\none two\nthree\n' | $(R) prog/sh 2>&1; printf 'prog/garden 7\n' | $(R) prog/sh | sed 's/^@//' | head -27 | cmp - prog/garden.out >/dev/null || echo 'the shell gave the garden the wrong seed';; \
		*) $(R) prog/$$p 2>&1;; \
		esac | cmp - prog/$$p.out && echo "$$p ok ($(BCC))" || exit 1; \
		rm -f prog/$$p prog/$$p.sym prog/sift prog/chanc prog/wc prog/garden prog/*.sym; \
	done

# The compiler and its assembler pass as native code must write what
# the threaded ones write.
native: all
	@./stage.sh lib gen1 >/dev/null && \
	for n in bc ba; do \
		sbcl --script nat.lisp gen1/$$n.i gen1/$$n.n.s && \
		$(R) lib/as10 gen1/$$n.n $(RT) gen1/$$n.n.s lib/printf.s lib/printn.s || exit 1; \
	done; \
	for n in bc ba bp as10 printf printn core; do \
		$(R) gen1/bc.n gen1/$$n.b gen1/$$n.2.i && cmp gen1/$$n.2.i gen1/$$n.i && \
		$(R) gen1/ba.n gen1/$$n.i gen1/$$n.2.s && cmp gen1/$$n.2.s gen1/$$n.s || exit 1; \
	done; rm -rf gen1; echo "native compiler ok"

clean:
	rm -rf lib gen1 gen2 gen3 prog/*.sym
