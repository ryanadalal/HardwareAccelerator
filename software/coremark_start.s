.section .text.start
.globl _start

_start:
    li   sp, 0x8003f000
    li   t0, 0x8000f004
    sw   zero, 0(t0)
    call main
    li   t0, 0x8000f004
    lw   t1, 0(t0)
    bne  t1, zero, fail
    li   t0, 0x8000f000
    li   t1, 1
    sw   t1, 0(t0)
spin:
    j    spin

fail:
    li   t0, 0x8000f000
    li   t1, 2
    sw   t1, 0(t0)
fail_spin:
    j    fail_spin

.section .tohost, "aw", @progbits
.align 6
.globl tohost
tohost: .dword 0
.globl fromhost
fromhost: .dword 0
