# RV32I CPU and Matrix Accelerator

This project contains a five-stage RV32I CPU, a 16x16 signed INT8 matrix
accelerator, memory-mapped control registers, and a word-packed DMA engine.

## Main parts

- `rtl/core/cpu.sv`: CPU top level. Connects the five pipeline stages, register
  file, memory interface, branch prediction, hazards, CSR logic, and traps.
- `rtl/core/common/cpu_types.svh`: package containing the packed structs used
  for pipeline stages, ports, hazards, forwarding, CSR state, and wires.
- `rtl/core/common/alu.sv`: combinational RV32I arithmetic and logic unit,
  including arithmetic, shifts, comparisons, and bitwise operations.
- `rtl/core/common/decoder.sv`: extracts opcode, register fields, function
  fields, and sign-extended instruction immediates.
- `rtl/core/common/control_unit.sv`: converts decoded instruction fields into
  register, ALU, memory, branch, jump, CSR, and trap control signals.
- `rtl/core/common/regfile.sv`: 32-entry RV32I register file with reset,
  writeback bypassing, and a hardwired zero register.
- `rtl/core/common/memory.sv`: little-endian instruction/data RAM with
  asynchronous reads, clocked writes, byte/halfword/word accesses, sign or
  zero extension, and misalignment detection.
- `rtl/core/frontend/btb.sv`: 16-entry branch target buffer with target
  prediction, two-bit branch counters, and prediction statistics.
- `rtl/core/decode/decode.sv`: decode-stage module that combines the
  decoder and control unit, reads CSR values, and checks instruction legality.
- `rtl/core/execute/execute.sv`: execute-stage operand selection, EX/MEM
  and MEM/WB forwarding, ALU operation, branch comparison, and jump targets.
- `rtl/core/hazards/hazard.sv`: detects load-use hazards, selects
  forwarding sources, and produces stall and flush controls.
- `rtl/core/pipeline/pipeline_regs.sv`: clocked IF/ID, ID/EX, EX/MEM, and
  MEM/WB pipeline-register modules.
- `rtl/core/csr/csr.sv`: machine CSR storage, CSR read/modify/write
  operations, exception state, trap causes, and `mret` handling.
- `rtl/accelerator/accelerator.sv`: accelerator top level. Connects the
  controller, systolic array, A/B input memories, and C result memory.
- `rtl/accelerator/controller.sv`: sequences accelerator loading, computation,
  and completion for the configured matrix dimensions.
- `rtl/accelerator/array.sv`: instantiates and wires the 16x16 processing
  element array and propagates matrix data through the systolic structure.
- `rtl/accelerator/pe.sv`: processing element that performs signed INT8
  multiply-accumulate operations and passes values to neighboring elements.
- `rtl/dma.sv`: word-packed DMA engine that transfers 32-bit words in either
  direction between CPU RAM and accelerator A, B, or C memory.
- `rtl/mmio.sv`: memory-mapped control/status and DMA descriptor registers
  used by the CPU to configure and start operations.
- `rtl/soc.sv`: system integration top level connecting the CPU, RAM, DMA,
  MMIO block, and accelerator, including address decoding.
- `sim/tb_cpu.cpp`: standalone CPU testbench. Loads a HEX image into the CPU's
  internal RAM, clocks the CPU, watches `tohost`, and reports pass/fail and
  branch/load-use counters.
- `sim/tb_soc.cpp`: full SoC testbench. Clocks the CPU, RAM, MMIO, DMA, and
  accelerator together; it also checks matrix results and measures cycle and
  host wall-clock intervals for comparison tests.
- `software/accelerator_compare.s`: identical CPU/accelerator workload with
  correctness checking and cycle/wall-clock measurements.
- `software/custom_sample.s`: small standalone RV32I example for `run-custom`.
- `software/custom_accelerator_sample.s`: DMA, accelerator, result-DMA, and
  verification example for `run-custom-soc`.
- `software/coremark_portme.c` and `software/coremark_start.s`: bare-metal
  CoreMark port used to stress and validate the CPU.

The file guide above covers every design `.sv` and `.svh` source under `rtl/`.
The `.sv` and `.svh` files under `compliance/riscv-arch-test/` belong to the
vendored ACT test and coverage infrastructure; they are not part of the CPU,
SoC, or accelerator implementation.

## Requirements

