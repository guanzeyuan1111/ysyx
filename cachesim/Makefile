PYTHON ?= python3
SCALE ?= test
JOBS ?= 4
BLOCK_BYTES ?= 16
CAPACITIES ?= 64 128 256 512
WAYS ?= 1 2 4
WORD_READ_CYCLES ?=
BUILD_DIR ?= build/$(SCALE)

ROOT := $(abspath ..)
NPC_LOG := $(BUILD_DIR)/npc-itrace.log
PC_TRACE := $(BUILD_DIR)/pc-trace.bin.bz2
RESULTS := $(BUILD_DIR)/sweep.csv

all: trace
	$(MAKE) check sweep

trace:
	@mkdir -p "$(BUILD_DIR)"
	$(MAKE) -C "$(ROOT)/am-kernels/benchmarks/microbench" ARCH=riscv32e-ysyxsoc \
		run mainargs=$(SCALE) ITRACE=1 WAVE=0 SDB=0 FTRACE=0 DIFFTEST=0 \
		ICACHE=1 ICACHE_LINES=16 ICACHE_BLOCK_BYTES=4 > "$(NPC_LOG)" 2>&1 || { tail -40 "$(NPC_LOG)"; exit 1; }
	$(PYTHON) cachesim.py compress "$(NPC_LOG)" "$(PC_TRACE)"

check:
	$(PYTHON) cachesim.py simulate "$(PC_TRACE)" --capacity 64 --ways 1 --block-bytes 4 --npc-log "$(NPC_LOG)"

sweep:
	$(PYTHON) cachesim.py sweep "$(PC_TRACE)" --jobs $(JOBS) --block-bytes $(BLOCK_BYTES) \
		--capacity $(CAPACITIES) --ways $(WAYS) $(if $(WORD_READ_CYCLES),--word-read-cycles $(WORD_READ_CYCLES)) \
		> "$(RESULTS).tmp"
	@mv "$(RESULTS).tmp" "$(RESULTS)"
	@echo "Results in $(RESULTS)"

# Running multiple goals with make -j must still finish the trace before checking it.
ifneq ($(filter trace,$(MAKECMDGOALS)),)
check sweep: trace
endif
.DEFAULT_GOAL := all
.PHONY: all trace check sweep
