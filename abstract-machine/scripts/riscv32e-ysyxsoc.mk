include $(AM_HOME)/scripts/isa/riscv.mk

COMMON_CFLAGS += -march=rv32e_zicsr_zifencei -mabi=ilp32e  # overwrite
LDFLAGS       += -melf32lriscv                    # overwrite

AM_SRCS := riscv/riscv32e-ysyxsoc/start.S \
           riscv/riscv32e-ysyxsoc/fsbl.S \
           riscv/riscv32e-ysyxsoc/trm.c \
           riscv/riscv32e-ysyxsoc/ioe.c \
           riscv/riscv32e-ysyxsoc/timer.c \
           riscv/riscv32e-ysyxsoc/input.c \
           riscv/riscv32e-ysyxsoc/gpu.c \
           riscv/riscv32e-ysyxsoc/cte.c \
           riscv/riscv32e-ysyxsoc/trap.S \
           platform/dummy/vme.c \
           platform/dummy/mpe.c

AM_SRCS += riscv/riscv32e-ysyxsoc/libgcc/div.S \
           riscv/riscv32e-ysyxsoc/libgcc/muldi3.S \
           riscv/riscv32e-ysyxsoc/libgcc/multi3.c \
           riscv/riscv32e-ysyxsoc/libgcc/ashldi3.c \
           riscv/riscv32e-ysyxsoc/libgcc/unused.c

CFLAGS    += -fdata-sections -ffunction-sections
# Programs under the workbench's am-kernels checkout use the SDRAM boot layout.
ifneq ($(filter $(addsuffix /%,$(realpath $(AM_HOME)/../am-kernels)),$(realpath $(WORK_DIR))),)
YSYXSOC_EXEC ?= sdram
ifneq ($(YSYXSOC_EXEC),sdram)
$(error am-kernels on ysyxSoC requires YSYXSOC_EXEC=sdram)
endif
endif
YSYXSOC_EXEC ?= flash
YSYXSOC_BOOT_ENTRY = _start
ifeq ($(YSYXSOC_EXEC),flash)
YSYXSOC_LDSCRIPT ?= $(AM_HOME)/am/src/riscv/riscv32e-ysyxsoc/linker.ld
else ifneq ($(filter sram psram sdram,$(YSYXSOC_EXEC)),)
ifneq ($(filter psram sdram,$(YSYXSOC_EXEC)),)
LDFLAGS += --defsym=__run_in_$(YSYXSOC_EXEC)=1 -u _fsbl_start
YSYXSOC_BOOT_ENTRY = _fsbl_start
endif
YSYXSOC_LDSCRIPT ?= $(AM_HOME)/am/src/riscv/riscv32e-ysyxsoc/linker-ram.ld
IMAGE_REL := $(IMAGE_REL)-$(YSYXSOC_EXEC)
else
$(error YSYXSOC_EXEC must be flash, sram, psram or sdram)
endif
LDSCRIPTS += $(YSYXSOC_LDSCRIPT)
LDFLAGS   += --gc-sections -e $(YSYXSOC_BOOT_ENTRY)

MAINARGS_MAX_LEN = 64
MAINARGS_PLACEHOLDER = the_insert-arg_rule_in_Makefile_will_insert_mainargs_here
CFLAGS += -DMAINARGS_MAX_LEN=$(MAINARGS_MAX_LEN) -DMAINARGS_PLACEHOLDER=$(MAINARGS_PLACEHOLDER)

NPC_HOME ?= $(abspath $(AM_HOME)/../npc)

insert-arg: image
	@python $(AM_HOME)/tools/insert-arg.py $(IMAGE).bin $(MAINARGS_MAX_LEN) $(MAINARGS_PLACEHOLDER) "$(mainargs)"

image: image-dep
	@$(OBJDUMP) -d $(IMAGE).elf > $(IMAGE).txt
	@echo + OBJCOPY "->" $(IMAGE_REL).bin
	@$(OBJCOPY) -S -O binary --only-section=.boot --only-section=.ssbl --only-section=.text --only-section=.rodata --only-section=.data $(IMAGE).elf $(IMAGE).bin

run: insert-arg
	$(MAKE) -C $(NPC_HOME) run PROG=$(IMAGE).bin

.PHONY: insert-arg
