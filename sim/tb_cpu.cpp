#include "Vcpu.h"
#include "Vcpu___024root.h"
#include "verilated.h"
#if VM_COVERAGE
#include "verilated_cov.h"
#endif

#include <cstdint>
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
    uint32_t tohost_addr = 0x80001000u;
    uint32_t sig_start = 0;
    uint32_t sig_end = 0;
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
    for (int i = 1; i < argc; ++i) if (std::string(argv[i]) == "+coverage") coverage = true;
    const char *s = Verilated::commandArgsPlusMatch("+signature=");
    if (s && *s) sig_file = s;

    for (int cycle = 0; cycle < 5; ++cycle) {
        top.clk = !top.clk; top.eval();
        top.clk = !top.clk; top.eval();
    }
    top.rst_n = 1;

    uint32_t result = 0;
    uint32_t tohost_index = (tohost_addr - RAM_BASE) >> 2;
    uint32_t cycles = 0;
    for (; cycles < max_cycles && !Verilated::gotFinish(); ++cycles) {
        top.clk = 1; top.eval();
        top.clk = 0; top.eval();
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
        return 0;
    }
    std::cerr << "RVCP-SUMMARY: TEST FAILED (tohost=0x" << std::hex << result
              << ") at pc=0x" << top.debug_pc << " inst=0x" << top.debug_inst << "\n";
    return 1;
}
