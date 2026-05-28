ifneq ($(words $(CURDIR)),1)
	$(error Unsupported: GNU Make cannot build in directories containing spaces, build elsewhere: '$(CURDIR)')
endif

ifeq ($(VERILATOR_ROOT),)
	VERILATOR = verilator
	VERILATOR_COVERAGE = verilator_coverage
else
	export VERILATOR_ROOT
	VERILATOR = $(VERILATOR_ROOT)/bin/verilator
	VERILATOR_COVERAGE = $(VERILATOR_ROOT)/bin/verilator_coverage
endif

VERILATOR_FLAGS += -cc --exe
VERILATOR_FLAGS += -x-assign fast
VERILATOR_FLAGS += -Wall
VERILATOR_FLAGS += --trace-fst
VERILATOR_FLAGS += --assert
VERILATOR_FLAGS += --coverage

VERILATOR_INPUT = -f input.vc

default: sim

sim:
	$(call git_commit, "sim RTL")
	@echo
	@echo "-- VERILATE --------------"
	$(VERILATOR) $(VERILATOR_FLAGS) $(VERILATOR_INPUT)

	@echo
	@echo "-- BUILD -----------------"
	$(MAKE) -j$(shell nproc) -C obj_dir -f Vtop.mk


run: sim
	@echo
	@echo "-- RUN ----------------"
	@rm -rf logs
	@mkdir -p logs
	obj_dir/Vtop 

	@echo
	@echo "-- COVERAGE -----------"
	@rm -rf logs/annotated
	$(VERILATOR_COVERAGE) --annotate logs/annotated logs/coverage.dat

	@echo
	@echo "-- DONE ---------------"
	@echo "To see waveforms, open waveform.fst in a waveform viewer"
	@echo



show-config:
	$(VERILATOR) -v


maintainer-copy::
clean mostlyclean distclean maintainer-clean::
	-rm -rf obj_dir logs *.log *.dmp *.vpd coverage.dat core *.vcd

include ../Makefile
