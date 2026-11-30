# 一生一芯 · YSYX Workbench

**简体中文** · [English](README.en.md)

这是一个「一生一芯」处理器与 SoC 实验工程。项目用 Verilog 实现可在 ysyxSoC 上运行的 RV32E 五级顺序流水线 NPC，用 NEMU 做指令级差分测试，并通过 AbstractMachine 在仿真中运行裸机程序。

当前 NPC 包含 IF、ID、EX、MEM、WB 五级，支持数据转发、AXI 可变延迟访存、同步异常和 `fence.i`。IFU 顺序取指，分支在 ID 阶段判定并重定向。默认指令缓存为直接映射，16 行，每行 16 字节。 [一生一芯实验讲义](https://ysyx.oscc.cc/docs/)

## 项目结构

| 目录 | 内容 |
| --- | --- |
| `npc/vsrc/` | CPU 和总线 RTL。入口是 [ysyx_23112027.v](npc/vsrc/ysyx_23112027.v)，流水线控制在 [core.v](npc/vsrc/core.v)。 |
| `npc/csrc/` | Verilator 仿真、DiffTest、指令跟踪、调试器和性能计数器。 |
| `nemu/` | RISC-V 指令解释器，也可编译为 NPC DiffTest 的参考模型。 |
| `abstract-machine/` | 裸机运行时、设备接口和 `riscv32e-ysyxsoc` 构建目标。 |
| `am-kernels/` | 单独检出的 AM 测试与基准程序，包括 CPU 测试和 MicroBench。 |
| `ysyxSoC/` | 单独检出的 SoC 互连、外设和 Verilog 生成流程。 |
| [`cachesim/`](cachesim/README.md) · [`branchsim/`](branchsim/branchsim.py) | 指令缓存参数扫描，以及基于 itrace 的离线 BTFN 分支预测评估。 |

## 准备环境

需要 GNU Make、Verilator 5.x、C/C++ 编译器、`riscv64-linux-gnu-` 交叉工具链、Python 3.8+（提供 `python` 和 `python3` 命令）、liblz4 和 Readline。运行 `branchsim` 还需要 ripgrep。构建 NPC 还要用到 NEMU 目录下的 Capstone 头文件。使用 `make menuconfig` 时需安装 ncurses、flex 和 bison。

从仓库根目录设置环境变量。默认仿真可直接运行，启用 `NVBOARD=1` 时还需要兼容的 NVBoard 检出。

```bash
export AM_HOME="$PWD/abstract-machine"
export NEMU_HOME="$PWD/nemu"
export NPC_HOME="$PWD/npc"
export NVBOARD_HOME="$PWD/nvboard"
```

使用与本项目 CPU 端口 `ysyx_23112027` 和 AXI SDRAM 配置匹配的 ysyxSoC 检出，并确保生成了 `ysyxSoC/build/ysyxSoCFull.v`。在完成 SoC 检出自身的依赖初始化后，可用以下命令生成 RTL 并构建仿真器。生成 SoC RTL 需要 Mill 和 firtool。 [ysyxSoC 源项目](https://github.com/OSCPU/ysyxSoC)

```bash
make -C ysyxSoC verilog
make -C nemu/tools/capstone all
make -C npc
```

运行 AM 测试还需要 `am-kernels/`。可用 `bash init.sh am-kernels` 从课程仓库初始化，该命令会更新 Git 记录。项目根目录的 Makefile 用于课程记录，构建命令在各子项目中运行。 [初始化脚本](init.sh)

## 构建和运行

运行 MicroBench 的 `test` 输入。AM 会构建 Flash 启动镜像并交给 NPC。SoC 从 `0x30000000` 的 Flash 启动，将基准程序搬到 `0xa0000000` 的 SDRAM 执行。

```bash
make -C am-kernels/benchmarks/microbench ARCH=riscv32e-ysyxsoc run mainargs=test
```

已有 Flash 镜像时可直接运行。附加 `ITRACE=1` 会记录退休指令的 PC 和机器码，`SDB=1` 打开交互调试器，`WAVE=1` 输出 FST 波形。

```bash
make -C npc run PROG=/path/to/flash.bin
make -C npc test-jyd
make -C am-kernels/tests/cpu-tests ARCH=riscv32e-ysyxsoc run
```

执行 DiffTest 前，用 `make -C nemu menuconfig` 选择 **riscv、RV32、Interpreter、Shared object**，并保留 32 个通用寄存器。构建后，NPC 会从 `$NEMU_HOME/build/riscv32-nemu-interpreter-so` 加载参考模型。 [NEMU 配置](nemu/Kconfig)

```bash
make -C nemu
make -C npc test-jyd DIFFTEST=1
```

## 性能分析和综合

仿真结束会输出周期、退休指令数、IPC、I-cache 命中和 LSU 等待等计数。比较缓存配置时，可以用 `ICACHE_LINES` 和 `ICACHE_BLOCK_BYTES` 调整容量和行大小，并用相同的程序镜像比较结果。

```bash
make -C am-kernels/benchmarks/microbench ARCH=riscv32e-ysyxsoc run mainargs=test ICACHE_LINES=32
make -C cachesim trace sweep
make -C branchsim
```

`cachesim` 回放退休指令的 PC，结果位于 `cachesim/build/test/sweep.csv`。RTL 的 IFU 计数也包含后来被冲刷的取指，`check` 按旧多周期核的计数口径实现。`branchsim` 保存动态 PC 和条件分支机器码，并用下一条 PC 判断实际分支方向。BTFN 对后向分支预测跳转，对前向分支预测不跳转。报告位于 `branchsim/build/test/btfn.txt`，分别给出全程和从 `main()` 开始的准确率。

综合可用 Yosys 和 Nangate45。整颗芯片侧 SoC 使用顶层 `ysyxSoCASIC`，单独评估 NPC 时使用 `ysyx_23112027`。整颗 SoC 综合需要为 MROM 内容和 VGA 帧缓冲提供相应的宏接口或实现。 [yosys-sta](https://github.com/OSCPU/yosys-sta)
