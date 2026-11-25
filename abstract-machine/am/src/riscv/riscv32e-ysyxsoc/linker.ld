ENTRY(_start)

MEMORY {
  mrom (rx)  : ORIGIN = 0x20000000, LENGTH = 4K
  sram (rwx) : ORIGIN = 0x0f000000, LENGTH = 8K
}

SECTIONS {
  /* MROM: entry + code + read-only data */
  .text : {
    *(entry)
    *(.text*)
  } > mrom
  etext = .;
  _etext = .;

  .rodata : {
    *(.rodata*)
    *(.srodata*)
  } > mrom

  /* load address of .data, located in MROM right after .rodata */
  _data_lma = .;

  /* SRAM: writable data */
  .data : AT(_data_lma) {
    _data_vma = .;
    *(.data*)
    *(.sdata*)
  } > sram
  edata = .;
  _data = .;
  _data_end = .;

  .bss : {
    _bss_start = .;
    *(.bss*)
    *(.sbss*)
    *(.scommon)
  } > sram
  _bss_end = .;

  ASSERT(_data_lma + SIZEOF(.data) <= 0x20001000, "MROM overflow (4K)")
  ASSERT(_bss_end <= 0x0f001000, "SRAM overflow: data/bss too large")

  /* heap grows up from the end of .bss */
  _heap_start = ALIGN(16);
  _heap_end = 0x0f001000;
  /* stack grows down from the top of SRAM */
  _stack_pointer = 0x0f002000;

  end = .;
  _end = .;
}
