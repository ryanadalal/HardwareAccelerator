    .section .text
    .globl _start
_start:
    la      t0, trap_handler
    csrw    mtvec, t0
    ecall

after_ecall:
    li      t0, 1
    la      t1, tohost
    sw      t0, 0(t1)
1:  j       1b

trap_handler:
    csrr    t1, mcause
    li      t2, 11
    bne     t1, t2, fail
    csrr    t1, mepc
    la      t2, after_ecall
    addi    t2, t2, -4
    bne     t1, t2, fail
    addi    t1, t1, 4
    csrw    mepc, t1
    mret

fail:
    li      t0, 3
    la      t1, tohost
    sw      t0, 0(t1)
2:  j       2b

    .section .tohost,"aw",@progbits
    .balign 8
    .globl tohost
tohost:
    .dword 0
