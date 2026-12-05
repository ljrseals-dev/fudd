# CAPABILITIES.md (post-audit, honest)

**Last updated:** 2026-12-05 (clean-room audit)  
**Kernel growth budget:** ≤ 15 KB

## Supported Instruction Set (Lifter)

| Mnemonic | Encoding | Status |
|----------|----------|--------|
| `mov`    | REX.W + 0x89/0x8B reg-reg; REX.W + B8+rd imm64 | Working |
| `add`    | REX.W + 0x01 reg-reg | Working |
| `sub`    | REX.W + 0x29 reg-reg | Working |
| `xor`    | REX.W + 0x31 reg-reg | Working |
| `cmp`    | REX.W + 0x39 reg-reg | Working |

**Hard limits (not silent failures):**
- Only REX.W = `0x48`. Any other REX prefix → instruction rejected (returns 0).
- Only `mod=11` (register-register). Memory operands → rejected.
- Only registers RAX–RDI (indices 0–7). R8–R15 → rejected.
- Lifter emits **per-instruction RPN fragments**. Full multi-instruction SSA chaining is not implemented.

## RPN Evaluator

- 64-bit stack machine, 256-slot stack.
- Underflow-safe (supplies 0).
- SHL/SHR use only `cl`; stack depth kept in a separate register (fixed in audit).
- Operators: ADD SUB XOR AND OR NOT SHL SHR CMP CONST VREG.

## MBA Rewrite Rules (5 pure-variable patterns)

| # | Pattern | Replacement | Status |
|---|---------|-------------|--------|
| 0 | `(x & y) + (x \| y)` | `x + y` | Working (byte-pattern) |
| 1 | `(x ^ y) + (x & y)` | `x \| y` | Working (byte-pattern) |
| 2 | `x ^ x` | delete | Working (byte-pattern) |
| 3 | `x & x` | `x` | Working (byte-pattern) |
| 4 | `x \| x` | `x` | Working (byte-pattern) |

- Fixed-size 32-byte rule records (no length misalignment).
- Match-at-offset-0 is handled correctly (sentinel −1 for “not found”).
- Maximum 32 fixed-point iterations.
- **Not** algebraic / SiMBA; exact byte-substring match only.
- Constant-folding rules (`x+0`, `x^0`, `~x+x`) deferred until a proper matcher exists.

## CVE Guard Matching

| ID | Constant | Hint | Status |
|----|----------|------|--------|
| CVE-DEMO-001 | 260 | PRESENT | Working |
| CVE-DEMO-002 | 0 | ABSENT | Working |

- Three-state: PRESENT / ABSENT / UNRESOLVED.
- UNRESOLVED is set when the lifter rejects remaining bytes.
- Signature table uses fixed 24-byte records; length is preserved across calls (fixed in audit).

## Single Entry Point

```
fudd_analyze(RSI=bytes, RDX=len, RDI=vreg_array)
  → RSI=blob, RDX=blob_len, AL=cve_status, ECX=unresolved
```

Output blob starts with magic `KWRK` and contains original RPN, simplified RPN, status, and unresolved count.

## Host Tests

`make test` runs the **Python oracle self-check** (6000 random evaluations).  
It does **not** execute the NASM binary. Kernel-side differential testing is the responsibility of the Zero-App OS build system after link.

## Size (approximate, post-fix)

Still expected well under 15 KB.

## Known Limitations

See `KNOWN_LIMITATIONS.md` and `AUDIT_REPORT.md`.
