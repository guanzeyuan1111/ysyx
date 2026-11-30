PYTHON ?= python3
CROSS_COMPILE ?= riscv64-linux-gnu-
DIFFTEST ?= 0
BUILD_DIR ?= build/test

ROOT := $(abspath ..)
BENCH := $(ROOT)/am-kernels/benchmarks/microbench
ELF := $(BENCH)/build/microbench-riscv32e-ysyxsoc-sdram.elf
NPC_LOG := $(BUILD_DIR)/npc-itrace.log
TRACE := $(BUILD_DIR)/pc-branch-trace.txt
REPORT := $(BUILD_DIR)/btfn.txt

all: trace
	$(MAKE) simulate

trace:
	@mkdir -p "$(BUILD_DIR)"
	$(MAKE) -C "$(BENCH)" ARCH=riscv32e-ysyxsoc run mainargs=test \
		ITRACE=1 WAVE=0 SDB=0 FTRACE=0 DIFFTEST=$(DIFFTEST) \
		> "$(NPC_LOG)" 2>&1 || { tail -40 "$(NPC_LOG)"; exit 1; }
	@rg -q 'HIT GOOD TRAP' "$(NPC_LOG)" || { tail -40 "$(NPC_LOG)"; exit 1; }
	$(PYTHON) branchsim.py extract "$(NPC_LOG)" "$(TRACE)"

simulate:
	@main_pc=$$($(CROSS_COMPILE)nm "$(ELF)" | awk '$$3 == "main" { print "0x" $$1; exit }'); \
		test -n "$$main_pc" || { echo "Could not find main in $(ELF)"; exit 1; }; \
		{ $(PYTHON) branchsim.py simulate "$(TRACE)" && \
		  $(PYTHON) branchsim.py simulate "$(TRACE)" --start-pc "$$main_pc"; } > "$(REPORT).tmp"
	@mv "$(REPORT).tmp" "$(REPORT)"
	@cat "$(REPORT)"

ifneq ($(filter trace,$(MAKECMDGOALS)),)
simulate: trace
endif

.PHONY: all trace simulate
