# RV32 Pipeline and SoC Integration · YSYX Workbench

[简体中文](README.md) · **English**

A processor design project for the One Student, One Chip curriculum. The original multicycle NPC was developed into a five-stage, in-order Verilog pipeline and integrated with ysyxSoC. The current target is RV32E / ILP32E. AbstractMachine boots from Flash and runs programs in SDRAM, supporting bare-metal applications. RT-Thread uses the same boot path and reached its serial **MSH** shell in NPC simulation. [YSYX curriculum](https://ysyx.oscc.cc/docs/)

## Repository layout

| Directory | Contents |
| --- | --- |
| [`npc/vsrc/`](npc/vsrc/) | Processor, I-cache, LSU, AXI arbitration, and CLINT RTL. |
| [`npc/csrc/`](npc/csrc/) · [`npc/tests/`](npc/tests/) | Verilator simulation, DiffTest, instruction tracing, performance counters, and directed pipeline tests. |
| [`nemu/`](nemu/) | RISC-V interpreter used as the NPC DiffTest reference. |
| [`abstract-machine/`](abstract-machine/) | Bare-metal runtime, trap and device interfaces, and the ysyxSoC Flash boot and SDRAM link layouts. |
| [`rt-thread-am/`](rt-thread-am/bsp/abstract-machine/) | RT-Thread BSP for AbstractMachine, including context switching and a UART console. |
| [`cachesim/`](cachesim/) · [`branchsim/`](branchsim/) | Trace-driven I-cache configuration sweeps and offline branch prediction evaluation. |
| `am-kernels/` | Separate checkout of AM tests and benchmarks, including CPU tests, AM API tests, and MicroBench. |
| `ysyxSoC/` · `nvboard/` · `fceux-am/` | Separate checkouts for the SoC interconnect and peripherals, virtual board, and an AM application. |

## Processor design

```mermaid
flowchart LR
    IF["IF · Fetch / I-cache"] --> ID["ID · Decode / Branch resolution"]
    ID --> EX["EX · ALU / Address generation"]
    EX --> MEM["MEM · LSU"]
    MEM --> WB["WB · Writeback / Retirement"]
    EX -.-> FWD["Forwarding · Select youngest producer"]
    MEM -.-> FWD
    WB -.-> FWD
    FWD -.-> ID
    ID -.->|Branch redirect| IF
    IF <-->|Cache refill| AXI["Shared AXI read port"]
    MEM <-->|Load requests| AXI
```

- **Forwarding resolves RAW data hazards.** For each source operand, ID selects the youngest matching producer and forwards an available result from EX, MEM, or WB. When the result is still pending from an older load, issue stalls and stage handshakes propagate backpressure. [Pipeline control](npc/vsrc/core.v)
- **Variable latency and control hazards.** The IFU fetches sequentially. ID resolves branches and redirects fetch, and the IFU drains outstanding AXI responses before discarding wrong-path instructions. The LSU holds one load or store until its response. WB handles precise synchronous traps. `fence.i` waits for older stores, flushes younger instructions, invalidates the I-cache, and restarts fetch. [Decoder](npc/vsrc/decode.v) · [IFU](npc/vsrc/ifu.v) · [LSU](npc/vsrc/lsu.v) · [AXI arbitration](npc/vsrc/xbar.v)

## Verification

- **DiffTest.** The Verilator harness steps NEMU on NPC retirement, aligns the current PC, and checks the next PC and general-purpose registers. MMIO and cycle-counter CSR accesses resynchronize the reference from the retired state. Directed tests cover forwarding priority, load-use hazards, branch flushes, narrow accesses, traps, and `mret`. A self-modifying-code test exercises `fence.i`. [DiffTest implementation](npc/csrc/difftest.cpp) · [Directed tests](npc/tests/jyd-pipeline.S)
- **am-kernels.** The `cpu-tests` suite checks observable instruction and memory behavior. `am-tests` covers AM devices and runtime integration, while `alu-tests` and `klib-tests` focus on the ALU and basic library functions. Verified runs include 37 CPU tests, AM UART output and `yield` trap returns, and all 10 MicroBench `test` workloads booted from Flash and executed in SDRAM.

## Performance counters and optimization

The simulator records cycles, retired instructions, and IPC, alongside I-cache hits and refills, IFU waits, RAW stalls, and LSU request-to-response latency. These stage-level events help identify whether the pipeline is waiting for instructions, operands, or memory. Stages can wait concurrently, so their counts can overlap. [Performance counters](npc/csrc/perf.cpp)

**The memory system is the primary bottleneck.** From reset, copying the image word by word from Flash takes a large share of the run. During the MicroBench body, I-cache refills and SDRAM load/store latency still constrain throughput, and IFU and LSU share the external AXI read port. Growing the I-cache from **256 B** to **1 KiB** reduced simulated cycles in the MicroBench `test` body by **37.2%**.

| Tool | Validation result |
| --- | --- |
| [`cachesim`](cachesim/cachesim.py) | Replays retired PCs across I-cache configurations. On a multicycle RTL baseline with a **64 B direct-mapped cache and 4 B lines**, the hit, miss, bypass, and instruction counters **all matched RTL**. The current pipeline also counts discarded requests in its IFU counters, and offline replay is used to compare cache configurations. |
| [`branchsim`](branchsim/branchsim.py) | Evaluates BTFN using conditional branch encodings and successor PCs. Accuracy on MicroBench `test` was **79.87%** for the full run and **78.37%** for the benchmark body. |

## NPC synthesis and timing

Yosys and iEDA iSTA were used to synthesize and analyze the **`ysyx_23112027` NPC subsystem** at the Nangate45 typical corner (1.10 V, 25 °C). The netlist uses the default **16-line × 16 B** I-cache.

| Metric | Result |
| --- | ---: |
| Mapped standard cells | 16,366 |
| Standard-cell area | **0.03348 mm²** |
| Setup WNS at 500 MHz | **+0.430 ns** |
| Estimated pre-layout frequency limit | **About 636.8 MHz** |

The worst path runs from an ID instruction register through forwarding, branch resolution, and the fetch handshake to the I-cache refill counter. The frequency estimate comes from a clock-constraint sweep on the same synthesized netlist using ideal clocks and a pre-layout timing model. [Synthesis and STA flow](https://github.com/OSCPU/yosys-sta)
