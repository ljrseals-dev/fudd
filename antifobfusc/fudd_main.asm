; ============================================================================
; fudd_main.asm – single exported entry point for the analysis coprocessor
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

%ifndef FUDD_MAIN_ASM
%define FUDD_MAIN_ASM

%include "tables.inc"
%include "lifter.asm"
%include "mba_rewrite.asm"
%include "cfg_scan.asm"
%include "rpn_eval.asm"

section .bss
align 8
out_blob:       resb RPN_BUF_MAX + 64
out_blob_len:   resd 1

section .text

; ---------------------------------------------------------------------------
; fudd_analyze
;   RSI = pointer to raw instruction bytes
;   RDX = length of those bytes
;   RDI = pointer to 256-qword vreg value array (input context)
;   On return:
;     RSI = pointer to output blob
;     RDX = blob length
;     AL  = CVE status
;     ECX = unresolved count
;
; Output blob layout:
;   [u32] magic "KWRK"
;   [u16] version
;   [u16] reserved
;   [u32] rpn_len
;   [rpn…]
;   [u32] simplified_len
;   [simplified…]
;   [u8]  cve_status
;   [u32] unresolved_edges
; ---------------------------------------------------------------------------
global fudd_analyze
fudd_analyze:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    mov     r14, rsi                    ; keep insn pointer
    mov     r15, rdx                    ; keep insn length
    mov     r13, rdi                    ; keep vreg array

    call    lifter_init

    ; Lift as many instructions as possible
    xor     r12, r12                    ; offset into insn stream
.lift_loop:
    cmp     r12, r15
    jae     .lift_done
    lea     rsi, [r14 + r12]
    mov     rdx, r15
    sub     rdx, r12
    call    lift_instruction
    test    rax, rax
    jz      .lift_unsupported
    add     r12, rax
    jmp     .lift_loop

.lift_unsupported:
    ; Remaining bytes are unsupported → mark unresolved
    call    cfg_mark_unresolved

.lift_done:
    call    lifter_get_rpn              ; RSI=rpn, EDX=len
    mov     r12, rsi
    mov     r8d, edx                    ; original rpn len

    ; MBA simplify
    call    mba_simplify                ; RSI/EDX = simplified
    mov     r9, rsi
    mov     r10d, edx                   ; simplified len

    ; CVE scan on simplified form
    call    cfg_scan                    ; AL=status, ECX=unresolved
    mov     bl, al
    mov     bh, 0
    ; ECX already unresolved (may have been incremented earlier)

    ; Build output blob
    mov     rdi, out_blob
    ; magic
    mov     dword [rdi], KWRK_MAGIC
    ; version + reserved
    mov     word  [rdi + 4], KWRK_VERSION
    mov     word  [rdi + 6], 0
    ; rpn_len
    mov     dword [rdi + 8], r8d
    lea     rsi, [r12]
    lea     rdi, [out_blob + 12]
    mov     ecx, r8d
    rep     movsb
    ; simplified_len
    mov     eax, 12
    add     eax, r8d
    mov     dword [out_blob + rax], r10d
    add     eax, 4
    lea     rdi, [out_blob + rax]
    mov     rsi, r9
    mov     ecx, r10d
    rep     movsb
    add     eax, r10d
    ; cve status
    mov     [out_blob + rax], bl
    inc     eax
    ; unresolved
    mov     dword [out_blob + rax], ecx
    add     eax, 4

    mov     dword [out_blob_len], eax
    mov     rsi, out_blob
    mov     edx, eax
    mov     al, bl
    ; ECX already set

    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

%endif ; FUDD_MAIN_ASM
