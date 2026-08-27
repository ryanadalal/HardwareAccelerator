.section .text
.globl _start

_start:
    li   t0, 6
    li   t1, 7
    li   t2, 0

multiply_loop:
    beq  t1, x0, check_result
    add  t2, t2, t0
    addi t1, t1, -1
    jal  x0, multiply_loop

check_result:
    li   t3, 42
    bne  t2, t3, fail
    la   t0, tohost
    li   t1, 1
    sw   t1, 0(t0)

pass_spin:
    jal  x0, pass_spin

fail:
    la   t0, tohost
    li   t1, 2
    sw   t1, 0(t0)

fail_spin:
    jal  x0, fail_spin

.section .tohost, "aw", @progbits
.align 6
.globl tohost
tohost: .dword 0
.globl fromhost
fromhost: .dword 0
