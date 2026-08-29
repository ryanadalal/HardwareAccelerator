#!/usr/bin/env bash
set -u

elf_root=${1:-compliance/riscv-arch-test/work/accelerator-rv32i/elfs}
sim=${SIM:-./obj_cpu_dir/Vcpu}
nm=${NM:-riscv64-linux-gnu-nm}
objcopy=${OBJCOPY:-riscv64-linux-gnu-objcopy}
max_cycles=${MAX_CYCLES:-10000000}
tmp_dir=$(mktemp -d /tmp/accelerator-act.XXXXXX)
trap 'rm -rf "$tmp_dir"' EXIT

test -x "$sim" || { echo "missing simulator: $sim (run make sim)" >&2; exit 2; }
mapfile -t elfs < <(find "$elf_root" -type f -name '*.elf' | sort)
test "${#elfs[@]}" -gt 0 || { echo "no ACT ELFs found under $elf_root" >&2; exit 2; }

passed=0
failed=0
for elf in "${elfs[@]}"; do
  name=${elf##*/}
  hex="$tmp_dir/$name.hex"
  symbols=$($nm "$elf")
  tohost=$(awk '$3 == "tohost" {print "0x" $1}' <<<"$symbols")
  sig_start=$(awk '$3 == "begin_signature" {print "0x" $1}' <<<"$symbols")
  sig_end=$(awk '$3 == "end_signature" {print "0x" $1}' <<<"$symbols")
  if [[ -z "$tohost" || -z "$sig_start" || -z "$sig_end" ]]; then
    echo "MISSING SYMBOL: $elf" >&2
    failed=$((failed + 1))
    continue
  fi
  "$objcopy" -O verilog --verilog-data-width=4 --change-addresses -0x80000000 "$elf" "$hex"
  if "$sim" +hex="$hex" +max-cycles="$max_cycles" +tohost="$tohost" \
      +signature="$tmp_dir/$name.sig" +sig-start="$sig_start" +sig-end="$sig_end" \
      >"$tmp_dir/$name.log" 2>&1; then
    passed=$((passed + 1))
    echo "PASS $elf"
  else
    failed=$((failed + 1))
    echo "FAIL $elf"
    sed -n '1,12p' "$tmp_dir/$name.log"
  fi
done

echo "ACT SUMMARY: $passed passed, $failed failed"
test "$failed" -eq 0
