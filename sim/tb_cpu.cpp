#include "Vcpu.h"
#include "Vcpu___024root.h"
#include "verilated.h"
#if VM_COVERAGE
#include "verilated_cov.h"
#endif

#include <cstdint>
#include <chrono>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <string>

static constexpr uint32_t RAM_BASE = 0x80000000u;

void dump_signature(Vcpu* top, const char* filename, uint32_t start_addr, uint32_t end_addr) {
    std::ofstream sig_file(filename);
    for (uint32_t addr = start_addr; addr < end_addr; addr += 4) {
        // memory.sv is a RAM window based at RAM_BASE, not a flat 32-bit array.
        uint32_t data = top->rootp->cpu__DOT__memory_inst__DOT__mem[(addr - RAM_BASE) >> 2];
        sig_file << std::hex << std::setw(8) << std::setfill('0') << data << "\n";
    }
}

int main(int argc, char **argv) {
    Verilated::commandArgs(argc, argv);
    Vcpu top;
    top.clk = 0;
    top.rst_n = 0;

    uint32_t max_cycles = 1000000;
    bool coverage = false;
    bool perf_requested = false;
    bool trace_trap = false;
    uint32_t tohost_addr = 0x80001000u;
    uint32_t sig_start = 0;
    uint32_t sig_end = 0;
    uint32_t perf_start_addr = 0x8000f008u;
    uint32_t perf_stop_addr = 0x8000f00cu;
    uint32_t iterations = 1;
    uint32_t frequency_mhz = 1;
    const char *sig_file = nullptr;

    auto plusarg = [argc, argv](const char *key, uint32_t &value) {
        const std::string prefix(key);
        for (int i = 1; i < argc; ++i) {
            const std::string arg(argv[i]);
            if (arg.rfind(prefix, 0) == 0) {
                value = static_cast<uint32_t>(std::stoul(arg.substr(prefix.size()), nullptr, 0));
                return;
            }
        }
    };
    plusarg("+max-cycles=", max_cycles);
    plusarg("+tohost=", tohost_addr);
    plusarg("+sig-start=", sig_start);
    plusarg("+sig-end=", sig_end);
    plusarg("+perf-start=", perf_start_addr);
    plusarg("+perf-stop=", perf_stop_addr);
    plusarg("+iterations=", iterations);
    plusarg("+freq-mhz=", frequency_mhz);
    for (int i = 1; i < argc; ++i) {
        if (std::string(argv[i]) == "+coverage") coverage = true;
        if (std::string(argv[i]).rfind("+perf-start=", 0) == 0 ||
            std::string(argv[i]).rfind("+perf-stop=", 0) == 0) perf_requested = true;
        if (std::string(argv[i]) == "+trace-trap") trace_trap = true;
    }
    const char *s = Verilated::commandArgsPlusMatch("+signature=");
    if (s && *s) sig_file = s;

    for (int cycle = 0; cycle < 5; ++cycle) {
        top.clk = !top.clk; top.eval();
        top.clk = !top.clk; top.eval();
    }
    top.rst_n = 1;

    uint32_t result = 0;
    uint32_t tohost_index = (tohost_addr - RAM_BASE) >> 2;
    uint32_t perf_start_index = (perf_start_addr - RAM_BASE) >> 2;
    uint32_t perf_stop_index = (perf_stop_addr - RAM_BASE) >> 2;
    uint32_t cycles = 0;
    uint32_t perf_start_cycle = 0;
    uint32_t perf_stop_cycle = 0;
    uint32_t perf_start_instructions = 0;
    uint32_t perf_stop_instructions = 0;
    bool perf_started = false;
    bool perf_stopped = false;
    std::chrono::steady_clock::time_point perf_wall_start;
    std::chrono::steady_clock::time_point perf_wall_stop;
    for (; cycles < max_cycles && !Verilated::gotFinish(); ++cycles) {
        top.clk = 1; top.eval();
        top.clk = 0; top.eval();
        if (trace_trap && top.rootp->cpu__DOT__trap_taken) {
            std::cerr << "TRAP cycle=" << std::dec << cycles << " pc=0x" << std::hex
                      << top.debug_pc << " inst=0x" << top.debug_inst
                      << " illegal=" << static_cast<unsigned>(top.rootp->cpu__DOT__id_illegal)
                      << " misaligned=0x" << static_cast<unsigned>(top.rootp->cpu__DOT__trap_check)
                      << " instruction_misaligned="
                      << static_cast<unsigned>(top.rootp->cpu__DOT__ex_instruction_misaligned)
                      << " target=0x"
                      << ((top.rootp->cpu__DOT__ex_control[0] >> 4) |
                          ((top.rootp->cpu__DOT__ex_control[1] & 0xfu) << 28))
                      << "\n";
        }
        const uint32_t perf_start_value = top.rootp->cpu__DOT__memory_inst__DOT__mem[perf_start_index];
        const uint32_t perf_stop_value = top.rootp->cpu__DOT__memory_inst__DOT__mem[perf_stop_index];
        if (!perf_started && perf_start_value == 0xc0de0001u) {
            perf_started = true;
            perf_start_cycle = cycles;
            perf_start_instructions = top.debug_instructions;
            perf_wall_start = std::chrono::steady_clock::now();
        }
        if (perf_started && !perf_stopped && perf_stop_value == 0xd00d0001u) {
            perf_stopped = true;
            perf_stop_cycle = cycles;
            perf_stop_instructions = top.debug_instructions;
            perf_wall_stop = std::chrono::steady_clock::now();
        }
        result = top.rootp->cpu__DOT__memory_inst__DOT__mem[tohost_index];
        if (result != 0) break;
    }

    if (sig_file && sig_start < sig_end) dump_signature(&top, sig_file, sig_start, sig_end);

    if (cycles == max_cycles) {
        std::cerr << "TIMEOUT after " << max_cycles << " cycles at pc=0x"
                  << std::hex << top.debug_pc << " inst=0x" << top.debug_inst << "\n";
        return 2;
    }
    if (result == 1) {
#if VM_COVERAGE
        if (coverage) VerilatedCov::write("coverage.dat");
#endif
        std::cout << "RVCP-SUMMARY: TEST PASSED\n";
        std::cout << "RVCP-PERF: bp_predictions=" << std::dec << top.debug_bp_predictions
                  << " bp_hits=" << top.debug_bp_hits
                  << " bp_mispredicts=" << top.debug_bp_mispredicts
                  << " load_use_stalls=" << top.debug_load_use_stalls << "\n";
        if (!perf_requested) return 0;
        if (perf_started && perf_stopped) {
            const uint64_t benchmark_cycles = perf_stop_cycle - perf_start_cycle;
            const uint64_t benchmark_instructions = perf_stop_instructions - perf_start_instructions;
            const double seconds = std::chrono::duration<double>(perf_wall_stop - perf_wall_start).count();
            const double cycles_per_iteration = static_cast<double>(benchmark_cycles) / iterations;
            const double instructions_per_iteration = static_cast<double>(benchmark_instructions) / iterations;
            const double cpi = benchmark_instructions == 0 ? 0.0 : static_cast<double>(benchmark_cycles) / benchmark_instructions;
            const double clock_seconds = frequency_mhz == 0 ? 0.0 :
                static_cast<double>(benchmark_cycles) / (frequency_mhz * 1000000.0);
            const double iterations_per_second = clock_seconds == 0.0 ? 0.0 : iterations / clock_seconds;
            const double coremark_per_mhz = benchmark_cycles == 0 ? 0.0 :
                iterations * 1000000.0 / benchmark_cycles;
            std::cout << std::fixed << std::setprecision(3)
                      << "COREMARK-PERF: iterations=" << iterations
                      << " cycles=" << benchmark_cycles
                      << " cycles_per_iteration=" << cycles_per_iteration
                      << " instructions=" << benchmark_instructions
                      << " instructions_per_iteration=" << instructions_per_iteration
                      << " CPI=" << cpi
                      << " clock_seconds=" << clock_seconds
                      << " iterations_per_second=" << iterations_per_second
                      << " coremark_per_mhz=" << coremark_per_mhz
                      << " host_wall_seconds=" << seconds
                      << " host_iterations_per_second="
                      << (seconds == 0.0 ? 0.0 : iterations / seconds) << "\n";
        } else {
            std::cerr << "COREMARK-PERF: timing markers were not observed\n";
            return 1;
        }
        return 0;
    }
    std::cerr << "RVCP-SUMMARY: TEST FAILED (tohost=0x" << std::hex << result
              << ") at pc=0x" << top.debug_pc << " inst=0x" << top.debug_inst << "\n";
    return 1;
}
