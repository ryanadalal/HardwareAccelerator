# Design Variables
TOP_MODULE = cpu
RTL_SRCS = rtl/core/cpu.sv
CORE_COMMON_SRCS = rtl/core/common/cpu_types.svh rtl/core/common/memory.sv \
	rtl/core/common/alu.sv rtl/core/common/decoder.sv rtl/core/common/regfile.sv \
	rtl/core/common/control_unit.sv
CORE_FRONTEND_SRCS = rtl/core/frontend/btb.sv
CORE_DECODE_SRCS = rtl/core/decode/decode.sv
CORE_EXECUTE_SRCS = rtl/core/execute/execute.sv
CORE_HAZARD_SRCS = rtl/core/hazards/hazard.sv
CORE_PIPELINE_SRCS = rtl/core/pipeline/pipeline_regs.sv
CORE_CSR_SRCS = rtl/core/csr/csr.sv
CPU_RTL_DEPS = rtl/core/cpu.sv $(CORE_COMMON_SRCS) $(CORE_FRONTEND_SRCS) \
	$(CORE_DECODE_SRCS) $(CORE_EXECUTE_SRCS) $(CORE_HAZARD_SRCS) \
	$(CORE_PIPELINE_SRCS) $(CORE_CSR_SRCS)
CPP_TB     = sim/tb_cpu.cpp
SOC_TOP_MODULE = soc
SOC_RTL_SRCS = rtl/soc.sv
SOC_RTL_DEPS = rtl/soc.sv rtl/dma.sv rtl/mmio.sv $(CPU_RTL_DEPS) \
	rtl/accelerator/accelerator.sv rtl/accelerator/controller.sv \
	rtl/accelerator/array.sv rtl/accelerator/pe.sv
SOC_CPP_TB = sim/tb_soc.cpp
CPU_BUILD_DIR = obj_cpu_dir
SOC_BUILD_DIR = obj_soc_dir
WAVE_FILE  = waveform.vcd

RISCV_PREFIX = riscv64-linux-gnu-
CC           = $(RISCV_PREFIX)gcc
OBJCOPY      = $(RISCV_PREFIX)objcopy
SV2V         ?= sv2v
YOSYS        ?= yosys

AS_SRCS      = software/program.s
SW_ELF       = software/program.elf
HEX_OUT      = software/program.hex
COMPARE_ELF  = software/accelerator_compare.elf
COMPARE_HEX  = software/accelerator_compare.hex
COREMARK_DIR ?= /home/ryandalal/ncs/v3.0.1/modules/benchmark/coremark
COREMARK_OPT ?= -O2
COREMARK_ITERATIONS ?= 1
COREMARK_FREQ_MHZ ?= 1
COREMARK_ELF = software/coremark.elf
COREMARK_HEX = software/coremark.hex
CUSTOM_PROGRAM ?= software/custom_sample.s
CUSTOM_ELF ?= software/custom_program.elf
CUSTOM_HEX ?= software/custom_program.hex
CUSTOM_SOC_PROGRAM ?= software/custom_accelerator_sample.s
CUSTOM_SOC_ELF ?= software/custom_accelerator_sample.elf
CUSTOM_SOC_HEX ?= software/custom_accelerator_sample.hex
MAX_CYCLES ?= 1000000
TOHOST ?= 0x80001000
COREMARK_SRCS = $(COREMARK_DIR)/core_list_join.c \
	$(COREMARK_DIR)/core_main.c \
	$(COREMARK_DIR)/core_matrix.c \
	$(COREMARK_DIR)/core_state.c \
	$(COREMARK_DIR)/core_util.c
COREMARK_SUPPORT_SRCS = software/rv32i_arith.c

