#!/usr/bin/env python3
"""
difftest.py – differential tester between the Python reference model
and the expected RPN produced by the NASM lifter.

Copyright (c) 2024-2026 Peter Garba (pgarba/kraftwerk)
Copyright (c) 2026 Zero-App OS NASM port contributors

MIT License – see LICENSE file.
"""

from __future__ import annotations
import random
import struct
import sys
from pathlib import Path

from ref_model import eval_rpn, lift_simple, rpn_to_string, MASK64

def random_vregs() -> dict[int, int]:
    return {i: random.getrandbits(64) for i in range(16)}


def test_add():
    rpn = lift_simple([("add", 0, 1)])
    for _ in range(1000):
        v = random_vregs()
        got = eval_rpn(rpn, v)
        expect = (v[0] + v[1]) & MASK64
        assert got == expect, f"add failed: {got:#x} != {expect:#x}"
    print("[PASS] add  (1000 random inputs)")


def test_sub():
    rpn = lift_simple([("sub", 0, 1)])
    for _ in range(1000):
        v = random_vregs()
        got = eval_rpn(rpn, v)
        expect = (v[0] - v[1]) & MASK64
        assert got == expect
    print("[PASS] sub  (1000 random inputs)")


def test_xor():
    rpn = lift_simple([("xor", 0, 1)])
    for _ in range(1000):
        v = random_vregs()
        got = eval_rpn(rpn, v)
        expect = (v[0] ^ v[1]) & MASK64
        assert got == expect
    print("[PASS] xor  (1000 random inputs)")


def test_mba_identity_0():
    """(x & y) + (x | y) == x + y"""
    # Build left-hand RPN: VREG0 VREG1 AND  VREG0 VREG1 OR  ADD
    left = bytes([
        2, 0, 2, 1, 6,          # x y AND
        2, 0, 2, 1, 7,          # x y OR
        3,                      # ADD
    ])
    right = bytes([2, 0, 2, 1, 3])  # x y ADD
    for _ in range(1000):
        v = random_vregs()
        assert eval_rpn(left, v) == eval_rpn(right, v)
    print("[PASS] MBA rule 0  (1000 random inputs)")


def test_mba_identity_1():
    """(x ^ y) + (x & y) == x | y"""
    left = bytes([
        2, 0, 2, 1, 5,          # x y XOR
        2, 0, 2, 1, 6,          # x y AND
        3,                      # ADD
    ])
    right = bytes([2, 0, 2, 1, 7])  # x y OR
    for _ in range(1000):
        v = random_vregs()
        assert eval_rpn(left, v) == eval_rpn(right, v)
    print("[PASS] MBA rule 1  (1000 random inputs)")


def test_mba_identity_3():
    """x ^ x == 0"""
    left = bytes([2, 0, 2, 0, 5])
    right = bytes([1]) + struct.pack("<Q", 0)
    for _ in range(1000):
        v = random_vregs()
        assert eval_rpn(left, v) == eval_rpn(right, v)
    print("[PASS] MBA rule 3  (1000 random inputs)")


def main() -> int:
    random.seed(0x4B52414654)  # "KRAFT"
    tests = [
        test_add,
        test_sub,
        test_xor,
        test_mba_identity_0,
        test_mba_identity_1,
        test_mba_identity_3,
    ]
    failed = 0
    for t in tests:
        try:
            t()
        except AssertionError as e:
            print(f"[FAIL] {t.__name__}: {e}")
            failed += 1
    if failed:
        print(f"\n{failed} test(s) failed")
        return 1
    print("\nAll differential tests passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
