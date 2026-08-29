#include "Vsoc.h"
#include "Vsoc___024root.h"
#include "verilated.h"
#if VM_COVERAGE
#include "verilated_cov.h"
#endif
#include <cstdint>
#include <chrono>
#include <iostream>
#include <string>

static constexpr uint32_t RAM_BASE = 0x80000000u;

int main(int argc, char **argv) {
    Verilated::commandArgs(argc, argv);
    Vsoc top;
    top.clk = 0; top.rst = 1;
    uint32_t max_cycles = 1000000, tohost_addr = 0x80001000u;
    uint32_t perf_start_addr = 0x8000f008u, perf_stop_addr = 0x8000f00cu;
    uint32_t iterations = 1, frequency_mhz = 1;
    bool compare = false;
    bool coremark_soc = false;
    bool coverage = false;
    bool perf_requested = false;
    for (int i = 1; i < argc; ++i) {
        std::string a(argv[i]);
        if (a.rfind("+max-cycles=", 0) == 0) max_cycles = std::stoul(a.substr(12), nullptr, 0);
        else if (a.rfind("+tohost=", 0) == 0) tohost_addr = std::stoul(a.substr(8), nullptr, 0);
        else if (a.rfind("+perf-start=", 0) == 0) { perf_start_addr = std::stoul(a.substr(12), nullptr, 0); perf_requested = true; }
        else if (a.rfind("+perf-stop=", 0) == 0) { perf_stop_addr = std::stoul(a.substr(11), nullptr, 0); perf_requested = true; }
        else if (a.rfind("+iterations=", 0) == 0) iterations = std::stoul(a.substr(12), nullptr, 0);
        else if (a.rfind("+freq-mhz=", 0) == 0) frequency_mhz = std::stoul(a.substr(10), nullptr, 0);
        else if (a == "+compare") compare = true;
        else if (a == "+coremark-soc") coremark_soc = true;
        else if (a == "+coverage") coverage = true;
    }
    for (int i = 0; i < 5; ++i) { top.clk = 1; top.eval(); top.clk = 0; top.eval(); }
    top.rst = 0;
    uint32_t result = 0, index = (tohost_addr - RAM_BASE) >> 2;
    uint32_t perf_start_index = (perf_start_addr - RAM_BASE) >> 2;
    uint32_t perf_stop_index = (perf_stop_addr - RAM_BASE) >> 2;
    uint32_t cpu_start = 0, cpu_end = 0, accel_start = 0, accel_end = 0;
    uint32_t cpu_start_instructions = 0, cpu_end_instructions = 0;
    uint32_t cycles = 0;
    uint32_t perf_start_cycle = 0, perf_stop_cycle = 0;
    uint32_t perf_start_instructions = 0, perf_stop_instructions = 0;
    bool perf_started = false, perf_stopped = false;
    std::chrono::steady_clock::time_point cpu_wall_start, cpu_wall_end;
    std::chrono::steady_clock::time_point accel_wall_start, accel_wall_end;
    std::chrono::steady_clock::time_point perf_wall_start, perf_wall_stop;
    for (; cycles < max_cycles && !Verilated::gotFinish(); ++cycles) {
        top.clk = 1; top.eval(); top.clk = 0; top.eval();
        result = top.rootp->soc__DOT__ram_inst__DOT__mem[index];
        const auto &mem = top.rootp->soc__DOT__ram_inst__DOT__mem;
        if (!perf_started && mem[perf_start_index] == 0xc0de0001u) {
            perf_started = true;
            perf_start_cycle = cycles;
            perf_start_instructions = top.rootp->soc__DOT__cpu_inst__DOT__debug_instructions;
            perf_wall_start = std::chrono::steady_clock::now();
        }
        if (perf_started && !perf_stopped && mem[perf_stop_index] == 0xd00d0001u) {
            perf_stopped = true;
            perf_stop_cycle = cycles;
            perf_stop_instructions = top.rootp->soc__DOT__cpu_inst__DOT__debug_instructions;
            perf_wall_stop = std::chrono::steady_clock::now();
        }
        if (!cpu_start && mem[3072] == 1) { cpu_start = cycles; cpu_start_instructions = top.rootp->soc__DOT__cpu_inst__DOT__debug_instructions; cpu_wall_start = std::chrono::steady_clock::now(); }
        if (!cpu_end && mem[3073] == 1) { cpu_end = cycles; cpu_end_instructions = top.rootp->soc__DOT__cpu_inst__DOT__debug_instructions; cpu_wall_end = std::chrono::steady_clock::now(); }
        if (!accel_start && mem[3074] == 1) { accel_start = cycles; accel_wall_start = std::chrono::steady_clock::now(); }
        if (accel_start && !accel_end && mem[3075] == 1)
            { accel_end = cycles; accel_wall_end = std::chrono::steady_clock::now(); }
        if (result != 0) break;
    }
    if (cycles == max_cycles) {
        std::cerr << "SOC SUMMARY: TIMEOUT pc=0x" << std::hex
                  << top.rootp->soc__DOT__cpu_inst__DOT__if_pc
                  << " dma_state=" << static_cast<unsigned>(top.rootp->soc__DOT__dma_inst__DOT__state)
                  << " dma_done=" << static_cast<unsigned>(top.rootp->soc__DOT__dma_done)
                  << " dma_src=0x" << top.rootp->soc__DOT__dma_src_addr
                  << " dma_dst=0x" << top.rootp->soc__DOT__dma_dest_addr << "\n";
        return 2;
    }
    if (coremark_soc) {
        if (result != 1) { std::cerr << "SOC COREMARK: FAIL (tohost=0x" << std::hex << result << ")\n"; return 1; }
        if (!(cpu_end > cpu_start && accel_end > accel_start)) {
            std::cerr << "SOC COREMARK: FAIL (CPU/accelerator timing markers were not observed)\n";
            return 1;
        }
        const uint32_t cpu_cycles = cpu_end - cpu_start;
        const uint32_t accel_cycles = accel_end - accel_start;
        const uint32_t instructions = cpu_end_instructions - cpu_start_instructions;
        const auto cpu_ns = std::chrono::duration_cast<std::chrono::nanoseconds>(cpu_wall_end - cpu_wall_start).count();
        const auto accel_ns = std::chrono::duration_cast<std::chrono::nanoseconds>(accel_wall_end - accel_wall_start).count();
        std::cout << "SOC COREMARK: PASS (CoreMark and accelerator result verified)\n";
        std::cout << "SOC COREMARK CPU: cycles=" << cpu_cycles
                  << " instructions=" << instructions
                  << " CPI=" << (instructions ? static_cast<double>(cpu_cycles) / instructions : 0.0)
                  << " wall=" << cpu_ns << "ns\n";
        std::cout << "SOC ACCELERATOR: cycles=" << accel_cycles
                  << " wall=" << accel_ns << "ns\n";
        return 0;
    }
    if (compare) {
        for (int i = 0; i < 16; ++i) for (int j = 0; j < 16; ++j) {
            uint32_t expected = top.rootp->soc__DOT__ram_inst__DOT__mem[2048 + i * 16 + j];
            uint32_t actual = top.rootp->soc__DOT__ram_inst__DOT__mem[4096 + i * 16 + j];
            if (actual != expected) { std::cerr << "COMPARE FAIL at " << i << "," << j << " actual=0x" << std::hex << actual << " expected=0x" << expected << "\n"; return 1; }
        }
        std::cout << "SOC COMPARE: CPU and accelerator results MATCH (256 outputs)\n";
        if (cpu_end > cpu_start && accel_end > accel_start)
            std::cout << "SOC CYCLES: CPU=" << (cpu_end - cpu_start)
                      << " accelerator=" << (accel_end - accel_start)
                      << " speedup=" << static_cast<double>(cpu_end - cpu_start) /
                         static_cast<double>(accel_end - accel_start) << "x\n";
        const auto wall_end = std::chrono::steady_clock::now();
        if (cpu_end > cpu_start && accel_end > accel_start) {
            const auto cpu_ns = std::chrono::duration_cast<std::chrono::nanoseconds>(cpu_wall_end - cpu_wall_start).count();
            const auto accel_ns = std::chrono::duration_cast<std::chrono::nanoseconds>(accel_wall_end - accel_wall_start).count();
            std::cout << "SOC WALL: CPU=" << cpu_ns << "ns accelerator=" << accel_ns
                      << "ns speedup=" << static_cast<double>(cpu_ns) / static_cast<double>(accel_ns) << "x\n";
        }
#if VM_COVERAGE
        if (coverage) VerilatedCov::write("coverage.dat");
#endif
        return 0;
    }
    if (result == 1) {
        std::cout << "SOC SUMMARY: TEST PASSED\n";
        if (perf_requested && perf_started && perf_stopped) {
            const uint64_t benchmark_cycles = perf_stop_cycle - perf_start_cycle;
            const uint64_t benchmark_instructions = perf_stop_instructions - perf_start_instructions;
            const double host_seconds = std::chrono::duration<double>(perf_wall_stop - perf_wall_start).count();
            const double clock_seconds = frequency_mhz == 0 ? 0.0 :
                static_cast<double>(benchmark_cycles) / (frequency_mhz * 1000000.0);
            std::cout << "SOC COREMARK-PERF: iterations=" << iterations
                      << " cycles=" << benchmark_cycles
                      << " instructions=" << benchmark_instructions
                      << " CPI=" << (benchmark_instructions ? static_cast<double>(benchmark_cycles) / benchmark_instructions : 0.0)
                      << " coremark_per_mhz=" << (benchmark_cycles ? iterations * 1000000.0 / benchmark_cycles : 0.0)
                      << " host_wall_seconds=" << host_seconds << "\n";
        }
        return 0;
    }
    return 1;
}