# Verilator Flags. --public-flat-rw makes the simulation memory observable by
# the testbench, which is required for architectural signatures.
VERILATOR       = verilator
VERILATOR_FLAGS = -Wall -Wno-fatal -sv -Irtl/core --trace --public-flat-rw --cc $(RTL_SRCS) --exe $(CPP_TB) --top-module $(TOP_MODULE) --Mdir $(CPU_BUILD_DIR)

.PHONY: all sim soc-sim soc-build compare-program compare-sim coremark-soc golden-cpu golden-soc synth-xilinx coverage-soc coverage-cpu csr-test test-act run_hex run-custom run-custom-soc act-run waves clean
all: $(HEX_OUT)

$(HEX_OUT): $(AS_SRCS) software/link.ld
	$(CC) -nostdlib -mabi=ilp32 -march=rv32i -T software/link.ld -o $(SW_ELF) $(AS_SRCS)
	$(OBJCOPY) -O verilog --verilog-data-width=4 --change-addresses -0x80000000 $(SW_ELF) $(HEX_OUT)

$(CPU_BUILD_DIR)/Vcpu: $(CPU_RTL_DEPS) $(CPP_TB)
	$(VERILATOR) $(VERILATOR_FLAGS) --build -j 2

$(SOC_BUILD_DIR)/Vsoc: $(SOC_RTL_DEPS) $(SOC_CPP_TB)
	$(VERILATOR) -Wall -Wno-fatal -sv -Irtl -Irtl/core --trace --public-flat-rw --cc rtl/dma.sv $(SOC_RTL_SRCS) \
		--exe $(SOC_CPP_TB) --top-module $(SOC_TOP_MODULE) --Mdir $(SOC_BUILD_DIR) --build -j 2

soc-build: $(SOC_BUILD_DIR)/Vsoc

sim: $(CPU_BUILD_DIR)/Vcpu $(HEX_OUT)
	./$(CPU_BUILD_DIR)/Vcpu +hex=$(HEX_OUT) +max-cycles=1000000 +tohost=0x80001000

soc-sim: $(SOC_BUILD_DIR)/Vsoc $(HEX_OUT)
	./$(SOC_BUILD_DIR)/Vsoc +hex=$(HEX_OUT) +max-cycles=1000000 +tohost=0x80001000

$(COMPARE_HEX): software/accelerator_compare.s software/link.ld
	$(CC) -nostdlib -mabi=ilp32 -march=rv32i -T software/link.ld -o $(COMPARE_ELF) software/accelerator_compare.s
	$(OBJCOPY) -O verilog --verilog-data-width=4 --change-addresses -0x80000000 $(COMPARE_ELF) $(COMPARE_HEX)

compare-program: $(COMPARE_HEX)

compare-sim: $(SOC_BUILD_DIR)/Vsoc $(COMPARE_HEX)
	./$(SOC_BUILD_DIR)/Vsoc +hex=$(COMPARE_HEX) +max-cycles=10000000 +tohost=0x80001000 +compare

$(COREMARK_ELF): $(COREMARK_SRCS) $(COREMARK_SUPPORT_SRCS) software/coremark_portme.c software/coremark_start.s software/link.ld
	@test -f "$(COREMARK_DIR)/coremark.h" || (echo "CoreMark sources not found; set COREMARK_DIR=/path/to/coremark"; exit 2)
	$(CC) -march=rv32i -mabi=ilp32 -mno-relax $(COREMARK_OPT) -ffreestanding -fno-builtin -nostdlib \
		-Isoftware -I$(COREMARK_DIR) -DTOTAL_DATA_SIZE=2000 -DCOREMARK_ITERATIONS=$(COREMARK_ITERATIONS) \
		-T software/link.ld -Wl,--no-relax -o $@ $(COREMARK_SRCS) software/coremark_portme.c \
		$(COREMARK_SUPPORT_SRCS) software/coremark_start.s

$(COREMARK_HEX): $(COREMARK_ELF)
	$(OBJCOPY) -O verilog --verilog-data-width=4 --change-addresses -0x80000000 $(COREMARK_ELF) $(COREMARK_HEX)

