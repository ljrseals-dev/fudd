# Fudd / Kraftwerk-NASM — Updated Development & Release Process

**Effective:** 2026-12-05  
**Applies to:** every change that touches `antifobfusc/`, `host/`, `tests/`, or the size envelope.

---

## 1. Golden Rules (never broken)

1. **Pure NASM only** in anything that will be linked into the Zero kernel.  
   Zero C, zero gcc, zero runtime calls to LLVM / MLIR / Z3 / Unicorn.
2. **Kraftwerk MIT header** must appear at the top of every new or modified `.asm` / `.inc` file.  
   `make check-license` / `scripts/check_license.sh` is a hard gate.
3. **Size budget** ≤ 15 KB growth.  
   If a change would exceed it, shrink the instruction set or replace the algorithm; never drop verification.
4. **Exactness over convenience**.  
   Unresolved edges, unsimplified MBA expressions, and missing guards stay visible (`UNRESOLVED`). Never guess.
5. **Differential testing is mandatory**.  
   Host Python oracle and kernel RPN must agree bit-for-bit on ≥ 1000 random 64-bit inputs for every new path.

---

## 2. Day-to-Day Workflow

```
┌─────────────┐
│  Edit code  │  (NASM module or host tool)
└──────┬──────┘
       │
       ▼
┌─────────────┐
│  make gen   │  (if tables / certificates changed)
└──────┬──────┘
       │
       ▼
┌─────────────┐
│  make test  │  (differential suite)
└──────┬──────┘
       │
       ▼
┌──────────────────┐
│ make check-license│
└──────┬───────────┘
       │
       ▼
┌──────────────────┐
│ Update CAPABILITIES.md │
└──────┬───────────┘
       │
       ▼
┌─────────────┐
│  Commit     │
└─────────────┘
```

Any step that fails → stop, fix, re-run from the top.

---

## 3. Adding a New Supported Instruction

1. Extend the decoder table / dispatch in `lifter.asm`.
2. Emit the corresponding RPN operators.
3. Update `host/ref_model.py` so the Python lifter understands the same encoding.
4. Add ≥ 3 differential tests in `host/difftest.py` and a `tests/test_<mnem>.asm` fragment.
5. Document the instruction in `CAPABILITIES.md`.
6. Run the full gate (`make test && make check-license`).
7. Re-measure linked size; abort if > 15 KB growth.

---

## 4. Adding a New MBA Rule

1. Encode the identity in `host/gen_mba_rules.py`.
2. Run the generator; it produces the 8-bit certificate.
3. Embed pattern + replacement + certificate in `tables.inc` and bump `MBA_RULE_COUNT`.
4. Add the rule to the fixed-point engine if the generic matcher is insufficient.
5. Add ≥ 3 differential tests that prove left ≡ right on random 64-bit inputs.
6. Update `CAPABILITIES.md`.
7. Full gate + size check.

---

## 5. Adding a CVE Guard Signature

1. Extract the guard offline (comparison operator, constant, operand width).
2. Add the tuple to `host/gen_cve_sigs.py` and to `cve_sigs` in `tables.inc`.
3. Supply three test cases:
   - one that must report **PRESENT**
   - one that must report **ABSENT**
   - one that must report **UNRESOLVED** (e.g. contains an indirect jump)
4. Update `CAPABILITIES.md`.
5. Full gate.

---

## 6. Release / Tag Checklist

Before any release tag:

- [ ] `make test` — all differential tests green
- [ ] `make check-license` — every `.asm` / `.inc` carries the Kraftwerk header
- [ ] `CAPABILITIES.md` reflects the exact instruction set, rule count, and CVE signatures of this tag
- [ ] Linked ELF size delta ≤ 15 KB
- [ ] `ARCHITECTURE.md` and `PROGRAM_GUIDE.md` still accurate
- [ ] No new dependency on C libraries or external solvers
- [ ] Zip the tree as `Fudd.zip` (or `Fudd-<version>.zip`)

---

## 7. CI Expectations (host)

A minimal CI job (can run on any machine with Python 3 and NASM):

```yaml
script:
  - make test
  - make check-license
  - make gen          # optional, verifies generators still run
```

Kernel size measurement is performed by the Zero-App OS build system after the final link.

---

## 8. What “Done” Means for a Feature

A feature is considered complete only when:

1. NASM implementation exists and is linked under the size budget.
2. Host reference model produces identical RPN / evaluation results.
3. ≥ 3 differential tests pass.
4. `CAPABILITIES.md` lists the feature.
5. License headers are present.
6. UNRESOLVED cases remain explicit.

Claiming “Kraftwerk has been reproduced” is forbidden until Stages 1–3 differential tests are green **and** the corresponding entries appear in `CAPABILITIES.md`.

---

*End of Process document.*
