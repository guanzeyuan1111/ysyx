# RV32E Pipeline and SoC Integration · YSYX Workbench

[简体中文](README.md) · **English**

A processor project spanning **Verilog microarchitecture, SoC integration, differential verification, performance analysis, and standard-cell synthesis**. The original multicycle NPC was developed into a five-stage, in-order RV32E pipeline and integrated with ysyxSoC. AbstractMachine boots from Flash and runs bare-metal workloads in SDRAM. [One Student, One Chip curriculum](https://ysyx.oscc.cc/docs/)

## Processor design

```mermaid
flowchart LR
    IF["IF · Fetch buffer / I-cache"] --> ID["ID · Decode / Branch resolution"]
    ID --> EX["EX · ALU / Address generation"]
    EX --> MEM["MEM · LSU"]
    MEM --> WB["WB · Writeback / Retirement"]
    WB -.->|Retirement events| REF["Verilator / NEMU DiffTest"]
    ID -.->|Branch redirect| IF
    IF <-->|Cache refill| AXI["Shared AXI interconnect"]
    MEM <-->|Single-beat load / store| AXI
    AXI <--> SOC["Flash / SRAM / SDRAM / MMIO"]
```

- **Pipeline and hazards.** Stage-level `valid/allowin` handshakes propagate backpressure. ID selects the youngest matching producer in EX, MEM, or WB and stalls when a dependent load is still outstanding. ID resolves branches, and redirects discard wrong-path fetch results. [Pipeline control](npc/vsrc/core.v) · [Decoder](npc/vsrc/decode.v)
- **AXI access and exceptions.** The IFU drains outstanding refills, and the shared read port holds its arbitration grant for an issued request. The LSU waits for read or write responses before advancing. WB applies synchronous traps and CSR updates. After older stores complete, `fence.i` flushes younger instructions, invalidates the I-cache, and restarts fetch. [IFU](npc/vsrc/ifu.v) · [LSU](npc/vsrc/lsu.v) · [AXI arbitration](npc/vsrc/xbar.v)
- **System integration.** The default direct-mapped I-cache has 16 lines of 16 B. SDRAM refills use four-beat AXI bursts. The AM boot chain starts in Flash at `0x30000000` and uses an SRAM stage to copy the program to SDRAM at `0xa0000000`. The repository also includes the RT-Thread AbstractMachine BSP. [SoC CPU interface](npc/vsrc/ysyx_23112027.v) · [I-cache](npc/vsrc/icache.v) · [RT-Thread BSP](rt-thread-am/bsp/abstract-machine/)

## Verification

| Method | Coverage and result |
| --- | --- |
| **Instruction-level DiffTest** | The Verilator harness sends retirement events to the NEMU reference. It checks the current PC and compares the next PC and general-purpose registers. MMIO and cycle-counter CSR accesses resynchronize the reference from the retired state. |
| **Directed assembly tests** | Cover forwarding priority, variable-latency load-use dependencies, branch flushes, byte and halfword accesses, precise traps, `mret`, and self-modifying code. Deliberately disabling the `fence.i` pipeline flush made DiffTest catch execution of a stale instruction. |
| **System regression** | 37 CPU tests, an AM `yield` trap-and-return test, and MicroBench `test` in SDRAM passed with DiffTest enabled. Directed tests also passed with I-cache disabled or forwarding disabled. |

[DiffTest implementation](npc/csrc/difftest.cpp) · [Retirement interface](npc/csrc/trace.cpp) · [Directed pipeline test](npc/tests/jyd-pipeline.S)

## Performance counters and cache trade-offs

With the same MicroBench `test` image, the default pipeline retired **583,805** instructions in **10,431,062** simulated cycles from reset to exit, for an IPC of **0.056**. From the call to `main()` through exit, it took **4,147,963** cycles at **0.129 IPC**. The pipeline used **5.8%** fewer cycles in the benchmark body and **2.9%** fewer end to end than the multicycle baseline (`ea794db`). The full run includes about 6.3 million startup cycles in both designs, dominated by word-by-word Flash image copying.

| Counter | Default pipeline measurement and interpretation |
| --- | --- |
| I-cache hits and miss latency | The full run had a **95.69%** hit rate, a **1-cycle** hit latency, and a **65.42-cycle** average miss latency. Refill frequency was the main lever for reducing fetch wait. |
| IFU and MEM waits | In the benchmark body, the IFU waited **1,689,539 cycles (40.7%)** for fetch responses and MEM waited **2,194,537 cycles (52.9%)** for transactions. The two counters overlap for **508,806 cycles**. |
| LSU request and response latency | An SDRAM load averaged **38.27 cycles** in the benchmark body, with **8.71 cycles** through the request handshake and **29.56 cycles** from acceptance to data response. The split separates pre-acceptance queuing and handshake cost from response-path latency. |

[Performance counters](npc/csrc/perf.cpp)

An RTL sweep varied I-cache line count and size while keeping the benchmark image fixed. The results cover the call to `main()` through exit. Every configuration passed DiffTest.

| I-cache configuration | Body misses | Body cycles | IPC | Cycle reduction vs. default |
| --- | ---: | ---: | ---: | ---: |
| 16 lines × 16 B (default) | 26,837 | 4,147,963 | 0.129 | — |
| 32 lines × 16 B | 11,217 | 3,135,549 | 0.171 | 24.4% |
| 16 lines × 32 B | 7,363 | 3,211,632 | 0.167 | 22.6% |
| 64 lines × 16 B | 3,786 | 2,604,578 | 0.206 | **37.2%** |

At the same 512 B capacity, 32 lines × 16 B took fewer cycles. The 32 B lines missed less often but increased average refill latency from about 67 to 112 cycles. The offline `cachesim` tool sweeps cache geometries on retired PCs. RTL simulation measures cycle costs, including discarded fetches. The `branchsim` tool uses branch encodings and successor PCs to evaluate Backward Taken, Forward Not Taken (BTFN). On the default benchmark body it predicted **83,382 / 106,396** branches correctly, for **78.37%** accuracy. [Cache replay](cachesim/cachesim.py) · [Branch prediction replay](branchsim/branchsim.py)

## Nangate45 synthesis and static timing

Yosys mapped both designs to standard cells, and iEDA iSTA performed pre-layout timing analysis. The reports use the Nangate45 typical corner (1.10 V, 25 °C), the default 16-line × 16 B I-cache, and a 500 MHz target clock. Both netlists passed the Yosys mapped-design check.

| Top level | Mapped standard cells | Standard-cell area | Setup WNS at 500 MHz |
| --- | ---: | ---: | ---: |
| NPC subsystem `ysyx_23112027` | 16,366 | **0.03348 mm²** | **+0.430 ns** |
| Chip-side SoC `ysyxSoCASIC` | 222,606 | **0.52258 mm²** | **−2,132.577 ns** |

- **NPC timing.** A clock-constraint sweep on the same netlist passed at 636 MHz and failed at 638 MHz, giving an estimated limit of **636.8 MHz**. The worst path starts at an ID instruction bit and reaches the I-cache refill counter through forwarding, branch resolution, and the fetch handshake. This is a typical-corner, ideal-clock estimate made before routing parasitics are extracted.
- **SoC timing.** The full SoC used fast mapping. The 8 KiB on-chip SRAM was mapped to flip-flops, and the worst path crossed an unbuffered SRAM read-select network with a fanout of **8,192**. This netlist missed the 500 MHz target and exposed the SRAM implementation and high-fanout network as timing issues. MROM contents and the VGA framebuffer were kept as macro interfaces. The reported area and internal timing exclude both macros.

[Synthesis and STA flow](https://github.com/OSCPU/yosys-sta)
