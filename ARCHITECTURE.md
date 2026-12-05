# ARCHITECTURE.md
**Zero-App OS · Pure-NASM Anti-Obfuscation Coprocessor**  
**Target: reproduce Kraftwerk core capabilities under 113 KB base + ≤15 KB growth (≤130 KB total ELF)**

## 1. Kraftwerk Logical Pipeline (extracted)

```
binary / APK / JS / HTML
        │  decode / parse  (Zydis / LLVM MC / own DEX / ES2024)
        ▼
mach / dex / js          ← SSA values, lazy flags, explicit memory token chain
        │  resolve indirect jumps (iterative lift+simplify)
        │  stack promotion, calling conventions
        │  string decoding, control-flow unflattening
        │  MBA simplification (SiMBA++)
        │  VM devirtualization (vm dialect)
        ▼
arith / cf / jir / js    ← plain MLIR, standard passes
        │
        ▼
LLVM IR / JS  →  pseudo-C · Java · deobfuscated JS · recompiled asm
```

**Application layer (orthogonal):**  
CVE matching — fetch advisory + fix commit → locate changed functions (even stripped) → prove presence/absence of guards (`len > 260`, `b->len >= b->cap`, off-by-one, bitfields, sizeof…) with Z3 on the lifted CFG. Unresolved edges stay explicit.

**Core principles retained for the NASM port:**
- Exactness: unresolved edges, unsimplified MBA, non-devirtualized functions remain visible (never guessed).
- Differential testing as the verification oracle.
- SSA from the first instruction; memory as explicit token chain; flags lazy.

## 2. Feasibility Assessment under Pure-NASM / Bare-Metal Constraints

| Layer | Kraftwerk Component | Feasibility | Rationale & Degradation |
|-------|---------------------|-------------|-------------------------|
| **Frontend – Decode** | Zydis / LLVM MC style decoder | **A** | Minimal table-driven decoder for a fixed 5-instruction subset (`mov/add/sub/xor/cmp`) is pure table + bitfield extract. Full x86-64 decoder is later A/B hybrid. |
| **Frontend – Lift to SSA** | Registers → SSA values, ModR/M/SIB → virtual regs | **A** | Fixed-size static array (≤256 virtual registers). Value-numbering table is a flat array of bit-vector expression IDs. |
| **IR Representation** | Full MLIR `mach` dialect | **C → A (downgraded)** | Full MLIR dialects, regions, attributes impossible. Replace with **compact reverse-Polish bytecode** (byte stream of operators + operand indices). Saves space, easy to walk in asm. |
| **IR Simplification – Control Flow** | Jump-table / computed-jump resolve, unflattening | **B / partial A** | Basic-block split + linear scan of conditional terminators is A. Full iterative resolve of indirect jumps needs host-precomputed patterns or is deferred (UNRESOLVED explicit). |
| **IR Simplification – MBA** | SiMBA++ (linear MBA algebraic rewrite) | **B → A** | Full algebraic engine + Z3 is C. Host pre-selects a small set of identities involving only `{add,sub,xor,and,or,not,shl,shr}`. Rules become bytecode pattern → replacement. Kernel runs fixed-point rewrite. |
| **Formal Proof** | Z3 equivalence on every rewrite / every CVE guard | **C → B** | No runtime Z3. Host exhaustively verifies each rule on all 8-bit (or 16-bit) inputs and emits a **bit-mask certificate**. Kernel only compares the certificate; never solves. |
| **String / DEX / JS** | String decryption, DEX unflatten, JS deobf | **C (out of scope for v1)** | Marked future; would require large tables or a sandboxed evaluator. |
| **VM Devirtualization** | Evaluate interpreter on constant bytecode → `vm` dialect | **C (future)** | Needs a full interpreter evaluator; deferred. |
| **Application – CVE Guard Matching** | Pattern of comparison + constant + width on CFG | **B → A** | Host extracts guard signatures offline (comparison op, constant, operand width). Kernel does structured match on basic-block terminators. Three-state output: PRESENT / ABSENT / UNRESOLVED. |
| **Differential Testing** | Unicorn + hardware | **B (host-only)** | Host Python reference model + random 64-bit inputs. Kernel emits the same byte-stream representation; host does exact equality. |

**Legend**  
- **A** – pure NASM, static tables, fixed-size arrays, ≤ few KB.  
- **B** – host generates compact constants / rule tables / certificates that are embedded.  
- **C** – currently infeasible under size + zero-runtime-C/LLVM/Z3 constraints; must be degraded or deferred.

## 3. NASM Module Map (target layout under 15 KB growth)

