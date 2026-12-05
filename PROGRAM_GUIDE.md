# Fudd / Kraftwerk-NASM — Complete Program Guide

**Version:** 1.0  
**Date:** 2026-12-05  
**Target:** Zero-App OS · pure x86-64 NASM anti-obfuscation coprocessor  
**Budget:** ≤ 15 KB growth on a 113 KB kernel (final ELF ≤ 130 KB)

---

## 1. Purpose

Fudd is a pure-NASM re-implementation of the **core** anti-obfuscation pipeline of [Kraftwerk](https://github.com/pgarba/kraftwerk) (Peter Garba).  
It is designed to run as an **independent analysis coprocessor** inside Zero-App OS:

- No C, no gcc, no runtime LLVM/MLIR/Z3/Unicorn.
- Does not touch Zero’s Ring-0 #PF/#UD self-heal or LLM runtime path.
- Every `.asm` / `.inc` file retains the original Kraftwerk MIT copyright header.

The name **Fudd** is the distribution / project name of this NASM port.

---

## 2. High-Level Pipeline

```
Raw x86-64 bytes
       │
       ▼
┌──────────────────┐
│  Stage 1 Lifter  │  decode 5 instructions → SSA value table → RPN bytecode
└────────┬─────────┘
         │
         ▼
┌──────────────────┐
│ Stage 2 MBA      │  fixed-point rewrite with host-proved 8-bit certificates
│ Rewrite Engine   │
└────────┬─────────┘
         │
         ▼
┌──────────────────┐
│ Stage 3 CFG Scan │  basic-block scan → three-state CVE guard match
│ + CVE Matcher    │  PRESENT / ABSENT / UNRESOLVED
└────────┬─────────┘
         │
         ▼
   Output blob
   (magic KWRK + RPN + simplified RPN + status)
```

All formal reasoning that would have required Z3 is moved to the **host** (certificate generation). The kernel only compares pre-computed bit-masks.

---

## 3. Directory Map

```
Fudd / kraftwerk-nasm/
├── LICENSE                 Kraftwerk MIT + port notice
├── ARCHITECTURE.md         Stage-0 design (feasibility, modules, verification)
├── CAPABILITIES.md         Live inventory of supported ops / rules / CVEs
├── PROGRAM_GUIDE.md        ← this file
├── README.md               Quick start
├── Makefile                Host-side targets only
├── antifobfusc/            ← pure NASM, intended for kernel link
│   ├── tables.inc          opcodes, MBA rules, certificates, CVE signatures
│   ├── rpn_eval.asm        64-bit RPN evaluator
│   ├── lifter.asm          Stage 1
│   ├── mba_rewrite.asm     Stage 2
│   └── cfg_scan.asm        Stage 3
├── host/                   ← never linked into the kernel
│   ├── ref_model.py        pure-Python bit-vector oracle
│   ├── difftest.py         differential test runner
│   ├── gen_mba_rules.py    certificate generator
│   └── gen_cve_sigs.py     signature generator
├── tests/                  fragments + expected results
│   ├── test_add.asm
│   ├── test_mba0.asm
│   └── test_cve_present.asm
└── scripts/
    └── check_license.sh    blocks build if Kraftwerk header is missing
```

---

## 4. Stage-by-Stage Reference

### Stage 0 — Architecture Discovery (complete)

- Extracted Kraftwerk’s logical layers from the public README and “How it works” diagram.
- Graded every layer A / B / C under pure-NASM constraints.
- Defined RPN encoding, fixed-size SSA table (256 vregs), differential-test blob format, and size envelope.
- Deliverable: `ARCHITECTURE.md`.

### Stage 1 — Minimal Viable Lifter

**Supported instructions (v1):**

| Mnemonic | Encoding notes              |
|----------|-----------------------------|
| `mov`    | reg-reg, reg-imm64          |
| `add`    | reg-reg                     |
| `sub`    | reg-reg                     |
| `xor`    | reg-reg                     |
| `cmp`    | reg-reg (emits comparison)  |

**Data structures**

- `vreg_table[256]` — static qword array.
- `rpn_buf[4096]` — emitted reverse-Polish bytecode.
- Architectural registers 0-15 are pre-reserved; higher indices are allocated by the lifter.

**RPN opcodes** (see `tables.inc`):

```
0  END
1  CONST   + 8-byte LE immediate
2  VREG    + 1-byte index
3  ADD
4  SUB
5  XOR
6  AND
7  OR
8  NOT
9  SHL
10 SHR
11 CMP
```

**Entry points**

```
lifter_init
lift_instruction   ; RSI=bytes, RDX=maxlen → RAX=consumed
lifter_get_rpn     ; → RSI=buffer, RDX=length
```

### Stage 2 — MBA Fixed-Point Rewrite

- 8 identities involving only `{ADD,SUB,XOR,AND,OR,NOT}`.
- Each rule carries a 128-bit certificate produced by exhaustive 8-bit enumeration on the host.
- Kernel performs naive pattern match + replace, maximum 32 iterations.
- Never runs a solver; only checks the certificate bits.

**Entry point**

```
mba_simplify   ; RSI/EDX = input RPN → RSI/EDX = simplified RPN
```

### Stage 3 — CFG Scan & CVE Guard Matching

- Linear scan of RPN for `CMP` nodes.
- Structural match against pre-loaded signatures (`cmp-op`, constant, width).
- Three-state result (mandatory; UNRESOLVED is never swallowed):

| Code | Meaning                                      |
|------|----------------------------------------------|
| 0    | ABSENT                                       |
| 1    | PRESENT                                      |
| 2    | UNRESOLVED (indirect jump / unsupported insn)|

**Entry points**

```
cfg_scan              ; RSI/EDX = RPN → AL=status, ECX=unresolved count
cfg_mark_unresolved   ; force UNRESOLVED
```

### Stage 4 — Maintenance Process

1. Every new instruction or MBA rule **must** ship with:
   - NASM implementation
   - Host reference model update
   - ≥ 3 differential tests
2. `CAPABILITIES.md` is updated before every merge.
3. `scripts/check_license.sh` (or `make check-license`) refuses to proceed if any Kraftwerk MIT header is missing.
4. Size check after link: growth > 15 KB → reduce instruction set or replace algorithm, never drop verification.

---

## 5. Updated Build & Verification Process

### 5.1 Host-side (developer machine)

```bash
# 1. Differential tests (Python oracle)
make test

# 2. Regenerate certificates / signatures (optional)
make gen

# 3. License header audit (mandatory before any tag)
make check-license
# or
./scripts/check_license.sh
```

All tests must pass and the license audit must be clean before a commit is accepted.

### 5.2 Kernel integration (Zero-App OS build)

1. Assemble the five modules with the project’s existing NASM flags.
2. Link them as a separate object; do **not** call any of their entry points from the boot or LLM path.
3. After final link, measure ELF size.  
   `new_size - baseline ≤ 15360` bytes.
4. If the budget is exceeded, shrink the supported instruction set or the rule table first.

### 5.3 Differential-test blob format (kernel → host)

```
[u32] magic          "KWRK" (0x4B57524B)
[u16] version        1
[u16] num_values
[u32] rpn_len
[…]   rpn bytecode
[u32] simplified_len
[…]   simplified rpn
[u8]  cve_status     0/1/2
[u32] unresolved_edges
```

Host re-evaluates both RPN streams on ≥ 1000 random 64-bit inputs and demands bit-exact equality.

### 5.4 Adding a new MBA rule (process)

1. Write the identity in `host/gen_mba_rules.py`.
2. Run the generator; it exhaustively proves the rule on 8-bit inputs and emits the certificate.
3. Embed the pattern + replacement + certificate in `tables.inc`.
4. Add ≥ 3 cases to `host/difftest.py` and a corresponding `tests/test_mbaN.asm`.
5. Update `CAPABILITIES.md`.
6. Run `make test && make check-license`.

### 5.5 Adding a new CVE signature (process)

1. Extract the guard condition offline (comparison operator, constant, width).
2. Add the tuple to `host/gen_cve_sigs.py` and to `tables.inc`.
3. Supply one PRESENT, one ABSENT, and one UNRESOLVED test case.
4. Update `CAPABILITIES.md`.

---

## 6. Size Accounting (current)

| Module            | Code (approx.) | Data (approx.) |
|-------------------|----------------|----------------|
| lifter.asm        | 1.8 KB         | 0.4 KB         |
| mba_rewrite.asm   | 2.2 KB         | 1.2 KB         |
| cfg_scan.asm      | 1.4 KB         | 0.3 KB         |
| rpn_eval.asm      | 0.9 KB         | 0.1 KB         |
| tables.inc        | —              | 2.5 KB         |
| **Total**         | **~6.3 KB**    | **~4.5 KB**    |
| **Grand total**   | **≈ 10.8 KB**  | under budget   |

---

## 7. Explicit Non-Goals (v1)

- Full x86-64 decoder, memory alias analysis, stack promotion beyond simple register SSA.
- Runtime Z3, Unicorn, LLVM/MLIR linkage.
- DEX / JavaScript / VM-devirtualization pipelines.
- Any modification of Zero’s existing Ring-0 recovery or LLM path.

---

## 8. License

MIT.  
Original Kraftwerk copyright (Peter Garba / pgarba/kraftwerk) is retained in every source file.  
The port adds a second copyright line for the Zero-App OS NASM contributors.  
Removing or replacing the original notice is forbidden and will fail the license audit.

---

## 9. Quick Command Cheat-Sheet

```bash
# Clone / unpack
unzip Fudd.zip && cd kraftwerk-nasm

# Verify everything
make test
make check-license

# Regenerate host tables
make gen

# Read the design
less ARCHITECTURE.md
less CAPABILITIES.md
less PROGRAM_GUIDE.md
```

---

*End of Program Guide.*
