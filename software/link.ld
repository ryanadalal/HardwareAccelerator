OUTPUT_ARCH("riscv")
ENTRY(_start)

SECTIONS
{
  . = 0x80000000;
  .text.start : { *(.text.start) }
  .text : { *(.text*) }
  .data : { *(.data*) }
  .bss : { *(.bss*) }

  . = ALIGN(0x1000);
  .tohost : { *(.tohost) }

  /DISCARD/ : { *(.note*) *(.comment) *(.riscv.attributes) }
}
