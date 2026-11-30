# RV32E 流水线处理器与 SoC · YSYX Workbench

**简体中文** · [English](README.en.md)

一个从 **Verilog 微架构设计、SoC 集成和差分验证** 到 **性能分析与标准单元综合** 的处理器项目。将原多周期 NPC 改为五级顺序流水线，接入 ysyxSoC，通过 AbstractMachine 从 Flash 启动并在 SDRAM 执行裸机应用。 [一生一芯课程](https://ysyx.oscc.cc/docs/)

## 处理器设计

```mermaid
flowchart LR
    IF["IF · 取指缓冲 / I-cache"] --> ID["ID · 译码 / 分支判定"]
    ID --> EX["EX · ALU / 地址生成"]
    EX --> MEM["MEM · LSU"]
    MEM --> WB["WB · 写回 / 退休"]
    WB -.->|退休事件| REF["Verilator / NEMU DiffTest"]
    ID -.->|分支重定向| IF
    IF <-->|缓存补行| AXI["共享 AXI 互连"]
    MEM <-->|单拍 load / store| AXI
    AXI <--> SOC["Flash / SRAM / SDRAM / MMIO"]
```

- **流水线与冒险处理**。用各级 `valid/allowin` 握手传播背压。ID 从 EX、MEM、WB 选择最近一次写入的值，依赖的 load 结果未返回时暂停发射。分支在 ID 判定，错误路径的取指结果会被丢弃。 [流水线控制](npc/vsrc/core.v) · [译码](npc/vsrc/decode.v)
- **AXI 访存与异常**。IFU 能保留已发出的补行事务直到完成。共享读端口会锁定已发出请求的仲裁结果。LSU 等待读写响应后放行，WB 提交同步异常和 CSR 更新。`fence.i` 在更老的 store 完成后冲刷年轻指令、使 I-cache 失效并重新取指。 [IFU](npc/vsrc/ifu.v) · [LSU](npc/vsrc/lsu.v) · [AXI 仲裁](npc/vsrc/xbar.v)
- **系统集成**。默认 I-cache 为 16 行 × 16 B 的直接映射缓存，SDRAM 补行使用 4 拍 AXI burst。AM 启动链从 Flash `0x30000000` 进入，经 SRAM 搬运程序到 SDRAM `0xa0000000`。仓库还包含 RT-Thread 的 AbstractMachine BSP。 [SoC CPU 接口](npc/vsrc/ysyx_23112027.v) · [I-cache](npc/vsrc/icache.v) · [RT-Thread BSP](rt-thread-am/bsp/abstract-machine/)

## 验证方法

| 方法 | 覆盖内容与结果 |
| --- | --- |
| **逐指令 DiffTest** | Verilator 将指令退休事件送入 NEMU 参考模型，对齐当前 PC，比较下一 PC 和通用寄存器。MMIO 和周期计数 CSR 读写按退休状态同步参考模型。 |
| **定向汇编测试** | 覆盖转发优先级、可变延迟 load-use、分支冲刷、字节与半字访问、精确异常、`mret` 和自修改代码。临时关掉 `fence.i` 的流水线冲刷后，DiffTest 捕获了执行旧指令的错误。 |
| **系统回归** | 37 项 CPU 测试、AM `yield` 的异常往返和 SDRAM 上的 MicroBench `test` 均通过 DiffTest。定向用例还覆盖了关闭 I-cache 和关闭转发的配置。 |

[DiffTest 实现](npc/csrc/difftest.cpp) · [退休接口](npc/csrc/trace.cpp) · [流水线定向用例](npc/tests/jyd-pipeline.S)

## 性能计数器与优化

同一份 MicroBench `test` 镜像，默认流水线从复位到退出提交了 **583,805** 条指令，用时 **10,431,062** 个仿真周期，IPC 为 **0.056**。从调用 `main()` 到退出的正文为 **4,147,963** 周期，IPC 为 **0.129**。正文周期比原多周期 NPC（`ea794db`）少 **5.8%**，全程少 **2.9%**。全程还包含两版各约 630 万周期的启动开销，主要来自逐字读取 Flash 搬运镜像。

| 计数器 | 默认流水线的实测与解读 |
| --- | --- |
| I-cache 命中与缺失延迟 | 全程命中率 **95.69%**，命中 **1 周期**，缺失平均 **65.42 周期**。减少补行次数对缩短取指等待最有效。 |
| IFU 与 MEM 等待 | 正文中 IFU 等响应 **1,689,539 周期（40.7%）**，MEM 等事务完成 **2,194,537 周期（52.9%）**。其中 **508,806 周期**重叠，两项占比不能直接相加。 |
| LSU 请求与响应延迟 | 正文 SDRAM load 平均 **38.27 周期**，从请求到握手 **8.71 周期**，握手后到数据返回 **29.56 周期**。两段计数分别反映取数前的排队与握手成本，以及响应路径的延迟。 |

[计数器实现](npc/csrc/perf.cpp)

基于计数结果，对同一镜像扫描 I-cache 的行数和行大小。以下为从调用 `main()` 到退出的 RTL 仿真结果，各配置均通过 DiffTest。

| I-cache 配置 | 正文缺失次数 | 正文周期 | IPC | 相对默认配置节省周期 |
| --- | ---: | ---: | ---: | ---: |
| 16 行 × 16 B（默认） | 26,837 | 4,147,963 | 0.129 | — |
| 32 行 × 16 B | 11,217 | 3,135,549 | 0.171 | 24.4% |
| 16 行 × 32 B | 7,363 | 3,211,632 | 0.167 | 22.6% |
| 64 行 × 16 B | 3,786 | 2,604,578 | 0.206 | **37.2%** |

同为 512 B，32 行 × 16 B 的配置用时更少。将行大小增至 32 B 虽会降低缺失次数，平均补行延迟也从约 67 周期增至 112 周期。离线 `cachesim` 用退休 PC 扫描缓存参数，包含冲刷取指的周期成本由 RTL 仿真测量。`branchsim` 用分支机器码和后继 PC 评估 BTFN，在默认配置的正文中预测正确 **83,382 / 106,396** 次，准确率 **78.37%**。 [缓存回放](cachesim/cachesim.py) · [分支预测回放](branchsim/branchsim.py)

## Nangate45 综合与静态时序分析

使用 Yosys 进行标准单元映射，经 iEDA iSTA 做布局前静态时序分析。报表使用 Nangate45 典型工艺角（1.10 V、25 °C）、默认 16 行 × 16 B I-cache 和 500 MHz 目标时钟。两份网表均通过 Yosys 映射检查。

| 顶层 | 映射标准单元 | 标准单元面积 | 500 MHz setup WNS |
| --- | ---: | ---: | ---: |
| NPC 子系统 `ysyx_23112027` | 16,366 | **0.03348 mm²** | **+0.430 ns** |
| 芯片侧 SoC `ysyxSoCASIC` | 222,606 | **0.52258 mm²** | **−2,132.577 ns** |

- **NPC 时序**。对同一份网表扫描时钟约束，636 MHz 通过，638 MHz 出现 setup 违例，估算上限约 **636.8 MHz**。最差路径从 ID 的指令位经转发选择、分支判定和取指握手，达到 I-cache 补行计数寄存器。这是典型角下、理想时钟且未提取布线寄生的布局前结果。
- **SoC 时序**。整颗 SoC 使用快速映射。8 KiB 片上 SRAM 展开成触发器，最差路径经过未经高扇出修复的 SRAM 读选择网络，扇出为 **8,192**。该网表未满足 500 MHz，结果定位了 SRAM 实现及高扇出问题。MROM 内容和 VGA 帧缓冲作为宏接口保留，其面积和内部时序未计入。

[综合与 STA 流程](https://github.com/OSCPU/yosys-sta)
