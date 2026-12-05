# Fudd / Kraftwerk-NASM

**Pure x86-64 NASM re-implementation of Kraftwerk’s core anti-obfuscation pipeline**  
for the Zero-App OS 113 KB kernel constraint (≤ 15 KB growth).

> Original project: [pgarba/kraftwerk](https://github.com/pgarba/kraftwerk)  
> This port retains the original MIT copyright notice in every source file.

## What is implemented

| Stage | Component                         | Status |
|-------|-----------------------------------|--------|
| 0     | Architecture discovery            | Done   |
| 1     | Minimal lifter (5 instructions → RPN SSA) | Done |
| 2     | MBA fixed-point rewrite + 8-bit certificates | Done |
| 3     | CFG scan + three-state CVE guard matching | Done |
| 4     | tests/, CAPABILITIES.md, license audit | Done |

**Non-goals (v1):** full x86-64 decoder, runtime Z3/LLVM/MLIR/Unicorn, DEX/JS/VM-devirtualization, any modification of Zero’s Ring-0 self-heal or LLM path.

## Layout

```
kraftwerk-nasm/
├── LICENSE                 (Kraftwerk MIT + port notice)
├── ARCHITECTURE.md
├── CAPABILITIES.md
├── README.md
├── Makefile
├── antifobfusc/
│   ├── tables.inc          host-generated constants
│   ├── rpn_eval.asm
│   ├── lifter.asm
│   ├── mba_rewrite.asm
│   └── cfg_scan.asm
├── host/
│   ├── ref_model.py        pure-Python oracle
│   ├── gen_mba_rules.py
│   ├── gen_cve_sigs.py
│   └── difftest.py
└── tests/
    ├── test_add.asm
    ├── test_mba0.asm
    └── test_cve_present.asm
```

## Build (host only – never linked into the Zero kernel)

```bash
# Run the differential test suite (Python reference model)
make test

# Regenerate MBA certificates / CVE signatures
make gen

# License-header audit
make check-license
```

The NASM modules themselves are intended to be assembled and linked **into** the Zero-App OS kernel as an independent analysis coprocessor.  They contain no external library calls and allocate only static buffers.

## Size budget

Approximate contribution of the coprocessor: **~10.8 KB** (well under the 15 KB limit).  
See `CAPABILITIES.md` for the per-module breakdown.

## License

MIT – original Kraftwerk copyright retained.  
Every `.asm` / `.inc` file carries the full notice; `make check-license` enforces it.