golden-cpu: $(CPU_BUILD_DIR)/Vcpu $(COREMARK_ELF) $(COREMARK_HEX)
	@log_file=$$(mktemp /tmp/rv32i-coremark.XXXXXX); \
	if ! spike --isa=rv32i --instructions=50000000 -l $(COREMARK_ELF) >$$log_file 2>&1; then cat $$log_file; rm -f $$log_file; exit 1; fi; \
	rm -f $$log_file; \
	./$(CPU_BUILD_DIR)/Vcpu +hex=$(COREMARK_HEX) +max-cycles=250000000 +tohost=0x8000f000 \
		+perf-start=0x8000f008 +perf-stop=0x8000f00c +iterations=$(COREMARK_ITERATIONS) \
		+freq-mhz=$(COREMARK_FREQ_MHZ) || exit $$?; \
	echo "COREMARK GOLDEN: PASS (Spike tohost=1, RTL tohost=1)"

golden-soc: $(SOC_BUILD_DIR)/Vsoc $(COREMARK_ELF) $(COREMARK_HEX)
	@log_file=$$(mktemp /tmp/rv32i-coremark.XXXXXX); \
	if ! spike --isa=rv32i --instructions=50000000 -l $(COREMARK_ELF) >$$log_file 2>&1; then cat $$log_file; rm -f $$log_file; exit 1; fi; \
	rm -f $$log_file; \
	./$(SOC_BUILD_DIR)/Vsoc +hex=$(COREMARK_HEX) +max-cycles=5000000 +tohost=0x8000f000 \
		+perf-start=0x8000f008 +perf-stop=0x8000f00c +iterations=$(COREMARK_ITERATIONS) \
		+freq-mhz=$(COREMARK_FREQ_MHZ) || exit $$?; \
	echo "COREMARK SOC GOLDEN: PASS (Spike tohost=1, SoC RTL tohost=1)"

coremark-soc: $(SOC_BUILD_DIR)/Vsoc $(COREMARK_HEX) $(COMPARE_HEX)
	$(MAKE) golden-soc
	$(MAKE) compare-sim

synth-xilinx:
	mkdir -p reports/sv2v
	$(SV2V) -D YOSYS -I rtl -I rtl/core --top cpu rtl/core/cpu.sv > reports/sv2v/cpu.v
	$(SV2V) -D YOSYS -I rtl -I rtl/core --top soc_synth_top rtl/dma.sv rtl/soc_synth.sv > reports/sv2v/soc.v
	$(YOSYS) -s synth.xilinx.ys

coverage-soc: $(COMPARE_HEX)
	$(VERILATOR) -Wall -Wno-fatal -sv -Irtl -Irtl/core --timing --coverage --coverage-line --coverage-toggle --coverage-expr --trace-coverage --public-flat-rw --Mdir obj_cov_soc --cc rtl/dma.sv rtl/soc.sv --exe sim/tb_soc.cpp --top-module soc --build -j 2
	./obj_cov_soc/Vsoc +hex=$(COMPARE_HEX) +max-cycles=10000000 +tohost=0x80001000 +compare +coverage
	verilator_coverage --annotate coverage_annotated coverage.dat

coverage-cpu: $(HEX_OUT)
	$(VERILATOR) -Wall -Wno-fatal -sv -Irtl/core --timing --coverage --coverage-line --coverage-toggle --coverage-expr --trace-coverage --public-flat-rw --Mdir obj_cov_cpu --cc $(RTL_SRCS) --exe sim/tb_cpu.cpp --top-module cpu --build -j 2
	./obj_cov_cpu/Vcpu +hex=$(HEX_OUT) +max-cycles=1000000 +tohost=0x80001000 +coverage
	verilator_coverage --annotate coverage_annotated_cpu coverage.dat

test-act: $(CPU_BUILD_DIR)/Vcpu
	./scripts/run_act_tests.sh

