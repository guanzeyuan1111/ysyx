ENTRY(_fsbl_start)

MEMORY {
  flash (rx) : ORIGIN = 0x30000000, LENGTH = 16M
  sram (rwx) : ORIGIN = 0x0f000000, LENGTH = 8K
  ssbl (rx)  : ORIGIN = ORIGIN(sram), LENGTH = 1K
  sdram (rwx): ORIGIN = 0xa0000000, LENGTH = 32M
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
  _boot_copy_start = ORIGIN(sdram);

  /* Mirror each RAM section's offset in the Flash image. */
  .text : AT(_boot_copy_lma) {
    *(.text*)
  } > sdram
  etext = .;
  _etext = .;

  .rodata : AT(_boot_copy_lma + (ADDR(.rodata) - _boot_copy_start)) {
    *(.rodata*)
    *(.srodata*)
    . = ALIGN(4);
  } > sdram

  .data : AT(_boot_copy_lma + (ADDR(.data) - _boot_copy_start)) {
    *(.data*)
    *(.sdata*)

    /* SSBL copies the RT-Thread tables and AM app data with .data. */
    . = ALIGN(8);
    /* FinSH command and variable tables. */
    __fsymtab_start = .;
    KEEP(*(FSymTab))
    __fsymtab_end = .;
    . = ALIGN(8);
    __vsymtab_start = .;
    KEEP(*(VSymTab))
    __vsymtab_end = .;
    . = ALIGN(8);

    /* Ordered component initializers. */
    __rt_init_start = .;
    KEEP(*(SORT(.rti_fn*)))
    __rt_init_end = .;
    . = ALIGN(8);

    __rt_utest_tc_tab_start = .;
    KEEP(*(UtestTcTab))
    __rt_utest_tc_tab_end = .;

    . = ALIGN(8);
    __am_apps_data_start = .;
    *(__am_apps.data*)
    *(__am_apps.sdata*)
    __am_apps_data_end = .;
    . = ALIGN(8);
  } > sdram
  edata = .;
  _boot_copy_end = .;

  .bss (NOLOAD) : {
    _bss_start = .;
    *(.bss*)
    *(.sbss*)
    *(.scommon)
    *(COMMON)

    /* SSBL also clears the AM app BSS. */
    . = ALIGN(8);
    __am_apps_bss_start = .;
    *(__am_apps.bss*)
    *(__am_apps.sbss*)
    *(__am_apps.scommon*)
    __am_apps_bss_end = .;
    . = ALIGN(8);
  } > sdram
  _bss_end = .;

  _stack_pointer = ORIGIN(sram) + LENGTH(sram);
  _heap_start = ALIGN(_bss_end, 16);
  _heap_end = ORIGIN(sdram) + LENGTH(sdram);
  ASSERT(_fsbl_start == ORIGIN(flash), "Boot entry must be at the reset address")
  ASSERT(_start == _ssbl_start, "Loader entry must be at the start of its section")
  ASSERT(ADDR(.text) == _boot_copy_start, "RT-Thread payload must start at the SDRAM base")
  ASSERT(_heap_start <= _heap_end, "SDRAM image overflow")
  ASSERT(_boot_copy_lma + (_boot_copy_end - _boot_copy_start) <= ORIGIN(flash) + LENGTH(flash), "Flash image overflow")

  end = .;
  _end = .;
}
