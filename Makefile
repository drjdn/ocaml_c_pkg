.PHONY: build clean all test

OCAMLC = ocamlc -I +unix unix.cma
TESTS = $(basename $(notdir $(wildcard tests/test_*.ml)))

build:
	mkdir -p pkg/tests
	rm -f pkg/embed_out.c
	$(OCAMLC) -output-obj -o pkg/embed_out.c embed_me1.ml embed_me2.ml embed_me3.ml
	cp main.c pkg
	cp -r ocaml-5.3.0-runtime pkg
	cp -r unix pkg/ocaml-5.3.0-runtime
	cp Makefile.pkg pkg/Makefile
	for t in $(TESTS); do \
	  rm -f pkg/tests/$$t.c; \
	  $(OCAMLC) -I tests -output-obj -o pkg/tests/$$t.c tests/check.ml tests/$$t.ml \
	    || exit 1; \
	done
	cp tests/harness.c pkg/tests
	cp tests/Makefile.tests pkg/tests/Makefile

# Generates the package, then builds it and runs the tests in it.
test: build
	$(MAKE) -C pkg test

clean:
	rm -rf pkg *.cm* tests/*.cm*

all: build
