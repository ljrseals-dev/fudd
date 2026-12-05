# Known Limitations — Fudd v1 (post-audit)

This document exists so that buyers and integrators are not surprised.

1. **Not Kraftwerk.** This is a pure-NASM research skeleton that reproduces a *subset* of Kraftwerk’s ideas under a 15 KB budget. It does not contain MLIR, SiMBA++, Z3, Unicorn, DEX, or JavaScript pipelines.

2. **Instruction coverage is tiny.** Only `mov/add/sub/xor/cmp`, REX.W, reg-reg, RAX–RDI. Everything else is rejected and surfaces as UNRESOLVED.

3. **No real SSA chaining.** Each instruction is lifted to an independent RPN fragment. Values are not threaded across instructions inside the lifter.

4. **MBA is byte-pattern only.** There is no algebraic normal form, no coefficient reconstruction, no bit-blasting. Only the five pure-variable patterns in `tables.inc` are rewritten.

5. **CVE matching is constant-signature only.** It looks for specific immediate values inside the RPN. It does not perform reachability or symbolic execution on a CFG.

6. **Host tests do not run the NASM code.** `make test` validates the Python reference model. Correctness of the assembled kernel modules must be checked by the Zero build’s own differential harness after link.

7. **No runtime solver.** Equivalence certificates were generated on the host for the shipped rules; the kernel never runs Z3 or any solver.

8. **Package positioning.** Safe to sell as an educational / research pure-NASM anti-obfuscation coprocessor skeleton with a working RPN evaluator, pattern-based MBA rewrite, and three-state guard scanner. **Not** safe to sell as “production Kraftwerk” or “full deobfuscator”.
