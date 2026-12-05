; ============================================================================
; lifter.asm – Stage 1 minimal lifter (clean-room fix)
; Lifts mov/add/sub/xor/cmp (reg-reg, RAX–RDI only) into RPN fragments.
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

%ifndef LIFTER_ASM
%define LIFTER_ASM

%include "tables.inc"

section .bss
align 8
vreg_table:     resq MAX_VREGS
rpn_buf:        resb RPN_BUF_MAX
rpn_len:        resd 1

section .text

; ---------------------------------------------------------------------------
lifter_init:
    push    rdi
    push    rcx
    xor     eax, eax
    mov     rdi, vreg_table
    mov     rcx, MAX_VREGS
    rep     stosq
    mov     dword [rpn_len], 0
    pop     rcx
    pop     rdi
    ret

; ---------------------------------------------------------------------------
emit_byte:                              ; AL = byte
    mov     ecx, [rpn_len]
    cmp     ecx, RPN_BUF_MAX - 1
    jae     .full
    mov     [rpn_buf + rcx], al
    inc     dword [rpn_len]
.full:
    ret

emit_vreg:                              ; AL = vreg index
    push    rax
    mov     al, RPN_VREG
    call    emit_byte
    pop     rax
    call    emit_byte
    ret

emit_const:                             ; RAX = imm64
    push    rax
    mov     al, RPN_CONST
    call    emit_byte
    pop     rax
    mov     ecx, [rpn_len]
    cmp     ecx, RPN_BUF_MAX - 8
    jae     .cfull
    mov     [rpn_buf + rcx], rax
    add     dword [rpn_len], 8
.cfull:
    ret

emit_op:                                ; AL = opcode
    call    emit_byte
    ret

; ---------------------------------------------------------------------------
; lift_instruction
;   RSI = instruction bytes, RDX = available length
;   Returns RAX = bytes consumed (0 = unsupported / error)
;
; Limitations (documented, not silent):
;   - Only REX.W (0x48).  REX.B / REX.R / REX.X → rejected (return 0).
;   - Only mod=11 (register-register).  Memory operands → rejected.
;   - Only registers RAX–RDI (indices 0-7).
; ---------------------------------------------------------------------------
lift_instruction:
    push    rbx
    push    r12
    push    r13

    xor     eax, eax
    test    rdx, rdx
    jz      .ret

    xor     r12, r12                    ; consumed
    movzx   ebx, byte [rsi]

    ; Require REX.W = 0x48 exactly (no other REX bits)
    cmp     bl, 0x48
    jne     .no_rex
    inc     r12
    cmp     r12, rdx
    jae     .fail
    movzx   ebx, byte [rsi + r12]
    jmp     .dispatch

.no_rex:
    ; Allow non-REX forms only for the B8+rd imm path is not supported
    ; without REX.W in this v1.  Reject.
    jmp     .fail

.dispatch:
    cmp     bl, 0x89
    je      .do_mov_rm_r
    cmp     bl, 0x8B
    je      .do_mov_r_rm
    cmp     bl, 0x01
    je      .do_add
    cmp     bl, 0x29
    je      .do_sub
    cmp     bl, 0x31
    je      .do_xor
    cmp     bl, 0x39
    je      .do_cmp
    cmp     bl, 0xB8
    jb      .fail
    cmp     bl, 0xBF
    ja      .fail
    jmp     .do_mov_imm

.fail:
    xor     eax, eax
    jmp     .ret

; Decode ModR/M: require mod=11, return dst=r/m in EAX, src=reg in R13D
.decode_modrm:
    inc     r12
    cmp     r12, rdx
    jae     .fail
    movzx   eax, byte [rsi + r12]
    mov     ecx, eax
    shr     ecx, 6
    cmp     cl, 3
    jne     .fail
    mov     r13d, eax
    shr     r13d, 3
    and     r13d, 7
    and     eax, 7
    ret

.do_mov_rm_r:
    call    .decode_modrm
    ; emit source
    push    rax
    mov     al, r13b
    call    emit_vreg
    pop     rax
    mov     eax, r12d
    inc     eax
    jmp     .ret

.do_mov_r_rm:
    call    .decode_modrm
    call    emit_vreg                   ; r/m is source
    mov     eax, r12d
    inc     eax
    jmp     .ret

.do_add:
    call    .decode_modrm
    push    rax
    call    emit_vreg                   ; dst
    mov     al, r13b
    call    emit_vreg                   ; src
    mov     al, RPN_ADD
    call    emit_op
    pop     rax
    mov     eax, r12d
    inc     eax
    jmp     .ret

.do_sub:
    call    .decode_modrm
    push    rax
    call    emit_vreg
    mov     al, r13b
    call    emit_vreg
    mov     al, RPN_SUB
    call    emit_op
    pop     rax
    mov     eax, r12d
    inc     eax
    jmp     .ret

.do_xor:
    call    .decode_modrm
    push    rax
    call    emit_vreg
    mov     al, r13b
    call    emit_vreg
    mov     al, RPN_XOR
    call    emit_op
    pop     rax
    mov     eax, r12d
    inc     eax
    jmp     .ret

.do_cmp:
    call    .decode_modrm
    push    rax
    call    emit_vreg
    mov     al, r13b
    call    emit_vreg
    mov     al, RPN_CMP
    call    emit_op
    pop     rax
    mov     eax, r12d
    inc     eax
    jmp     .ret

.do_mov_imm:
    ; B8+rd under REX.W → mov r64, imm64
    mov     eax, ebx
    sub     eax, 0xB8
    inc     r12
    mov     ecx, r12d
    add     ecx, 8
    cmp     rcx, rdx
    ja      .fail
    mov     rax, [rsi + r12]
    add     r12, 8
    call    emit_const
    mov     eax, r12d
    jmp     .ret

.ret:
    pop     r13
    pop     r12
    pop     rbx
    ret

lifter_get_rpn:
    mov     rsi, rpn_buf
    mov     edx, [rpn_len]
    ret

%endif ; LIFTER_ASM