```
zero_kernel.asm                 (existing, untouched)
├── antifobfusc/                ← new independent coprocessor
│   ├── lifter.asm              Stage 1 – decode + SSA value table + RPN emitter
│   ├── mba_rewrite.asm         Stage 2 – fixed-point pattern rewrite engine
│   ├── cfg_scan.asm            Stage 3 – basic-block split + guard matcher
│   ├── rpn_eval.asm            shared RPN evaluator (bit-vector, 64-bit)
│   └── tables.inc              host-generated: opcode tables, MBA rules, certificates, CVE signatures
├── host/                       (never linked into kernel)
│   ├── gen_mba_rules.py        extract SiMBA-style identities → bytecode + 8-bit certificates
│   ├── gen_cve_sigs.py         offline guard extraction
│   ├── ref_model.py            pure-Python bit-vector evaluator (oracle)
│   └── difftest.py             random inputs, byte-for-byte compare
└── tests/                      .asm fragments + expected RPN + expected simplify result
```

All new `.asm`/`.inc` files carry the original Kraftwerk MIT copyright header (non-negotiable).

## 4. Host-Generated Artifacts (embedded as `db`/`dq` tables)

| Artifact | Generator | Size Budget | Content |
|----------|-----------|-------------|---------|
| Opcode decode table | `gen_opcode_table.py` | < 1 KB | 5 instructions → ModR/M/SIB → (dst, src0, src1, op) |
| MBA rewrite rules | `gen_mba_rules.py` | 2–4 KB | left pattern (RPN) + right replacement + 8-bit bit-mask certificate |
| CVE guard signatures | `gen_cve_sigs.py` | < 1 KB | (cmp-op, const, width, CVE-id) tuples |
| Value-number / RPN constants | static | fixed | 256-entry virtual-register table, operator opcodes |

Total host-generated data targeted ≤ 6–8 KB; remaining budget for code.

## 5. Verification Strategy (Differential Testing Format)

Every stage produces a deterministic byte stream that the host reference model can re-evaluate.

**Common output format (kernel → host):**
```
[u32 magic "KWRK"]
[u16 version]
[u16 num_values]
[u32 rpn_len]
[rpn bytecode …]          ; operators + virtual-reg indices + immediates
[u32 simplified_rpn_len]  ; after MBA (0 if none)
[simplified rpn …]
[u8  cve_status]          ; 0=ABSENT, 1=PRESENT, 2=UNRESOLVED
[u32 unresolved_edges]    ; count of indirect jumps left open
```

**Host procedure (must pass before any merge):**
1. Assemble + link the NASM fragment under test (or the whole coprocessor).
2. Feed the same instruction sequence to `ref_model.py`.
3. Run kernel on identical input.
4. Compare the two RPN byte streams (and the evaluated 64-bit results on ≥1000 random inputs).
5. For MBA rules: host already proved each rule on all 8-bit inputs; kernel only checks the certificate.
6. For CVE: host supplies a known-present / known-absent / known-unresolved case; kernel must emit the correct three-state result and never hide UNRESOLVED.

**CI gate:**  
`tests/` contains triples  
`(fragment.asm, host_expected.rpn, kernel_expected.rpn)`.  
Any mismatch or missing Kraftwerk MIT header aborts the build.

## 6. Size & Isolation Invariants

- Coprocessor is a pure function: input bytes + context → RPN + status.  
  No interaction with Zero’s #PF/#UD self-heal or LLM runtime path.
- Growth budget enforced by a post-link size check; any increase >15 KB forces either instruction-set reduction or algorithm replacement (never feature deletion of the verification harness).
- All formal reasoning that would have required Z3 is moved to host certificate generation.

## 7. Road-map Alignment with Prompt Stages

| Stage | Deliverable | Status after this document |
|-------|-------------|----------------------------|
| 0 | ARCHITECTURE.md (this file) | **Done** |
| 1 | Lifter MVP (5 instr, SSA table, RPN) + Python ref model | Implemented |
| 2 | MBA fixed-point rewrite + 8-bit certificates | Implemented |
| 3 | CFG scan + three-state CVE guard match | Implemented |
| 4 | tests/, CAPABILITIES.md, LICENSE audit | Implemented |

## 8. Explicit Non-Goals (v1)

- Full x86-64 decoder, memory alias analysis, stack promotion beyond simple register SSA.
- Runtime Z3, Unicorn, LLVM/MLIR linkage.
- DEX / JS / VM-devirtualization pipelines.
- Any modification of Zero’s existing Ring-0 recovery or LLM path.
