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
    bool compare = false;
    bool coverage = false;
    for (int i = 1; i < argc; ++i) {
        std::string a(argv[i]);
        if (a.rfind("+max-cycles=", 0) == 0) max_cycles = std::stoul(a.substr(12), nullptr, 0);
        else if (a.rfind("+tohost=", 0) == 0) tohost_addr = std::stoul(a.substr(8), nullptr, 0);
        else if (a == "+compare") compare = true;
        else if (a == "+coverage") coverage = true;
    }
    for (int i = 0; i < 5; ++i) { top.clk = 1; top.eval(); top.clk = 0; top.eval(); }
    top.rst = 0;
    uint32_t result = 0, index = (tohost_addr - RAM_BASE) >> 2;
    uint32_t cpu_start = 0, cpu_end = 0, accel_start = 0, accel_end = 0;
    uint32_t cycles = 0;
    std::chrono::steady_clock::time_point cpu_wall_start, cpu_wall_end;
    std::chrono::steady_clock::time_point accel_wall_start, accel_wall_end;
    for (; cycles < max_cycles && !Verilated::gotFinish(); ++cycles) {
        top.clk = 1; top.eval(); top.clk = 0; top.eval();
        result = top.rootp->soc__DOT__ram_inst__DOT__mem[index];
        const auto &mem = top.rootp->soc__DOT__ram_inst__DOT__mem;
        if (!cpu_start && mem[3072] == 1) { cpu_start = cycles; cpu_wall_start = std::chrono::steady_clock::now(); }
        if (!cpu_end && mem[3073] == 1) { cpu_end = cycles; cpu_wall_end = std::chrono::steady_clock::now(); }
        if (!accel_start && mem[3074] == 1) { accel_start = cycles; accel_wall_start = std::chrono::steady_clock::now(); }
        if (accel_start && !accel_end && mem[3075] == 1)
            { accel_end = cycles; accel_wall_end = std::chrono::steady_clock::now(); }
        if (result != 0) break;
    }
    if (cycles == max_cycles) {
        std::cerr << "SOC SUMMARY: TIMEOUT pc=0x" << std::hex
                  << top.rootp->soc__DOT__cpu_inst__DOT__if_pc << "\n";
        return 2;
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
    if (result == 1) { std::cout << "SOC SUMMARY: TEST PASSED\n"; return 0; }
    return 1;
}
