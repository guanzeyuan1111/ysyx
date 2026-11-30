# RV32 流水线处理器与 SoC · YSYX Workbench

**简体中文** · [English](README.en.md)

一个「一生一芯」处理器设计项目，将原多周期 NPC 改为 Verilog 五级顺序流水线并接入 ysyxSoC。当前运行目标为 RV32E / ILP32E，系统通过 AbstractMachine 从 Flash 启动，将程序搬到 SDRAM 执行，支持运行裸机应用。RT-Thread 经同一启动链加载，已在 NPC 仿真中启动到串口 **MSH**。 [一生一芯课程](https://ysyx.oscc.cc/docs/)

## 仓库结构

| 目录 | 内容 |
| --- | --- |
| [`npc/vsrc/`](npc/vsrc/) | 处理器、I-cache、LSU、AXI 仲裁和 CLINT 的 RTL。 |
| [`npc/csrc/`](npc/csrc/) · [`npc/tests/`](npc/tests/) | Verilator 仿真、DiffTest、指令跟踪、性能计数器和流水线定向测试。 |
| [`nemu/`](nemu/) | RISC-V 指令解释器，作为 NPC 的 DiffTest 参考模型。 |
| [`abstract-machine/`](abstract-machine/) | 裸机运行时、异常和设备接口，以及 ysyxSoC 的 Flash 启动和 SDRAM 链接布局。 |
| [`rt-thread-am/`](rt-thread-am/bsp/abstract-machine/) | RT-Thread 的 AbstractMachine BSP，包括上下文切换与 UART 控制台。 |
| [`cachesim/`](cachesim/) · [`branchsim/`](branchsim/) | 基于指令轨迹的 I-cache 参数回放和离线分支预测评估。 |
| `am-kernels/` | 独立检出的 AM 测试和基准程序，包括 CPU 测试、AM API 测试和 MicroBench。 |
| `ysyxSoC/` · `nvboard/` · `fceux-am/` | 独立检出的 SoC 互连与外设、虚拟板卡和 AM 应用。 |

## 处理器设计

```mermaid
flowchart LR
    IF["IF · 取指 / I-cache"] --> ID["ID · 译码 / 分支判定"]
    ID --> EX["EX · ALU / 地址生成"]
    EX --> MEM["MEM · LSU"]
    MEM --> WB["WB · 写回 / 退休"]
    EX -.-> FWD["Forwarding · 选择最近的写入"]
    MEM -.-> FWD
    WB -.-> FWD
    FWD -.-> ID
    ID -.->|分支重定向| IF
    IF <-->|缓存补行| AXI["共享 AXI 读端口"]
    MEM <-->|Load 请求| AXI
```

- **用 Forwarding 解决 RAW 数据冒险。** ID 对每个源操作数优先选择程序顺序中最近的写入，从 EX、MEM 或 WB 转发已就绪的结果。如果该结果来自尚未返回的 load，就暂停依赖指令，并通过级间握手传播背压。 [流水线控制](npc/vsrc/core.v)
- **处理可变延迟和控制冒险。** IFU 顺序取指，ID 判定分支并重定向，IFU 收完在途 AXI 响应后丢弃旧路径的指令。LSU 保持单笔 load/store，收到读写响应后放行。WB 处理精确同步异常，`fence.i` 等待此前的 store 完成，再冲刷年轻指令、使 I-cache 失效并重新取指。 [译码](npc/vsrc/decode.v) · [IFU](npc/vsrc/ifu.v) · [LSU](npc/vsrc/lsu.v) · [AXI 仲裁](npc/vsrc/xbar.v)

## 验证方法

- **DiffTest**。Verilator 在 NPC 退休时驱动 NEMU 单步，对齐当前 PC，比较下一 PC 和通用寄存器。对 MMIO 和周期计数 CSR 的访问按 NPC 的退休状态同步。定向用例覆盖转发优先级、load-use、分支冲刷、窄访存、异常和 `mret`，并用自修改代码验证 `fence.i`。 [DiffTest 实现](npc/csrc/difftest.cpp) · [定向用例](npc/tests/jyd-pipeline.S)
- **am-kernels**。用 `cpu-tests` 验证指令和访存的可观察结果，`am-tests` 提供 AM 设备接口和运行时集成用例，`alu-tests` 和 `klib-tests` 分别用于验证 ALU 和基础库函数。已验证的用例包括 37 项 CPU 测试、AM 的 UART 输出与 `yield` 异常返回，以及从 Flash 启动并在 SDRAM 运行的 MicroBench `test` 全部 10 个子测试。

## 性能计数器与优化

仿真记录周期数、退休指令数和 IPC，并统计 I-cache 命中与补行、IFU 等待、RAW 停顿和 LSU 请求到响应的延迟。按阶段观察这些事件，可以判断流水线是缺少指令、在等操作数，还是被访存挡住。各流水级可同时等待，因此计数器的占比可能重叠。 [性能计数器实现](npc/csrc/perf.cpp)

**当前瓶颈主要在内存系统。** 从复位算起，逐字读取 Flash 搬运镜像占用了大量周期。进入 MicroBench 正文后，I-cache 缺失补行和 SDRAM load/store 仍限制吞吐，IFU 与 LSU 还共享外部 AXI 读端口。将 I-cache 从 **256 B** 增至 **1 KiB** 后，MicroBench `test` 正文减少 **37.2%** 的仿真周期。

| 工具 | 验证结果 |
| --- | --- |
| [`cachesim`](cachesim/cachesim.py) | 回放退休 PC，扫描 I-cache 参数。在 **64 B、4 B 行、直接映射**的多周期 RTL 基准中，命中、缺失、旁路和指令数 **4 项计数全部一致**。当前流水线的 IFU 计数还包含被冲刷的取指，离线回放用于比较缓存配置。 |
| [`branchsim`](branchsim/branchsim.py) | 用条件分支的机器码和后继 PC 评估 BTFN。MicroBench `test` 的全程准确率为 **79.87%**，正文准确率为 **78.37%**。 |

## NPC 综合与时序

采用 Yosys 和 iEDA iSTA，在 Nangate45 典型角（1.10 V、25 °C）下综合并分析 **NPC 子系统 `ysyx_23112027`**。结果使用默认 **16 行 × 16 B** I-cache。

| 指标 | 结果 |
| --- | ---: |
| 映射标准单元 | 16,366 |
| 标准单元面积 | **0.03348 mm²** |
| 500 MHz 约束下的 setup WNS | **+0.430 ns** |
| 布局前估算频率上限 | **约 636.8 MHz** |

最差路径从 ID 指令寄存器出发，经转发选择、分支判定和取指握手，到 I-cache 补行计数寄存器。频率来自同一份综合网表的时钟约束扫描，采用理想时钟和布局前时序模型。 [综合与 STA 流程](https://github.com/OSCPU/yosys-sta)
