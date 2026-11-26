TOPNAME = ysyxSoCFull
INC_PATH ?= /usr/local/include
NEMU_HOME ?= $(abspath ../nemu)
YSYXSOC_HOME ?= $(abspath ../ysyxSoC)

VERILATOR = verilator
VERILATOR_CFLAGS += -MMD --build -cc --trace-fst \
				-O3 --x-assign fast --x-initial fast --noassert \
				--timescale "1ns/1ns" --no-timing --autoflush

BUILD_DIR = ./build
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

$(BIN): $(VSRCS) $(CSRCS)
	@rm -rf $(OBJ_DIR)
	$(VERILATOR) $(VERILATOR_CFLAGS) $(VERILATOR_INC) \
		--top-module $(TOPNAME) $^ \
		$(addprefix -CFLAGS , $(CXXFLAGS)) -LDFLAGS "$(LDFLAGS)" \
		--Mdir $(OBJ_DIR) --exe -o $(abspath $(BIN))

all: default

# make run 直接启动 SoC 仿真(用 SDB/ITRACE/FTRACE/DIFFTEST/WAVE 控制行为)
# PROG 指定 Flash 启动镜像。
run: $(BIN)
	@test -n "$(PROG)" || { echo "Usage: make run PROG=<flash.bin>"; exit 1; }
	@$(BIN) --flash "$(PROG)" $(RUN_FLAGS)

commit:
	git add .
	git commit -m "sim RTL"

clean:
	rm -rf $(BUILD_DIR)

.PHONY: default all clean run commit
