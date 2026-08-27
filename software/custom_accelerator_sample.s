.section .text
.globl _start
.set MMIO, 0x90000000
.set RESULT_BASE, 0x80002000

_start:
    li   t0, MMIO
    la   t1, matrix_a
    sw   t1, 32(t0)
    li   t1, 0x91000000
    sw   t1, 36(t0)
    li   t1, 16
    sw   t1, 40(t0)
    li   t1, 1
    sw   t1, 44(t0)

wait_a:
    lw   t1, 44(t0)
    beq  t1, x0, wait_a

    la   t1, matrix_b
    sw   t1, 32(t0)
    li   t1, 0x92000000
    sw   t1, 36(t0)
    li   t1, 16
    sw   t1, 40(t0)
    li   t1, 1
    sw   t1, 44(t0)

wait_b:
    lw   t1, 44(t0)
    beq  t1, x0, wait_b

    li   t1, 1
    sw   t1, 4(t0)
    sw   x0, 12(t0)
    sw   x0, 16(t0)
    sw   t1, 0(t0)

wait_accelerator:
    lw   t1, 8(t0)
    andi t2, t1, 1
    bne  t2, x0, wait_accelerator

    li   t1, 0x93000000
    sw   t1, 32(t0)
    li   t1, RESULT_BASE
    sw   t1, 36(t0)
    li   t1, 1024
    sw   t1, 40(t0)
    li   t1, 1
    sw   t1, 44(t0)

wait_c:
    lw   t1, 44(t0)
    beq  t1, x0, wait_c

    li   s0, 0
verify_row:
    li   s1, 0
verify_col:
    slli t0, s0, 6
    slli t1, s1, 2
    add  t0, t0, t1
    li   t1, RESULT_BASE
    add  t0, t0, t1
    lw   t2, 0(t0)
    addi t3, s0, 1
    slli t3, t3, 1
    bne  t2, t3, fail
    addi s1, s1, 1
    li   t1, 16
    bne  s1, t1, verify_col
    addi s0, s0, 1
    bne  s0, t1, verify_row

    li   t0, 0x80001000
    li   t1, 1
    sw   t1, 0(t0)
pass_spin:
    jal  x0, pass_spin

fail:
    li   t0, 0x80001000
    li   t1, 2
    sw   t1, 0(t0)
fail_spin:
    jal  x0, fail_spin

.section .rodata
.align 2
matrix_a:
    .byte 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16
matrix_b:
    .byte 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2

.section .tohost, "aw", @progbits
.align 6
.globl tohost
tohost: .dword 0
.globl fromhost
fromhost: .dword 0