Install Verilator, GNU Make, an RV32-capable `riscv64-linux-gnu-gcc`,
`riscv64-linux-gnu-objcopy`, Spike for the CPU golden-model test, and `sv2v`
plus Yosys for synthesis reports.

## Run the tests

From this directory:

```sh
make sim
make run-custom
make run-custom-soc
make compare-sim
make golden-cpu
make synth-xilinx
make coverage-soc
```

`make synth-xilinx` converts the SystemVerilog with `sv2v`, then maps the CPU
and complete SoC to XC7 6-input LUTs, Xilinx flip-flops, and DSPs. The mapped
statistics are in `reports/cpu_xc7_stat.txt` and `reports/soc_xc7_stat.txt`;
the memory inventories are in the matching `*_memory.txt` files, with JSON
netlists beside them. The large asynchronous memories are retained as explicit
memory black boxes for the LUT/FF report and counted separately by bit capacity;
expanding them into muxes would not represent a practical FPGA memory
implementation. Vivado is still required for device-specific Artix-7 or
Kintex-7 BRAM packing, timing, and power reports.

The current generated XC7 estimates are:

| Top | LUT6 | Flip-flops | DSP48E1 | Memory bits |
| --- | ---: | ---: | ---: | ---: |
| CPU | 3,188 | 2,863 | 0 | 8,388,608 |
| SoC | 9,858 | 8,165 | 267 | 9,437,184 |

The LUT, flip-flop, and DSP values exclude the black-boxed memories; the
memory-bit column records their exact capacity. Use Vivado with the target
part and constraints for final BRAM/LUTRAM packing and utilization percentages.

`make run-custom` assembles and runs `software/custom_sample.s` on the
standalone CPU. The sample computes 6 times 7 using RV32I instructions and
writes `tohost=1` when the result is correct. Run another RV32I assembly
program with:

```sh
make run-custom CUSTOM_PROGRAM=software/your_program.s
```

The custom program should use `software/link.ld`, define `_start`, and write
`1` to the `tohost` symbol on success or `2` on failure. Optional controls are
`MAX_CYCLES=1000000` and `TOHOST=0x80001000`.

`make run-custom-soc` assembles and runs
`software/custom_accelerator_sample.s` through the complete SoC. It uses DMA
to load two 16-byte vectors into accelerator memory, runs the accelerator with
`K=1`, DMA-reads the 16x16 result back into CPU RAM, verifies every result in
software, and writes `tohost=1` on success. Run another SoC program with:

```sh
make run-custom-soc CUSTOM_SOC_PROGRAM=software/your_program.s
```

`make golden-cpu` builds the installed CoreMark sources for RV32I, runs the
image on Spike, and then runs the same image on the RTL CPU. CoreMark reports
success through `tohost=1`; validation errors report `tohost=2`. Set
`COREMARK_DIR=/path/to/coremark` if CoreMark is installed somewhere else.

`make sim` runs the CPU smoke test. `make compare-sim` runs the same 16x16 by
16x16 matrix multiplication on the CPU and accelerator, checks all 256
results, and prints cycle and host wall-clock speedups. The accelerator
measurement includes DMA input transfers, computation, and DMA result
writeback.

`make coverage-soc` writes `coverage.dat` and an annotated report in
`coverage_annotated/`. Coverage is stimulus coverage, not a proof of
correctness.

The CPU uses PIO/MMIO for control and descriptors only. It writes accelerator
start, matrix dimensions, DMA source/destination, transfer size, and start
commands through the control registers; DMA performs the matrix data movement.

## DMA registers

The MMIO base is `0x90000000`:

| Offset | Function |
|---:|---|
| `0x00` | Accelerator start |
| `0x04` | K dimension |
| `0x08` | Accelerator status |
| `0x0c` | A base offset |
| `0x10` | B base offset |
| `0x20` | DMA source byte address in CPU RAM |
| `0x24` | DMA destination byte address; `0x91...`=A, `0x92...`=B, `0x93...`=C, `0x80...`=CPU RAM |
| `0x28` | DMA transfer size in bytes; use a multiple of 4 |
| `0x2c` | DMA start write and completion read |

DMA transfers use little-endian 32-bit words. A/B transfers unpack each word
into four consecutive signed INT8 elements. C transfers move 32-bit result
words into CPU RAM.

## Clean generated files

```sh
make clean
```

The compliance directory is retained because it is the external RISC-V test
suite used by `scripts/run_act_tests.sh`.
