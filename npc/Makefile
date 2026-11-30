TOPNAME = ysyxSoCFull
INC_PATH ?= /usr/local/include
NEMU_HOME ?= $(abspath ../nemu)
YSYXSOC_HOME ?= $(abspath ../ysyxSoC)
NVBOARD_HOME ?= $(abspath ../nvboard)
NVBOARD ?= 0
ICACHE ?= 1
FORWARD ?= 1
# Number of direct-mapped lines. Use a positive power of two.
ICACHE_LINES ?= 16
ICACHE_BLOCK_BYTES ?= 16
ICACHE_SDRAM_BURST ?= 1

VERILATOR = verilator
VERILATOR_CFLAGS += -MMD --build -cc --trace-fst \
				-O3 --x-assign fast --x-initial fast --noassert \
				--timescale "1ns/1ns" --no-timing --autoflush

BUILD_DIR = ./build
ifeq ($(NVBOARD),1)
BUILD_DIR = ./build/nvboard
export NVBOARD_HOME
endif
ifneq ($(ICACHE):$(ICACHE_LINES):$(ICACHE_BLOCK_BYTES):$(ICACHE_SDRAM_BURST),1:16:16:1)
BUILD_DIR := $(BUILD_DIR)/icache-$(ICACHE)-$(ICACHE_LINES)-$(ICACHE_BLOCK_BYTES)-$(ICACHE_SDRAM_BURST)
endif
ifneq ($(FORWARD),1)
BUILD_DIR := $(BUILD_DIR)/forward-$(FORWARD)
endif
OBJ_DIR = $(BUILD_DIR)/obj_dir
BIN = $(BUILD_DIR)/$(TOPNAME)

SDB      ?= 0
ITRACE   ?= 0
FTRACE   ?= 0
DIFFTEST ?= 0
WAVE     ?= 0

RUN_FLAGS = $(if $(filter 1,$(SDB)),-i)      \
            $(if $(filter 1,$(ITRACE)),-t)   \
            $(if $(filter 1,$(FTRACE)),-f)   \
            $(if $(filter 1,$(DIFFTEST)),-d) \
            $(if $(filter 1,$(WAVE)),-w,-W)

default: $(BIN)

$(shell mkdir -p $(BUILD_DIR))

VSRCS = $(shell find $(abspath ./vsrc) -name "*.v") \
        $(shell find $(YSYXSOC_HOME)/perip -name "*.v") \
        $(YSYXSOC_HOME)/build/ysyxSoCFull.v
CSRCS = $(shell find $(abspath ./csrc) -name "*.c" -or -name "*.cc" -or -name "*.cpp")

VERILATOR_INC = -I$(YSYXSOC_HOME)/perip/uart16550/rtl \
                -I$(YSYXSOC_HOME)/perip/spi/rtl

INCFLAGS = $(addprefix -I, $(INC_PATH))
CXXFLAGS += $(INCFLAGS) -DTOP_NAME="\"V$(TOPNAME)\"" \
		-I$(NEMU_HOME)/tools/capstone/repo/include
LDFLAGS  = -L/usr/local/lib -llz4 -lreadline -ldl

ifeq ($(NVBOARD),1)
LDFLAGS += $(NVBOARD_ARCHIVE)
include $(NVBOARD_HOME)/scripts/nvboard.mk
SRC_AUTO_BIND = $(abspath $(BUILD_DIR)/auto_bind.cpp)
CSRCS += $(SRC_AUTO_BIND)
CXXFLAGS += -DNPC_USE_NVBOARD

$(SRC_AUTO_BIND): $(NVBOARD_HOME)/board/ysyxSoCFull.nxdc $(NVBOARD_HOME)/scripts/auto_pin_bind.py $(NVBOARD_HOME)/board/N4
	python3 $(NVBOARD_HOME)/scripts/auto_pin_bind.py $< $@
endif

$(BIN): $(VSRCS) $(CSRCS) $(NVBOARD_ARCHIVE) Makefile
	@rm -rf $(OBJ_DIR)
	$(VERILATOR) $(VERILATOR_CFLAGS) $(VERILATOR_INC) \
		+define+NPC_FORWARD=$(FORWARD) +define+NPC_ICACHE_ENABLE=$(ICACHE) +define+NPC_ICACHE_LINES=$(ICACHE_LINES) \
		+define+NPC_ICACHE_BLOCK_BYTES=$(ICACHE_BLOCK_BYTES) +define+NPC_ICACHE_SDRAM_BURST=$(ICACHE_SDRAM_BURST) \
		--top-module $(TOPNAME) $(VSRCS) $(CSRCS) \
		$(addprefix -CFLAGS , $(CXXFLAGS)) -LDFLAGS "$(LDFLAGS)" \
		--Mdir $(OBJ_DIR) --exe -o $(abspath $(BIN))

all: default

# make run 直接启动 SoC 仿真(用 SDB/ITRACE/FTRACE/DIFFTEST/WAVE 控制行为)
# PROG 指定 Flash 启动镜像。
run: $(BIN)
	@test -n "$(PROG)" || { echo "Usage: make run PROG=<flash.bin>"; exit 1; }
	@$(BIN) --flash "$(PROG)" $(RUN_FLAGS)

CROSS_COMPILE ?= riscv64-linux-gnu-
JYD_TEST = $(BUILD_DIR)/jyd-pipeline

$(JYD_TEST).elf: tests/jyd-pipeline.S
	$(CROSS_COMPILE)gcc -march=rv32e_zicsr_zifencei -mabi=ilp32e -nostdlib -static \
		-Wl,--build-id=none,-Ttext=0x30000000 -o $@ $<

$(JYD_TEST).bin: $(JYD_TEST).elf
	$(CROSS_COMPILE)objcopy -O binary -j .text $< $@

test-jyd: $(BIN) $(JYD_TEST).bin
	$(BIN) --flash $(JYD_TEST).bin $(RUN_FLAGS)

commit:
	git add .
	git commit -m "sim RTL"

clean:
	rm -rf $(BUILD_DIR)

.PHONY: default all clean run test-jyd commit
