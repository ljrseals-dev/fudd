; ============================================================================
; rpn_eval.asm – evaluate a reverse-Polish bit-vector expression (64-bit)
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

%ifndef RPN_EVAL_ASM
%define RPN_EVAL_ASM

%include "tables.inc"

; ---------------------------------------------------------------------------
; rpn_eval
;   RSI = pointer to RPN bytecode
;   RDX = length of bytecode
;   RDI = pointer to array of 256 qword virtual-register values (input)
;   Returns RAX = result of evaluation
;   Clobbers: RBX, RCX, R8-R11, flags
;   Safe on empty / malformed input (returns 0, never underflows the stack).
; ---------------------------------------------------------------------------
rpn_eval:
    push    rbp
    mov     rbp, rsp
    sub     rsp, 2048                   ; evaluation stack (256 qwords)

    xor     r11, r11                    ; stack depth (NEVER use RCX for this)
    xor     r8, r8                      ; bytecode index

.loop:
    cmp     r8, rdx
    jae     .done

    movzx   eax, byte [rsi + r8]
    inc     r8

    cmp     al, RPN_END
    je      .done
    cmp     al, RPN_CONST
    je      .push_const
    cmp     al, RPN_VREG
    je      .push_vreg
    cmp     al, RPN_ADD
    je      .op_add
    cmp     al, RPN_SUB
    je      .op_sub
    cmp     al, RPN_XOR
    je      .op_xor
    cmp     al, RPN_AND
    je      .op_and
    cmp     al, RPN_OR
    je      .op_or
    cmp     al, RPN_NOT
    je      .op_not
    cmp     al, RPN_SHL
    je      .op_shl
    cmp     al, RPN_SHR
    je      .op_shr
    cmp     al, RPN_CMP
    je      .op_cmp
    ; unknown opcode – ignore
    jmp     .loop

.push_const:
    cmp     r8, rdx
    jae     .done                       ; truncated immediate → stop
    mov     rax, [rsi + r8]
    add     r8, 8
    cmp     r11, 256
    jae     .loop                       ; stack full – drop
    mov     [rsp + r11*8], rax
    inc     r11
    jmp     .loop

.push_vreg:
    cmp     r8, rdx
    jae     .done
    movzx   eax, byte [rsi + r8]
    inc     r8
    and     eax, 0xFF
    mov     rax, [rdi + rax*8]
    cmp     r11, 256
    jae     .loop
    mov     [rsp + r11*8], rax
    inc     r11
    jmp     .loop

; ----- pop two values; on underflow supply 0 -----------------------------
; Out: R9 = right, R10 = left.  Depth adjusted.
.pop2:
    xor     r9, r9
    xor     r10, r10
    test    r11, r11
    jz      .pop2_ret
    dec     r11
    mov     r9, [rsp + r11*8]           ; right
    test    r11, r11
    jz      .pop2_ret
    dec     r11
    mov     r10, [rsp + r11*8]          ; left
.pop2_ret:
    ret

.push1:                                  ; push RAX
    cmp     r11, 256
    jae     .push1_ret
    mov     [rsp + r11*8], rax
    inc     r11
.push1_ret:
    ret

.op_add:
    call    .pop2
    mov     rax, r10
    add     rax, r9
    call    .push1
    jmp     .loop

.op_sub:
    call    .pop2
    mov     rax, r10
    sub     rax, r9
    call    .push1
    jmp     .loop

.op_xor:
    call    .pop2
    mov     rax, r10
    xor     rax, r9
    call    .push1
    jmp     .loop

.op_and:
    call    .pop2
    mov     rax, r10
    and     rax, r9
    call    .push1
    jmp     .loop

.op_or:
    call    .pop2
    mov     rax, r10
    or      rax, r9
    call    .push1
    jmp     .loop

.op_shl:
    call    .pop2
    mov     rax, r10
    mov     rcx, r9                     ; shift count – RCX is free here
    and     cl, 63
    shl     rax, cl
    call    .push1
    jmp     .loop

.op_shr:
    call    .pop2
    mov     rax, r10
    mov     rcx, r9
    and     cl, 63
    shr     rax, cl
    call    .push1
    jmp     .loop

.op_not:
    xor     rax, rax
    test    r11, r11
    jz      .not_push
    dec     r11
    mov     rax, [rsp + r11*8]
    not     rax
.not_push:
    call    .push1
    jmp     .loop

.op_cmp:
    call    .pop2
    cmp     r10, r9
    setne   al
    movzx   rax, al
    call    .push1
    jmp     .loop

.done:
    xor     rax, rax
    test    r11, r11
    jz      .ret
    dec     r11
    mov     rax, [rsp + r11*8]
.ret:
    mov     rsp, rbp
    pop     rbp
    ret

%endif ; RPN_EVAL_ASM
