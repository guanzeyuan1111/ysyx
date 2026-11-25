include $(AM_HOME)/scripts/isa/riscv.mk

COMMON_CFLAGS += -march=rv32e_zicsr -mabi=ilp32e  # overwrite
LDFLAGS       += -melf32lriscv                    # overwrite

AM_SRCS := riscv/riscv32e-ysyxsoc/start.S \
           riscv/riscv32e-ysyxsoc/trm.c \
           riscv/riscv32e-ysyxsoc/ioe.c \
           riscv/riscv32e-ysyxsoc/timer.c \
           riscv/riscv32e-ysyxsoc/input.c \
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
LDSCRIPTS += $(AM_HOME)/am/src/riscv/riscv32e-ysyxsoc/linker.ld
LDFLAGS   += --gc-sections -e _start

MAINARGS_MAX_LEN = 64
MAINARGS_PLACEHOLDER = the_insert-arg_rule_in_Makefile_will_insert_mainargs_here
CFLAGS += -DMAINARGS_MAX_LEN=$(MAINARGS_MAX_LEN) -DMAINARGS_PLACEHOLDER=$(MAINARGS_PLACEHOLDER)

NPC_HOME ?= $(abspath $(AM_HOME)/../npc)

insert-arg: image
	@python $(AM_HOME)/tools/insert-arg.py $(IMAGE).bin $(MAINARGS_MAX_LEN) $(MAINARGS_PLACEHOLDER) "$(mainargs)"

image: image-dep
	@$(OBJDUMP) -d $(IMAGE).elf > $(IMAGE).txt
	@echo + OBJCOPY "->" $(IMAGE_REL).bin
	@$(OBJCOPY) -S -O binary --only-section=.text --only-section=.rodata --only-section=.data $(IMAGE).elf $(IMAGE).bin

run: insert-arg
	$(MAKE) -C $(NPC_HOME) run PROG=$(IMAGE).bin

.PHONY: insert-arg
