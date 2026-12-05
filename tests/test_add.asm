; ============================================================================
; tests/test_add.asm – differential test fragment for ADD
;
; Copyright (c) 2024-2026 Peter Garba (pgarba/kraftwerk)
; Copyright (c) 2026 Zero-App OS NASM port contributors
;
; Permission is hereby granted, free of charge, to any person obtaining a copy
; of this software and associated documentation files (the "Software"), to deal
; in the Software without restriction, including without limitation the rights
; to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
; copies of the Software, and to permit persons to whom the Software is
; furnished to do so, subject to the following conditions:
;
; The above copyright notice and this permission notice shall be included in all
; copies or substantial portions of the Software.
;
; THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
; IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
; FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
; AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
; LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
; OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
; SOFTWARE.
; ============================================================================

; Expected host RPN (from ref_model.lift_simple([("add",0,1)])):
;   VREG(0) VREG(1) ADD
; Byte sequence: 02 00 02 01 03

bits 64
section .text
global _start
_start:
    ; The actual NASM lifter is exercised by the host difftest harness.
    ; This file exists so that CI can assemble it and confirm the
    ; copyright header is present.
    ret
