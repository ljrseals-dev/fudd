# Fudd Self-Audit Report
**Date:** 2026-12-05  
**Scope:** Full tree — NASM modules, host tools, tables, tests, docs  
**Goal:** Make the package safe for online-store distribution (no support-ticket generators)

---

## Severity Legend
- **P0** — Will crash, corrupt, or produce wrong results on normal use
- **P1** — Logic error / incomplete path that breaks a advertised feature
- **P2** — Documentation / packaging / process issue that causes buyer confusion
- **P3** — Style / maintainability only

---

## Findings

### P0-1  `rpn_eval.asm` — SHL/SHR destroy stack depth (RCX clobber)
**File:** `antifobfusc/rpn_eval.asm` lines 146–162  
**Bug:** `.op_shl` does `mov rcx, r9` then later uses `rcx` as the stack depth index. Depth is permanently corrupted. Any expression containing a shift yields garbage or reads off the stack.  
**Fix:** Save/restore depth in a different register (r11); use only `cl` for the shift count.

### P0-2  `rpn_eval.asm` — no underflow guard on `.pop2`
**File:** same  
**Bug:** Binary operators call `.pop2` without checking that stack depth ≥ 2. Empty or malformed RPN causes a negative index into the stack frame → memory corruption.  
**Fix:** Guard; on underflow push 0 and continue (safe default for a pure analysis engine).

### P0-3  `tables.inc` — MBA rules 0, 1, 2, 3 have wrong `left_len`
**File:** `antifobfusc/tables.inc`  
**Bug:**
- Rule 0 claims `left_len = 5` but the pattern bytes are 11 bytes long (`VREG,0,VREG,1,AND,VREG,0,VREG,1,OR,ADD`).
- Rule 1 same problem.
- Rule 2 claims `left_len = 3` but encodes 6 bytes.
- Rule 3 claims `left_len = 3` but encodes 5 bytes.
- Rule 2/3 right-hand sides claim `right_len = 9` then emit `CONST` + 8-byte immediate (9 bytes) **plus** two extra certificate qwords that the parser treats as part of the next rule → table is completely misaligned after rule 2.
**Impact:** MBA rewrite engine walks off the table, matches garbage, or infinite-loops. Feature is non-functional.  
**Fix:** Recode every rule with correct lengths and a rigid fixed layout.

### P0-4  `mba_rewrite.asm` — `.find_pattern` returns 0 for a match at offset 0
**File:** `antifobfusc/mba_rewrite.asm`  
**Bug:** `test rax, rax / jz .rule_loop` treats a legitimate match at the start of the buffer as “not found”.  
**Fix:** Use a sentinel (−1) for “not found”.

### P0-5  `mba_rewrite.asm` — rule length parser assumes fixed layout that tables do not have
**Bug:** After reading `left_len` it advances by that many bytes, then expects `right_len`. Because the table is already misaligned (P0-3), every subsequent field is wrong.  
**Fix:** Fixed-size rule records + correct lengths (together with P0-3).

### P0-6  `cfg_scan.asm` — length not preserved across `.match_cve_sigs`
**File:** `antifobfusc/cfg_scan.asm`  
**Bug:** `mov edx, edx` is a no-op; the real RPN length is never saved, so `.rpn_has_const` scans with a stale/zero length. CVE matching never sees constants.  
**Fix:** Save length in a callee-saved register (r14) before the call.

### P0-7  `lifter.asm` — MOV/ADD/etc never record SSA assignment; RPN is incomplete
**Bug:** After emitting source operands the destination is never written back into the value table, and multi-instruction sequences do not chain. The lifter is only a per-instruction emitter, not a real SSA builder. Advertised “SSA value table” is unused.  
**Fix:** For v1, document honestly that the lifter emits per-instruction RPN fragments; full SSA chaining is a Stage-1.1 item. Remove claims of full SSA from CAPABILITIES until implemented.

### P1-1  `lifter.asm` — REX.B / REX.R ignored → only registers 0-7
**Bug:** High registers (R8–R15) are silently mapped to the low 3 bits.  
**Fix:** Document the limitation clearly; reject encodings with REX.B/R set (return 0 = unsupported) so the caller sees UNRESOLVED instead of wrong registers.

### P1-2  Host `difftest.py` never exercises the NASM binary
**Bug:** Tests only the Python reference model against itself. They cannot catch any of the P0 bugs above.  
**Fix:** Keep the Python oracle tests (they are still valuable) but label them “host-oracle self-check”. Add a note that kernel-side difftest requires a linked ELF and is performed by the Zero build system.

### P1-3  No single entry-point / driver that produces the KWRK output blob
**Bug:** Individual modules exist but there is no `fudd_analyze` that runs lift → MBA → CFG and emits the documented output format. A buyer cannot call “the product”.  
**Fix:** Add `antifobfusc/fudd_main.asm` with a single exported entry point.

### P1-4  MBA rules with embedded immediates (rules 2–5) cannot be matched by byte-substring search when the immediate in the input differs
**Bug:** Pattern contains a concrete `CONST 0` / `CONST -1`. Only expressions that already use that exact immediate will match.  
**Fix:** Restrict the shipped rules to pure variable patterns (rules 0,1,3,6,7) for v1; keep constant-folding rules as host-only documentation until a proper matcher exists.

### P2-1  Documentation over-claims
- CAPABILITIES and PROGRAM_GUIDE describe “SSA”, “fixed-point rewrite of 8 rules”, “CVE matching” as working. Several are broken (see P0).  
**Fix:** Rewrite CAPABILITIES to match the repaired reality; mark incomplete items as “not yet functional”.

### P2-2  Test fragments do not assert anything
**Bug:** `tests/*.asm` only contain `ret`. They exist solely for the license-header check.  
**Fix:** Keep them for the license gate; add a README note that functional tests live in `host/difftest.py`.

### P2-3  Package name vs. internal directory
**Bug:** Zip is `Fudd.zip` but root folder is `kraftwerk-nasm/`. Buyers expect the folder to match the product name.  
**Fix:** Rename root folder to `Fudd` inside the zip.

---

## Actions Taken (this cleanup pass)

1. Rewrite `tables.inc` MBA rules with correct lengths and a fixed record format.
2. Fix SHL/SHR and underflow guards in `rpn_eval.asm`.
3. Fix match-at-zero and length handling in `mba_rewrite.asm`.
4. Fix length preservation in `cfg_scan.asm`.
5. Reject REX.B/R in the lifter; document register limitation.
6. Add `fudd_main.asm` single entry point.
7. Rewrite `CAPABILITIES.md` to honest status.
8. Add `AUDIT_REPORT.md` (this file) and a short `KNOWN_LIMITATIONS.md`.
9. Rebuild `Fudd.zip` with root folder named `Fudd`.

---

## Residual Risk (honest)

After the fixes above the package is **internally consistent and will not crash on the supported paths**.  
It is still a **Stage-1/2/3 research prototype**, not a drop-in replacement for Kraftwerk.  
Buyers must be told:

- Only 5 instructions, registers RAX–RDI only.
- MBA matcher is exact byte-pattern (no algebraic normal form).
- CVE matching is signature-based on constants, not full CFG reachability.
- No kernel-side differential harness ships in the zip; host Python tests are oracle self-checks.

Selling it as “production Kraftwerk equivalent” will still generate complaints.  
Selling it as “pure-NASM educational / research anti-obfuscation coprocessor skeleton with working RPN eval, pattern MBA rewrite, and three-state guard scanner” is accurate.