csr-test: $(CPU_BUILD_DIR)/Vcpu software/csr_test.hex
	./$(CPU_BUILD_DIR)/Vcpu +hex=software/csr_test.hex +max-cycles=100000 +tohost=0x80001000

software/csr_test.hex: software/csr_test.s software/link.ld
	$(CC) -nostdlib -mabi=ilp32 -march=rv32i_zicsr -T software/link.ld -o software/csr_test.elf software/csr_test.s
	$(OBJCOPY) -O verilog --verilog-data-width=4 --change-addresses -0x80000000 software/csr_test.elf software/csr_test.hex

# Run the currently configured image with an optional tohost address:
#   make run_hex TOHOST=0x80001000
run_hex: $(CPU_BUILD_DIR)/Vcpu
	./$(CPU_BUILD_DIR)/Vcpu +max-cycles=10000000 +tohost=$(TOHOST)

run-custom: $(CPU_BUILD_DIR)/Vcpu
	@test -f "$(CUSTOM_PROGRAM)" || (echo "custom program not found: $(CUSTOM_PROGRAM)"; exit 2)
	$(CC) -nostdlib -mabi=ilp32 -march=rv32i -T software/link.ld -o $(CUSTOM_ELF) $(CUSTOM_PROGRAM)
	$(OBJCOPY) -O verilog --verilog-data-width=4 --change-addresses -0x80000000 $(CUSTOM_ELF) $(CUSTOM_HEX)
	./$(CPU_BUILD_DIR)/Vcpu +hex=$(CUSTOM_HEX) +max-cycles=$(MAX_CYCLES) +tohost=$(TOHOST)

run-custom-soc: $(SOC_BUILD_DIR)/Vsoc
	@test -f "$(CUSTOM_SOC_PROGRAM)" || (echo "custom SoC program not found: $(CUSTOM_SOC_PROGRAM)"; exit 2)
	$(CC) -nostdlib -mabi=ilp32 -march=rv32i -T software/link.ld -o $(CUSTOM_SOC_ELF) $(CUSTOM_SOC_PROGRAM)
	$(OBJCOPY) -O verilog --verilog-data-width=4 --change-addresses -0x80000000 $(CUSTOM_SOC_ELF) $(CUSTOM_SOC_HEX)
	./$(SOC_BUILD_DIR)/Vsoc +hex=$(CUSTOM_SOC_HEX) +max-cycles=$(MAX_CYCLES) +tohost=$(TOHOST)

# Convert and run one ACT-generated ELF. ACT_ELF must use the same 0x80000000
# RAM origin as this DUT. Optional signature arguments are passed through.
ACT_ELF ?=
ACT_HEX ?= /tmp/accelerator-act.hex
act-run: $(CPU_BUILD_DIR)/Vcpu
	@test -n "$(ACT_ELF)" || (echo "set ACT_ELF=/path/to/test.elf"; exit 2)
	$(OBJCOPY) -O verilog --verilog-data-width=4 --change-addresses -0x80000000 $(ACT_ELF) $(ACT_HEX)
	./$(CPU_BUILD_DIR)/Vcpu +hex=$(ACT_HEX) +max-cycles=10000000 +tohost=$(TOHOST) $(SIM_ARGS)

clean:
	rm -rf $(CPU_BUILD_DIR) $(SOC_BUILD_DIR) obj_dir obj_cov_soc obj_cov_cpu coverage.dat coverage_annotated coverage_annotated_cpu \
		$(SW_ELF) $(HEX_OUT) $(COMPARE_ELF) $(COMPARE_HEX) $(COREMARK_ELF) $(COREMARK_HEX) \
		software/csr_test.elf software/csr_test.hex $(CUSTOM_ELF) $(CUSTOM_HEX) \
		$(CUSTOM_SOC_ELF) $(CUSTOM_SOC_HEX)
