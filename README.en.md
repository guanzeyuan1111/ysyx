# One Student, One Chip · YSYX Workbench

[简体中文](README.md) · **English**

This workbench is a processor and SoC design project for the One Student, One Chip (YSYX) curriculum. It implements an RV32E five-stage, in-order NPC in Verilog, runs bare-metal AbstractMachine programs on ysyxSoC, and uses NEMU as the reference for instruction-level differential testing.

The NPC has IF, ID, EX, MEM, and WB stages, with data forwarding, variable-latency AXI memory access, synchronous exceptions, and `fence.i`. The IFU fetches sequentially, and the ID stage resolves branches and redirects fetch. The default direct-mapped instruction cache has 16 lines of 16 bytes each. [YSYX course notes](https://ysyx.oscc.cc/docs/)

## Project layout

| Directory | Contents |
| --- | --- |
| `npc/vsrc/` | CPU and bus RTL. The entry point is [ysyx_23112027.v](npc/vsrc/ysyx_23112027.v), with pipeline control in [core.v](npc/vsrc/core.v). |
| `npc/csrc/` | Verilator simulation, DiffTest, instruction tracing, debugger, and performance counters. |
| `nemu/` | RISC-V interpreter that can also be built as the NPC DiffTest reference. |
| `abstract-machine/` | Bare-metal runtime, device interfaces, and the `riscv32e-ysyxsoc` build target. |
| `am-kernels/` | Separate checkout of AM tests and benchmarks, including CPU tests and MicroBench. |
| `ysyxSoC/` | Separate checkout of the SoC interconnect, peripherals, and Verilog generation flow. |
| [`cachesim/`](cachesim/README.md) · [`branchsim/`](branchsim/branchsim.py) | Instruction-cache configuration sweeps and offline Backward Taken, Forward Not Taken (BTFN) prediction using itrace. |

## Prerequisites and setup

You need GNU Make, Verilator 5.x, a C/C++ compiler, the `riscv64-linux-gnu-` cross toolchain, Python 3.8+ (with both `python` and `python3` commands), liblz4, and Readline. `branchsim` also requires ripgrep. The NPC build also uses the Capstone headers under NEMU. Install ncurses, flex, and bison if you use `make menuconfig`.

Set these variables from the repository root. The default simulator runs in the console. Set `NVBOARD=1` to use a compatible NVBoard checkout.

```bash
export AM_HOME="$PWD/abstract-machine"
export NEMU_HOME="$PWD/nemu"
export NPC_HOME="$PWD/npc"
export NVBOARD_HOME="$PWD/nvboard"
```

Use a ysyxSoC checkout compatible with the `ysyx_23112027` CPU interface and the AXI SDRAM configuration. The NPC build expects `ysyxSoC/build/ysyxSoCFull.v`. After initializing the SoC checkout's dependencies, the following commands generate the RTL and build the simulator. SoC RTL generation requires Mill and firtool. [Upstream ysyxSoC project](https://github.com/OSCPU/ysyxSoC)

```bash
make -C ysyxSoC verilog
make -C nemu/tools/capstone all
make -C npc
```

Running AM tests also requires `am-kernels/`. You can initialize it with `bash init.sh am-kernels`, which updates the Git history. The root Makefile records course activity. Run the build commands in their respective subprojects. [Initialization script](init.sh)

## Build and run

Run MicroBench with the `test` input. AM builds a Flash boot image and passes it to the NPC simulator. The SoC boots from Flash at `0x30000000` and copies the benchmark to SDRAM at `0xa0000000`.

```bash
make -C am-kernels/benchmarks/microbench ARCH=riscv32e-ysyxsoc run mainargs=test
```

You can also run an existing Flash image directly. Use `ITRACE=1` to log retired instruction PCs and encodings, `SDB=1` to open the interactive debugger, or `WAVE=1` to produce an FST waveform.

```bash
make -C npc run PROG=/path/to/flash.bin
make -C npc test-jyd
make -C am-kernels/tests/cpu-tests ARCH=riscv32e-ysyxsoc run
```

Before running DiffTest, use `make -C nemu menuconfig` to select **riscv, RV32, Interpreter, and Shared object**, with all 32 general-purpose registers enabled. After the build, NPC loads the reference from `$NEMU_HOME/build/riscv32-nemu-interpreter-so`. [NEMU configuration](nemu/Kconfig)

```bash
make -C nemu
make -C npc test-jyd DIFFTEST=1
```

## Performance analysis and synthesis

The simulator reports cycles, retired instructions, IPC, I-cache hits, and LSU wait cycles. Use `ICACHE_LINES` and `ICACHE_BLOCK_BYTES` to vary cache capacity and line size, and compare runs using the same program image.

```bash
make -C am-kernels/benchmarks/microbench ARCH=riscv32e-ysyxsoc run mainargs=test ICACHE_LINES=32
make -C cachesim trace sweep
make -C branchsim
```

`cachesim` replays retired instruction PCs and writes its sweep to `cachesim/build/test/sweep.csv`. The RTL fetch counters also include fetches discarded by redirects, and the `check` target uses the previous multicycle core’s counting convention. `branchsim` saves dynamic PCs and conditional branch encodings, then uses the next PC to recover the actual branch direction. It reports accuracy for the full run and for execution from `main()` in `branchsim/build/test/btfn.txt`.

For Nangate45 synthesis with Yosys, use `ysyxSoCASIC` for the chip-side SoC and `ysyx_23112027` for the standalone NPC subsystem. The SoC flow needs macro interfaces or implementations for the MROM contents and the VGA framebuffer. [yosys-sta](https://github.com/OSCPU/yosys-sta)
