.section .text
.globl _start

_start:
    # 1. Load immediate values into registers
    addi x1, x0, 10         # x1 = 10 (0x0A)
    addi x2, x0, 20         # x2 = 20 (0x14)

    # 2. Check RAW forwarding / ALU operations
    add  x3, x1, x2         # x3 = 30 (0x1E)
    sub  x4, x2, x1         # x4 = 10 (0x0A)

    # 3. Base DRAM pointer for memory operations (0x80000100)
    li   x7, 0x80000100

    # 4. Memory Store (SW) to valid DRAM address
    sw   x3, 0(x7)          # Store 30 to address 0x80000100

    # 5. Load-Use Hazard Check
    lw   x5, 0(x7)          # x5 = Mem[0x80000100] = 30 (0x1E)
    add  x6, x5, x1         # x6 = 30 + 10 = 40 (0x28)

    # 7. Check AUIPC-to-JALR forwarding and the link return path
    auipc x8, 0
    jalr  x1, x8, 12
    jal   x0, after_jalr
    addi  x10, x0, 42
    jalr  x0, x1, 0
after_jalr:

    # 8. Exit Spike cleanly via HTIF tohost

    la   x10, tohost
    li   x11, 1
    sw   x11, 0(x10)
spin:
    j    spin

.section .tohost, "aw", @progbits
.align 6
.globl tohost
tohost: .dword 0
.globl fromhost
fromhost: .dword 0
