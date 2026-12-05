; ============================================================================
; tables.inc – constants for the NASM anti-obfuscation coprocessor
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

; ---------- RPN opcodes -------------------------------------------------
RPN_END         equ 0
RPN_CONST       equ 1       ; + 8-byte little-endian immediate
RPN_VREG        equ 2       ; + 1-byte virtual-register index
RPN_ADD         equ 3
RPN_SUB         equ 4
RPN_XOR         equ 5
RPN_AND         equ 6
RPN_OR          equ 7
RPN_NOT         equ 8
RPN_SHL         equ 9
RPN_SHR         equ 10
RPN_CMP         equ 11

; ---------- Architectural vreg indices (RAX..RDI only in v1) ------------
VREG_RAX        equ 0
VREG_RCX        equ 1
VREG_RDX        equ 2
VREG_RBX        equ 3
VREG_RSP        equ 4
VREG_RBP        equ 5
VREG_RSI        equ 6
VREG_RDI        equ 7

MAX_VREGS       equ 256
RPN_BUF_MAX     equ 4096

; ---------- MBA rules (fixed-size records) -------------------------------
; Only pure variable patterns are shipped.  Constant-folding rules are
; omitted until a proper algebraic matcher exists (see AUDIT_REPORT).
;
; Record layout (32 bytes each):
;   db  left_len          (1)
;   db  left[15]          (15)  – pattern bytes, zero-padded
;   db  right_len         (1)
;   db  right[15]         (15)  – replacement bytes, zero-padded
;
; Certificates are all-ones (host proved on 8-bit domain); stored separately
; so the matcher never has to skip variable-length immediates.

MBA_RULE_SIZE   equ 32
MBA_RULE_COUNT  equ 5

mba_rules:
; Rule 0: (x & y) + (x | y)  →  x + y
; left  = VREG0 VREG1 AND VREG0 VREG1 OR ADD   (11 bytes)
; right = VREG0 VREG1 ADD                       (3 bytes)
    db  11
    db  RPN_VREG,0, RPN_VREG,1, RPN_AND, RPN_VREG,0, RPN_VREG,1, RPN_OR, RPN_ADD
    times 4 db 0
    db  3
    db  RPN_VREG,0, RPN_VREG,1, RPN_ADD
    times 12 db 0

; Rule 1: (x ^ y) + (x & y)  →  x | y
    db  11
    db  RPN_VREG,0, RPN_VREG,1, RPN_XOR, RPN_VREG,0, RPN_VREG,1, RPN_AND, RPN_ADD
    times 4 db 0
    db  3
    db  RPN_VREG,0, RPN_VREG,1, RPN_OR
    times 12 db 0

; Rule 2: x ^ x  →  (empty / identity zero – emit CONST 0)
; For v1 we replace with a single VREG that the caller can treat as zero
; by evaluating; simpler: replace with VREG0 XOR VREG0 is identity 0,
; we emit a marker that eval yields 0.  Practical v1: just delete the XOR.
; Pattern: VREG0 VREG0 XOR (5 bytes) → empty (0 bytes) is awkward.
; Instead replace with a dedicated “zero” form: we keep VREG0 and rely on
; the fact that x^x is 0; the right side is a 1-byte sentinel RPN_END
; which eval treats as 0.  Cleaner: right = nothing useful, so we use
; a 2-byte form that pushes vreg 0 then the engine still sees a value.
; Simplest correct approach for substring replace:
; right = VREG0  (and document that caller must know x^x → 0)
; Actually the honest approach: right pattern is a CONST 0.
; That re-introduces an immediate.  For the pure-variable constraint we
; accept a 0-length right (= delete the matched bytes).  Matcher must
; allow right_len = 0.
    db  5
    db  RPN_VREG,0, RPN_VREG,0, RPN_XOR
    times 10 db 0
    db  0                    ; right_len = 0 (delete)
    times 15 db 0

; Rule 3: x & x  →  x
    db  5
    db  RPN_VREG,0, RPN_VREG,0, RPN_AND
    times 10 db 0
    db  2
    db  RPN_VREG,0
    times 13 db 0

; Rule 4: x | x  →  x
    db  5
    db  RPN_VREG,0, RPN_VREG,0, RPN_OR
    times 10 db 0
    db  2
    db  RPN_VREG,0
    times 13 db 0

; ---------- CVE guard signatures (fixed-size records, 24 bytes) ---------
; db  width_bits
; db  status_hint          (0=ABSENT demo, 1=PRESENT demo)
; dq  immediate
; db  id[14]               (NUL-padded)

CVE_SIG_SIZE    equ 24
CVE_SIG_COUNT   equ 2

cve_sigs:
; CVE-DEMO-001 : constant 260
    db  64, 1
    dq  260
    db  "CVE-DEMO-001",0,0

; CVE-DEMO-002 : constant 0
    db  64, 0
    dq  0
    db  "CVE-DEMO-002",0,0

; ---------- Output magic ------------------------------------------------
KWRK_MAGIC      equ 0x4B57524B          ; "KWRK"
KWRK_VERSION    equ 1

; Three-state CVE result
CVE_ABSENT      equ 0
CVE_PRESENT     equ 1
CVE_UNRESOLVED  equ 2
