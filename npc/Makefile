TOPNAME = top
INC_PATH ?= /usr/local/include
NEMU_HOME ?= $(abspath ../nemu)

VERILATOR = verilator
VERILATOR_CFLAGS += -MMD --build -cc --trace-fst \
				-O3 --x-assign fast --x-initial fast --noassert

BUILD_DIR = ./build
OBJ_DIR = $(BUILD_DIR)/obj_dir
BIN = $(BUILD_DIR)/$(TOPNAME)

default: $(BIN)

$(shell mkdir -p $(BUILD_DIR))

VSRCS = $(shell find $(abspath ./vsrc) -name "*.v")
CSRCS = $(shell find $(abspath ./csrc) -name "*.c" -or -name "*.cc" -or -name "*.cpp")

INCFLAGS = $(addprefix -I, $(INC_PATH))
CXXFLAGS += $(INCFLAGS) -DTOP_NAME="\"V$(TOPNAME)\"" \
		-I$(NEMU_HOME)/tools/capstone/repo/include
LDFLAGS  = -L/usr/local/lib -llz4 -lreadline -ldl

$(BIN): $(VSRCS) $(CSRCS)
	@rm -rf $(OBJ_DIR)
	$(VERILATOR) $(VERILATOR_CFLAGS) \
		--top-module $(TOPNAME) $^ \
		$(addprefix -CFLAGS , $(CXXFLAGS)) -LDFLAGS "$(LDFLAGS)" \
		--Mdir $(OBJ_DIR) --exe -o $(abspath $(BIN))

all: default

# make run PROG=path/to/your.bin [ELF=path/to/your.elf]
ELF ?= $(patsubst %.bin,%.elf,$(PROG))
run: $(BIN)
ifndef PROG
	$(error PROG is not set. Usage: make run PROG=path/to/your.bin)
endif
	@$^ $(PROG) $(ELF)

commit:
	git add .
	git commit -m "sim RTL"

clean:
	rm -rf $(BUILD_DIR)

.PHONY: default all clean run commit
