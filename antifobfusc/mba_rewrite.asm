; ============================================================================
; mba_rewrite.asm – Stage 2 fixed-point MBA rewrite engine (clean-room fix)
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

%ifndef MBA_REWRITE_ASM
%define MBA_REWRITE_ASM

%include "tables.inc"

section .bss
align 8
mba_work:       resb RPN_BUF_MAX
mba_work_len:   resd 1
mba_out:        resb RPN_BUF_MAX
mba_out_len:    resd 1

section .text

; ---------------------------------------------------------------------------
; mba_simplify
;   RSI = input RPN, EDX = length
;   On return: RSI = simplified RPN, EDX = new length
;   Up to 32 fixed-point iterations over the fixed-size rule table.
; ---------------------------------------------------------------------------
mba_simplify:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    mov     ecx, edx
    cmp     ecx, RPN_BUF_MAX
    jae     .too_big
    mov     rdi, mba_work
    push    rsi
    rep     movsb
    pop     rsi
    mov     dword [mba_work_len], edx

    mov     r15d, 32                    ; iteration budget

.iter:
    test    r15d, r15d
    jz      .done
    dec     r15d

    xor     r13d, r13d                  ; rule index
    mov     r14, mba_rules

.rule_loop:
    cmp     r13d, MBA_RULE_COUNT
    jae     .next_iter

    ; fixed record: left_len, left[15], right_len, right[15]
    movzx   ebx, byte [r14]             ; left_len
    lea     r12, [r14 + 1]              ; left pattern
    movzx   r9d, byte [r14 + 16]        ; right_len
    lea     r8, [r14 + 17]              ; right pattern

    ; search
    mov     rsi, mba_work
    mov     edx, [mba_work_len]
    call    .find_pattern               ; RAX = offset or -1
    cmp     rax, -1
    je      .next_rule

    ; replace
    mov     r10, rax                    ; match offset
    ; prefix
    mov     rdi, mba_out
    mov     rsi, mba_work
    mov     ecx, r10d
    rep     movsb
    ; right-hand side
    mov     rsi, r8
    mov     ecx, r9d
    rep     movsb
    ; suffix
    lea     rsi, [mba_work + r10]
    add     rsi, rbx
    mov     ecx, [mba_work_len]
    sub     ecx, r10d
    sub     ecx, ebx
    js      .next_rule                  ; should not happen
    rep     movsb

    mov     eax, [mba_work_len]
    sub     eax, ebx
    add     eax, r9d
    cmp     eax, RPN_BUF_MAX
    jae     .too_big
    mov     dword [mba_out_len], eax

    ; copy out → work
    mov     rsi, mba_out
    mov     rdi, mba_work
    mov     ecx, eax
    rep     movsb
    mov     dword [mba_work_len], eax

    ; restart from rule 0 after a hit
    xor     r13d, r13d
    mov     r14, mba_rules
    jmp     .rule_loop

.next_rule:
    inc     r13d
    add     r14, MBA_RULE_SIZE
    jmp     .rule_loop

.next_iter:
    jmp     .iter

.done:
    mov     rsi, mba_work
    mov     edx, [mba_work_len]
    jmp     .ret

.too_big:
    xor     edx, edx
    mov     rsi, mba_work

.ret:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

; ---------------------------------------------------------------------------
; .find_pattern
;   RSI = haystack, EDX = length
;   R12 = needle, EBX = needle length
;   Returns RAX = byte offset of first match, or -1 if not found.
;   (Match at offset 0 is valid and must NOT be confused with “not found”.)
; ---------------------------------------------------------------------------
.find_pattern:
    push    rcx
    push    rdi
    push    r8
    push    r9

    mov     rax, -1
    test    ebx, ebx
    jz      .fp_ret                     ; empty needle → treat as not found
    cmp     edx, ebx
    jb      .fp_ret

    mov     r8d, edx
    sub     r8d, ebx
    xor     r9d, r9d                    ; current offset

.fp_loop:
    cmp     r9d, r8d
    ja      .fp_ret

    mov     rdi, rsi
    add     rdi, r9
    push    rsi
    mov     rsi, r12
    mov     rcx, rbx
    repe    cmpsb
    pop     rsi
    je      .fp_found

    inc     r9d
    jmp     .fp_loop

.fp_found:
    mov     eax, r9d

.fp_ret:
    pop     r9
    pop     r8
    pop     rdi
    pop     rcx
    ret

%endif ; MBA_REWRITE_ASM
