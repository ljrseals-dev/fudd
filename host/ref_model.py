#!/usr/bin/env python3
"""
ref_model.py – pure-Python bit-vector reference model for the NASM lifter.

Copyright (c) 2024-2026 Peter Garba (pgarba/kraftwerk)
Copyright (c) 2026 Zero-App OS NASM port contributors

MIT License – see LICENSE file.
"""

from __future__ import annotations
import struct
from typing import List, Dict, Tuple

# RPN opcodes (must match tables.inc)
RPN_END   = 0
RPN_CONST = 1
RPN_VREG  = 2
RPN_ADD   = 3
RPN_SUB   = 4
RPN_XOR   = 5
RPN_AND   = 6
RPN_OR    = 7
RPN_NOT   = 8
RPN_SHL   = 9
RPN_SHR   = 10
RPN_CMP   = 11

MASK64 = (1 << 64) - 1


def eval_rpn(bytecode: bytes, vregs: Dict[int, int] | None = None) -> int:
    """Evaluate an RPN bytecode stream with the given virtual-register values."""
    if vregs is None:
        vregs = {}
    stack: List[int] = []
    i = 0
    n = len(bytecode)

    while i < n:
        op = bytecode[i]
        i += 1
        if op == RPN_END:
            break
        elif op == RPN_CONST:
            if i + 8 > n:
                break
            val = struct.unpack_from("<Q", bytecode, i)[0]
            i += 8
            stack.append(val & MASK64)
        elif op == RPN_VREG:
            if i >= n:
                break
            idx = bytecode[i]
            i += 1
            stack.append(vregs.get(idx, 0) & MASK64)
        elif op == RPN_ADD:
            b = stack.pop() if stack else 0
            a = stack.pop() if stack else 0
            stack.append((a + b) & MASK64)
        elif op == RPN_SUB:
            b = stack.pop() if stack else 0
            a = stack.pop() if stack else 0
            stack.append((a - b) & MASK64)
        elif op == RPN_XOR:
            b = stack.pop() if stack else 0
            a = stack.pop() if stack else 0
            stack.append((a ^ b) & MASK64)
        elif op == RPN_AND:
            b = stack.pop() if stack else 0
            a = stack.pop() if stack else 0
            stack.append((a & b) & MASK64)
        elif op == RPN_OR:
            b = stack.pop() if stack else 0
            a = stack.pop() if stack else 0
            stack.append((a | b) & MASK64)
        elif op == RPN_NOT:
            a = stack.pop() if stack else 0
            stack.append((~a) & MASK64)
        elif op == RPN_SHL:
            b = stack.pop() if stack else 0
            a = stack.pop() if stack else 0
            stack.append((a << (b & 63)) & MASK64)
        elif op == RPN_SHR:
            b = stack.pop() if stack else 0
            a = stack.pop() if stack else 0
            stack.append((a >> (b & 63)) & MASK64)
        elif op == RPN_CMP:
            b = stack.pop() if stack else 0
            a = stack.pop() if stack else 0
            stack.append(1 if a != b else 0)
        else:
            # unknown – push 0
            stack.append(0)

    return stack[-1] if stack else 0


def rpn_to_string(bytecode: bytes) -> str:
    """Human-readable dump of an RPN stream."""
    parts = []
    i = 0
    n = len(bytecode)
    while i < n:
        op = bytecode[i]
        i += 1
        if op == RPN_END:
            parts.append("END")
            break
        elif op == RPN_CONST:
            val = struct.unpack_from("<Q", bytecode, i)[0]
            i += 8
            parts.append(f"CONST(0x{val:x})")
        elif op == RPN_VREG:
            idx = bytecode[i]
            i += 1
            parts.append(f"VREG({idx})")
        elif op == RPN_ADD:
            parts.append("ADD")
        elif op == RPN_SUB:
            parts.append("SUB")
        elif op == RPN_XOR:
            parts.append("XOR")
        elif op == RPN_AND:
            parts.append("AND")
        elif op == RPN_OR:
            parts.append("OR")
        elif op == RPN_NOT:
            parts.append("NOT")
        elif op == RPN_SHL:
            parts.append("SHL")
        elif op == RPN_SHR:
            parts.append("SHR")
        elif op == RPN_CMP:
            parts.append("CMP")
        else:
            parts.append(f"OP({op})")
    return " ".join(parts)


# ---------------------------------------------------------------------------
# Minimal “lifter” in pure Python (mirrors the NASM behaviour for tests)
# ---------------------------------------------------------------------------

def lift_simple(ops: List[Tuple[str, int, int]]) -> bytes:
    """
    ops is a list of (mnemonic, dst_vreg, src_vreg_or_imm).
    Returns RPN bytecode.
    """
    out = bytearray()
    for mnem, dst, src in ops:
        if mnem == "mov":
            if isinstance(src, int) and src >= 0x100:  # treat large as imm
                out.append(RPN_CONST)
                out += struct.pack("<Q", src)
            else:
                out.append(RPN_VREG)
                out.append(src & 0xFF)
        elif mnem == "add":
            out.append(RPN_VREG)
            out.append(dst & 0xFF)
            out.append(RPN_VREG)
            out.append(src & 0xFF)
            out.append(RPN_ADD)
        elif mnem == "sub":
            out.append(RPN_VREG)
            out.append(dst & 0xFF)
            out.append(RPN_VREG)
            out.append(src & 0xFF)
            out.append(RPN_SUB)
        elif mnem == "xor":
            out.append(RPN_VREG)
            out.append(dst & 0xFF)
            out.append(RPN_VREG)
            out.append(src & 0xFF)
            out.append(RPN_XOR)
        elif mnem == "cmp":
            out.append(RPN_VREG)
            out.append(dst & 0xFF)
            out.append(RPN_VREG)
            out.append(src & 0xFF)
            out.append(RPN_CMP)
    return bytes(out)


if __name__ == "__main__":
    # self-test
    rpn = lift_simple([
        ("mov", 0, 0x1234),
        ("add", 0, 1),
    ])
    print("RPN:", rpn_to_string(rpn))
    v = {0: 0x10, 1: 0x20}
    print("eval:", hex(eval_rpn(rpn, v)))
