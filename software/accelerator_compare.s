/* CPU reference followed by an accelerator launch using the same vectors. */
.section .text
.globl _start
.set MMIO, 0x90000000
.set REF_BASE, 0x80002000
.set CYCLE_BASE, 0x80003000
.set K_DIM, 16

_start:
    li   t0, CYCLE_BASE
    li   t1, 1
    sw   t1, 0(t0)
    /* CPU reference: C[i][j] = sum(A[i][k] * B[k][j]). */
    la   s4, packed_a
    la   s5, packed_b
    li   s6, REF_BASE
    li   s0, 0
cpu_row:
    li   s1, 0
cpu_col:
    li   s2, 0
    li   s3, 0
cpu_inner:
    slli t0, s0, 4
    add  t0, t0, s2
    add  t0, t0, s4
    lbu  t1, 0(t0)
    slli t0, s2, 4
    add  t0, t0, s1
    add  t0, t0, s5
    lbu  t2, 0(t0)
    li   t3, 0
    add  t4, t1, x0
cpu_mul:
    beq  t4, x0, cpu_mul_done
    add  t3, t3, t2
    addi t4, t4, -1
    j    cpu_mul
cpu_mul_done:
    add  s3, s3, t3
    addi s2, s2, 1
    li   t5, 16
    bne  s2, t5, cpu_inner
    sw   s3, 0(s6)
    addi s6, s6, 4
    addi s1, s1, 1
    bne  s1, t5, cpu_col
    addi s0, s0, 1
    bne  s0, t5, cpu_row

start_accelerator:
    li   t0, CYCLE_BASE
    li   t1, 1
    sw   t1, 4(t0)
    sw   t1, 8(t0)

    /* DMA 256 packed bytes from the software table into A memory. */
    li   t0, MMIO
    la   t1, packed_a
    sw   t1, 32(t0)
    li   t2, 0x91000000
    sw   t2, 36(t0)
    li   t2, 256
    sw   t2, 40(t0)
    li   t2, 1
    sw   t2, 44(t0)
transfer_a_wait:
    lw   t2, 44(t0)
    beq  t2, x0, transfer_a_wait

    /* DMA 256 packed bytes from the software table into B memory. */
    la   t1, packed_b
    sw   t1, 32(t0)
    li   t2, 0x92000000
    sw   t2, 36(t0)
    li   t2, 256
    sw   t2, 40(t0)
    li   t2, 1
    sw   t2, 44(t0)
transfer_b_wait:
    lw   t2, 44(t0)
    beq  t2, x0, transfer_b_wait

    li   t0, MMIO
    li   t1, K_DIM
    sw   t1, 4(t0)
    sw   x0, 12(t0)
    sw   x0, 16(t0)
    li   t0, MMIO
    li   t1, 1
    sw   t1, 0(t0)
    /* Allow the 16x16 array to compute and drain. */
    li   t2, 128
wait_done:
    addi t2, t2, -1
    bne  t2, x0, wait_done
    lw   t1, 8(t0)
    /* Read the result back so the accelerator interval includes egress. */
    li   t0, MMIO
    li   t1, 0x93000000
    sw   t1, 32(t0)
    li   t2, 0x80004000
    sw   t2, 36(t0)
    li   t2, 1024
    sw   t2, 40(t0)
    li   t2, 1
    sw   t2, 44(t0)
transfer_c_wait:
    lw   t2, 44(t0)
    beq  t2, x0, transfer_c_wait
    li   t0, CYCLE_BASE
    li   t1, 1
    sw   t1, 12(t0)
    li   t0, 0x80001000
    li   t1, 2
    sw   t1, 0(t0)
spin:
    j    spin

.section .tohost, "aw", @progbits
.align 6
.globl tohost
tohost: .dword 0
.globl fromhost
fromhost: .dword 0

.section .rodata
.align 2
packed_a:
    .word 0x00000001, 0x00000000, 0x00000000, 0x00000000
    .word 0x00000100, 0x00000000, 0x00000000, 0x00000000
    .word 0x00010000, 0x00000000, 0x00000000, 0x00000000
    .word 0x01000000, 0x00000000, 0x00000000, 0x00000000
    .word 0x00000000, 0x00000001, 0x00000000, 0x00000000
    .word 0x00000000, 0x00000100, 0x00000000, 0x00000000
    .word 0x00000000, 0x00010000, 0x00000000, 0x00000000
    .word 0x00000000, 0x01000000, 0x00000000, 0x00000000
    .word 0x00000000, 0x00000000, 0x00000001, 0x00000000
    .word 0x00000000, 0x00000000, 0x00000100, 0x00000000
    .word 0x00000000, 0x00000000, 0x00010000, 0x00000000
    .word 0x00000000, 0x00000000, 0x01000000, 0x00000000
    .word 0x00000000, 0x00000000, 0x00000000, 0x00000001
    .word 0x00000000, 0x00000000, 0x00000000, 0x00000100
    .word 0x00000000, 0x00000000, 0x00000000, 0x00010000
    .word 0x00000000, 0x00000000, 0x00000000, 0x01000000
packed_b:
    .rept 16
    .word 0x04030201, 0x08070605, 0x0c0b0a09, 0x100f0e0d
    .endr
