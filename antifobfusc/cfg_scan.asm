; ============================================================================
; cfg_scan.asm – Stage 3 CVE guard pattern matcher (clean-room fix)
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

%ifndef CFG_SCAN_ASM
%define CFG_SCAN_ASM

%include "tables.inc"

section .bss
align 8
cfg_status:     resb 1
unresolved_cnt: resd 1

section .text

; ---------------------------------------------------------------------------
; cfg_scan
;   RSI = RPN bytecode
;   EDX = length
;   Returns:
;     AL  = CVE status (ABSENT / PRESENT / UNRESOLVED)
;     ECX = unresolved edge count
; ---------------------------------------------------------------------------
cfg_scan:
    push    rbx
    push    r12
    push    r13
    push    r14

    mov     byte [cfg_status], CVE_ABSENT
    mov     dword [unresolved_cnt], 0

    mov     r13, rsi                    ; base
    mov     r14d, edx                   ; length (preserved)

    xor     r12, r12                    ; index

.scan_loop:
    cmp     r12d, r14d
    jae     .done

    movzx   eax, byte [r13 + r12]
    inc     r12

    cmp     al, RPN_END
    je      .done
    cmp     al, RPN_CONST
    je      .skip_const
    cmp     al, RPN_VREG
    je      .skip_vreg
    cmp     al, RPN_CMP
    je      .handle_cmp
    jmp     .scan_loop

.skip_const:
    add     r12, 8
    jmp     .scan_loop

.skip_vreg:
    inc     r12
    jmp     .scan_loop

.handle_cmp:
    call    .match_cve_sigs
    jmp     .scan_loop

.done:
    mov     al, [cfg_status]
    mov     ecx, [unresolved_cnt]
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

; ---------------------------------------------------------------------------
; .match_cve_sigs – look for any CONST in the RPN that matches a signature
; ---------------------------------------------------------------------------
.match_cve_sigs:
    push    rax
    push    rcx
    push    r8
    push    r9
    push    r10

    mov     r8, cve_sigs
    xor     r9d, r9d                    ; sig index

.sig_loop:
    cmp     r9d, CVE_SIG_COUNT
    jae     .ms_done

    ; record: width(1), hint(1), imm(8), id(14)
    mov     r10, [r8 + 2]               ; immediate
    mov     rsi, r13
    mov     edx, r14d
    mov     rax, r10
    call    .rpn_has_const
    test    eax, eax
    jz      .next_sig

    movzx   eax, byte [r8 + 1]          ; status_hint
    mov     [cfg_status], al
    jmp     .ms_done

.next_sig:
    inc     r9d
    add     r8, CVE_SIG_SIZE
    jmp     .sig_loop

.ms_done:
    pop     r10
    pop     r9
    pop     r8
    pop     rcx
    pop     rax
    ret

; ---------------------------------------------------------------------------
; .rpn_has_const
;   RAX = constant to find
;   RSI = RPN base, EDX = length
;   Returns EAX = 1 if found, 0 otherwise
; ---------------------------------------------------------------------------
.rpn_has_const:
    push    rbx
    push    rcx
    push    rdx
    push    rsi

    mov     rbx, rax
    xor     ecx, ecx

.hc_loop:
    cmp     ecx, edx
    jae     .hc_no

    movzx   eax, byte [rsi + rcx]
    inc     ecx

    cmp     al, RPN_CONST
    je      .hc_check
    cmp     al, RPN_VREG
    je      .hc_skip1
    jmp     .hc_loop

.hc_skip1:
    inc     ecx
    jmp     .hc_loop

.hc_check:
    cmp     ecx, edx
    jae     .hc_no
    mov     rax, [rsi + rcx]
    add     ecx, 8
    cmp     rax, rbx
    je      .hc_yes
    jmp     .hc_loop

.hc_yes:
    mov     eax, 1
    jmp     .hc_ret
.hc_no:
    xor     eax, eax
.hc_ret:
    pop     rsi
    pop     rdx
    pop     rcx
    pop     rbx
    ret

; ---------------------------------------------------------------------------
cfg_mark_unresolved:
    inc     dword [unresolved_cnt]
    mov     byte [cfg_status], CVE_UNRESOLVED
    ret

%endif ; CFG_SCAN_ASM
