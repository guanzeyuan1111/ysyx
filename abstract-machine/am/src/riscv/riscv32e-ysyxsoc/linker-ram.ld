ENTRY(_start)

MEMORY {
  flash (rx) : ORIGIN = 0x30000000, LENGTH = 16M
  sram (rwx) : ORIGIN = 0x0f000000, LENGTH = 8K
  ssbl (rx)  : ORIGIN = (DEFINED(__run_in_psram) || DEFINED(__run_in_sdram)) ? ORIGIN(sram) : ORIGIN(flash),
               LENGTH = (DEFINED(__run_in_psram) || DEFINED(__run_in_sdram)) ? 1K : LENGTH(flash)
  ram (rwx) : ORIGIN = DEFINED(__run_in_sdram) ? 0xa0000000 : (DEFINED(__run_in_psram) ? 0x80000000 : ORIGIN(sram)),
              LENGTH = DEFINED(__run_in_sdram) ? 128M : (DEFINED(__run_in_psram) ? 4M : LENGTH(sram) - 4K)
}

SECTIONS {
  .boot : {
    KEEP(*(.fsbl))
    . = ALIGN(16);
  } > flash

  _ssbl_lma = ORIGIN(flash) + SIZEOF(.boot);
  .ssbl : AT(_ssbl_lma) {
    _ssbl_start = .;
    KEEP(*(entry))
    . = ALIGN(16);
    _ssbl_end = .;
  } > ssbl

  _boot_copy_lma = _ssbl_lma + SIZEOF(.ssbl);
  _boot_copy_start = ORIGIN(ram);

  /* Mirror each RAM section's offset in the Flash image. */
  .text : AT(_boot_copy_lma) {
    *(.text*)
  } > ram
  etext = .;
  _etext = .;

  .rodata : AT(_boot_copy_lma + (ADDR(.rodata) - _boot_copy_start)) {
    *(.rodata*)
    *(.srodata*)
    . = ALIGN(4);
  } > ram

  .data : AT(_boot_copy_lma + (ADDR(.data) - _boot_copy_start)) {
    *(.data*)
    *(.sdata*)
    . = ALIGN(4);
  } > ram
  edata = .;
  _boot_copy_end = .;

  .bss (NOLOAD) : {
    _bss_start = .;
    *(.bss*)
    *(.sbss*)
    *(.scommon)
    *(COMMON)
    . = ALIGN(4);
  } > ram
  _bss_end = .;

  _stack_pointer = ORIGIN(sram) + LENGTH(sram);
  _heap_start = ALIGN(_bss_end, 16);
  _heap_end = ORIGIN(ram) + LENGTH(ram);
  ASSERT((ADDR(.ssbl) == ORIGIN(sram) ? _fsbl_start : _start) == ORIGIN(flash), "Boot entry must be at the reset address")
  ASSERT(_start == _ssbl_start, "Loader entry must be at the start of its section")
  ASSERT(ADDR(.text) == _boot_copy_start, "RAM payload must start at the RAM base")
  ASSERT(_heap_start <= _heap_end, "RAM image overflow")
  ASSERT(_boot_copy_lma + (_boot_copy_end - _boot_copy_start) <= ORIGIN(flash) + LENGTH(flash), "Flash image overflow")

  end = .;
  _end = .;
}
