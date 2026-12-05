# Makefile for Kraftwerk-NASM (host-side tools & tests only)
# The NASM modules are assembled by the Zero-App OS build system.

PYTHON ?= python3
NASM   ?= nasm

.PHONY: all test gen check-license clean

all: test check-license

test:
	cd host && $(PYTHON) difftest.py

gen:
	cd host && $(PYTHON) gen_mba_rules.py
	cd host && $(PYTHON) gen_cve_sigs.py

check-license:
	@echo "Auditing Kraftwerk MIT headers..."
	@failed=0; \
	for f in $$(find antifobfusc tests -name '*.asm' -o -name '*.inc'); do \
	  if ! grep -q "Peter Garba (pgarba/kraftwerk)" "$$f"; then \
	    echo "MISSING header: $$f"; failed=1; \
	  fi; \
	done; \
	if [ $$failed -eq 0 ]; then echo "All headers present."; else exit 1; fi

clean:
	rm -f *.o *.bin
