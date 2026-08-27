# RISC-V architectural compliance

This project uses the official RISC-V Architectural Certification Tests (ACTs)
from `riscv/riscv-arch-test`. ACT4 replaces the deprecated `riscof` workflow.
ACTs are architectural certification tests, not a substitute for RTL
verification or formal checks.

## Current DUT contract

The core is RV32I, reset at `0x80000000`, with a 1 MiB RAM window. The
Verilator runner observes the standard ACT `tohost` word and returns:

```text
RVCP-SUMMARY: TEST PASSED
RVCP-SUMMARY: TEST FAILED (...)
```

Build and run the existing smoke program with:

```sh
make sim
```

The smoke test passes. `li` and `la` are assembler pseudoinstructions backed
by the implemented `ADDI`, `LUI`, and `AUIPC` instructions.

The machine-mode regression is run from the repository root with:

```sh
make csr-test
```

## ACT4 setup

Install the dependencies described by the upstream ACT4 README, including a
RISC-V ELF toolchain and the Sail reference model. Then clone the framework
next to this project:

```sh
git clone https://github.com/riscv/riscv-arch-test
```

The eventual DUT configuration must provide these files in one configuration
directory:

```text
test_config.yaml       # compiler, Sail, UDB, linker and macro paths
<dut>.yaml             # UDB architectural configuration
rvmodel_macros.h       # RVMODEL_HALT_PASS / RVMODEL_HALT_FAIL
link.ld                # ACT linker layout, ENTRY=rvtest_entry_point
sail.json
rvtest_config.h
rvtest_config.svh
```

The first configuration should advertise only `I` (not `M`, `A`, `C`, or
privileged extensions) and set the actual XLEN and memory behavior. Run ELF
generation from the ACT repository with:

```sh
CONFIG_FILES=/absolute/path/to/this/compliance/test_config.yaml \
  make -C compliance/riscv-arch-test -j2
```

Every generated ELF must then be loaded by the DUT runner, executed to its
`tohost` result, and reported as pass/fail. Do not claim certification from a
partial run or from the existing hand-written smoke test.

Once a DUT configuration has produced an ELF, the local Verilator bridge can
load that image with:

```sh
make act-run ACT_ELF=/absolute/path/to/test.elf TOHOST=0x80001000
```

To execute every generated self-checking ELF, with its per-test `tohost` and
signature symbols resolved automatically:

```sh
./scripts/run_act_tests.sh
```

The bridge converts the ELF to the DUT's 32-bit Verilog memory image and uses
the `+hex` runtime argument, so rebuilding the simulator is unnecessary for
each test image.

## Required RTL work before ACT execution

The current core must first gain, at minimum:

* all RV32I instructions: `LUI`, `AUIPC`, `JAL`, `JALR`, all six conditional
  branches, byte/halfword/word loads and stores, and their sign/zero extension;
* precise illegal-instruction, instruction-misaligned, load/store-misaligned,
  and access-fault behavior;
* a defined reset/termination environment and an ACT-compatible memory map;
* correct `x0` behavior, JALR bit-0 clearing, branch target alignment, and
  pipeline flush/stall behavior around redirects and loads;
* byte strobes and address-range checking in the memory model.

After each group is implemented, run the corresponding ACT extension subset
and compare failures against the Sail trace. Keep directed tests, randomized
tests, and (preferably) riscv-formal checks alongside ACT; ACTs intentionally
do not cover every operand combination or every microarchitectural hazard.
