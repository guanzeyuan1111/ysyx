ENTRY(_start)

MEMORY {
  flash (rx) : ORIGIN = 0x30000000, LENGTH = 16M
  sram (rwx) : ORIGIN = 0x0f000000, LENGTH = 8K
  psram (rw) : ORIGIN = 0x80000000, LENGTH = 4M
}

SECTIONS {
  /* Flash: entry, code, read-only data and initial writable data. */
  .text : {
    *(entry)
    *(.text*)
  } > flash
  etext = .;
  _etext = .;

  .rodata : {
    *(.rodata*)
    *(.srodata*)
  } > flash

  /* _start copies whole words from the boot image into PSRAM. */
  _data_lma = ALIGN(., 4);

  /* PSRAM: writable data and heap */
  .data : AT(_data_lma) {
    _data_vma = .;
    *(.data*)
    *(.sdata*)
    . = ALIGN(4);
  } > psram
  edata = .;
  _data = .;
  _data_end = .;
  _boot_copy_lma = _data_lma;
  _boot_copy_start = _data_vma;
  _boot_copy_end = _data_end;

  .bss : {
    _bss_start = .;
    *(.bss*)
    *(.sbss*)
    *(.scommon)
    . = ALIGN(4);
  } > psram
  _bss_end = .;

  ASSERT(_start == ORIGIN(flash), "_start must be at the reset address")
  ASSERT(_data_lma + SIZEOF(.data) <= ORIGIN(flash) + LENGTH(flash), "Flash image overflow")

  /* heap grows up from the end of .bss */
  _heap_start = ALIGN(_bss_end, 16);
  _heap_end = ORIGIN(psram) + LENGTH(psram);
  ASSERT(_heap_start < _heap_end, "PSRAM overflow: no space for heap")
  /* stack grows down from the top of SRAM */
  _stack_pointer = ORIGIN(sram) + LENGTH(sram);

  end = .;
  _end = .;
}
