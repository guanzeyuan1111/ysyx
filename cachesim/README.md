# NPC I-cache 设计空间探索

从仓库根目录运行以下命令。它会用 NPC 跑 MicroBench `test`，开启 ITRACE 并关闭波形，压缩动态 PC 序列，然后用 4 个进程重放不同的缓存配置。需要已有的 NPC/AM 构建环境和 Python 3.8+，使用 Python 标准库。

```bash
make -C cachesim
```

结果保存在 `cachesim/build/test/`，其中 `npc-itrace.log` 保存原始日志，`pc-trace.bin.bz2` 保存压缩 PC 序列，`sweep.csv` 保存扫描结果。把 `SCALE=test` 改成 `SCALE=train` 可使用较大的输入。可用 `make -C cachesim trace` 重新采集、`make -C cachesim check` 校验、`make -C cachesim sweep` 重用已压缩的 trace。

压缩文件解开 bzip2 后以 `NPCPC1\n` 开头，其后是小端 `uint32_t` 对 `(起始 PC, 指令数)`。每段 PC 以 4 字节递增，保留完整的动态顺序。NPC 日志中有提交数时，压缩步骤会核对提取的 PC 条数。

模拟器按当前 NPC 的 Flash 和 SDRAM 取指白名单判断旁路。缓存初始全空，组内采用 LRU。默认块大小为 **16 B**，对应 32 位总线的四个字。扫描参数中的容量是数据容量，组数等于容量除以块大小和路数，组数须为正的 2 的幂。命中率的分母只包含可缓存访问，`hit_rate` 以 0 到 1 的小数表示。

```bash
make -C cachesim sweep JOBS=8 BLOCK_BYTES='4 16' CAPACITIES='64 128 256' WAYS='1 2 4'
```

`check` 使用现有 RTL 的 64 B、4 B 块、直接映射配置，对比同次运行的命中、缺失、旁路和提交数。扫描 16 B 块属于离线建模。可选的 `WORD_READ_CYCLES` 是一笔独立 32 位读的请求到响应周期数，传入后 CSV 会增加估算缺失代价和 TMT。模型假设首笔读在查表当拍发出，后续读串行，所以每次缺失的额外周期为 `块内字数 × WORD_READ_CYCLES - 1`。此模型对 Flash 和 SDRAM 使用相同的读延迟，TMT 用于比较该假设下的趋势。
