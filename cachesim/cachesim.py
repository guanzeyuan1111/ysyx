import argparse
from array import array
import bz2
import csv
from concurrent.futures import ProcessPoolExecutor
from itertools import product
import math
from pathlib import Path
import re
import struct
import sys
from tempfile import NamedTemporaryFile


WORD_BYTES = 4
DEFAULT_BLOCK_BYTES = 4 * WORD_BYTES
FLASH_BASE, FLASH_END = 0x30000000, 0x40000000
SDRAM_BASE, SDRAM_END = 0xA0000000, 0xA2000000
MAGIC = b"NPCPC1\n"
RUN = struct.Struct("<II")
# UART output may precede a trace entry on the same line. Also accept ITRACE
# output that falls back to a raw instruction word when Capstone is absent.
ITRACE = re.compile(rb"0x([0-9a-fA-F]{8}): (?:[0-9a-fA-F]{8}\s*$|(?:[0-9a-fA-F]{2} ){3}[0-9a-fA-F]{2}  )")


def compress_trace(source, output):
    if source.resolve() == output.resolve():
        raise ValueError("trace input and output must be different files")
    with NamedTemporaryFile(dir=output.parent, delete=False) as temporary:
        temporary_path = Path(temporary.name)
    try:
        with source.open("rb") as log, bz2.open(temporary_path, "wb") as compressed:
            compressed.write(MAGIC)
            start, count, instructions, runs = 0, 0, 0, 0
            committed = None
            for line in log:
                if line.startswith(b"  Dynamic instructions committed: "):
                    committed = int(line.split(b":", 1)[1])
                for entry in ITRACE.finditer(line):
                    pc = int(entry[1], 16)
                    instructions += 1
                    if count and pc == start + WORD_BYTES * count:
                        count += 1
                    else:
                        if count:
                            compressed.write(RUN.pack(start, count))
                            runs += 1
                        start, count = pc, 1
            if not count:
                raise ValueError(f"no NPC ITRACE entries in {source}")
            if committed is not None and committed != instructions:
                raise ValueError(f"ITRACE contains {instructions} PCs, NPC committed {committed} instructions")
            compressed.write(RUN.pack(start, count))
            runs += 1
        temporary_path.replace(output)
    finally:
        temporary_path.unlink(missing_ok=True)
    print(f"{instructions:,} PCs in {runs:,} sequential runs, {output.stat().st_size:,} compressed bytes")


def read_runs(path):
    with bz2.open(path, "rb") as trace:
        if trace.read(len(MAGIC)) != MAGIC:
            raise ValueError(f"{path}: unknown PC trace format")
        while chunk := trace.read(RUN.size * 4096):
            if len(chunk) % RUN.size:
                raise ValueError(f"{path}: incomplete PC run")
            for pc, count in RUN.iter_unpack(chunk):
                if not count or pc + WORD_BYTES * (count - 1) > 0xFFFFFFFF:
                    raise ValueError(f"{path}: invalid PC run")
                yield pc, count


def power_of_two(number):
    return number > 0 and number & (number - 1) == 0


def geometry(capacity, ways, block_bytes):
    if not power_of_two(block_bytes) or not WORD_BYTES <= block_bytes <= SDRAM_END - SDRAM_BASE:
        raise ValueError("block size must be a power of two between 4 B and 32 MiB")
    per_set = block_bytes * ways
    if ways <= 0 or capacity % per_set or not power_of_two(capacity // per_set):
        raise ValueError("capacity must equal block size × ways × a positive power-of-two set count")
    return capacity // per_set


def simulate(runs, capacity, ways, block_bytes, word_read_cycles=None):
    set_count = geometry(capacity, ways, block_bytes)
    sets = [[] for _ in range(set_count)]
    hits = bypasses = flash_misses = sdram_misses = 0
    for pc, remaining in runs:
        if pc % WORD_BYTES:
            bypasses += remaining
            continue
        while remaining:
            block, offset = divmod(pc, block_bytes)
            count = min(remaining, (block_bytes - offset) // WORD_BYTES)
            if FLASH_BASE <= pc < FLASH_END or SDRAM_BASE <= pc < SDRAM_END:
                lines = sets[block % set_count]
                if block in lines:
                    hits += count
                    lines.remove(block)
                else:
                    # The first word fills the block. Further words in this run hit it.
                    hits += count - 1
                    flash_misses += int(pc < FLASH_END)
                    sdram_misses += int(pc >= SDRAM_BASE)
                    if len(lines) == ways:
                        del lines[0]
                lines.append(block)
            else:
                bypasses += count
            remaining -= count
            pc += WORD_BYTES * count

    misses = flash_misses + sdram_misses
    result = dict(capacity_bytes=capacity, ways=ways, block_bytes=block_bytes, sets=set_count,
                  fetches=hits + misses + bypasses, hits=hits, misses=misses, bypasses=bypasses,
                  flash_misses=flash_misses, sdram_misses=sdram_misses,
                  hit_rate=round(hits / (hits + misses), 6) if hits + misses else None)
    if word_read_cycles is not None:
        # Serial 32-bit reads. The first read starts in the lookup cycle.
        penalty = (block_bytes // WORD_BYTES) * word_read_cycles - 1
        result.update(estimated_miss_penalty=round(penalty, 6),
                      estimated_tmt_cycles=round(misses * penalty, 6))
    return result


def check_npc(result, log_path):
    labels = {b"  Hits": "hits", b"  Misses": "misses", b"  Bypasses": "bypasses",
              b"  Dynamic instructions committed": "fetches"}
    with log_path.open("rb") as log:
        for line in log:
            if not line.startswith(b"  "):
                continue
            label, _, value = line.partition(b":")
            if label in labels:
                actual, expected = result[labels.pop(label)], int(value)
                if actual != expected:
                    raise ValueError(f"{label.strip().decode()}: cachesim {actual} != NPC {expected}")
                if not labels:
                    break
    if labels:
        raise ValueError(f"{log_path}: missing NPC counters {', '.join(labels.values())}")
    print("PASS: hits, misses, bypasses and fetches match NPC", file=sys.stderr)


def load_worker(trace):
    global worker_runs
    worker_runs = array("I")
    for pair in read_runs(trace):
        worker_runs.extend(pair)


def evaluate(config):
    records = iter(worker_runs)
    return simulate(zip(records, records), *config)


def print_csv(results):
    results = iter(results)
    first = next(results)
    writer = csv.DictWriter(sys.stdout, fieldnames=list(first), lineterminator="\n")
    writer.writeheader()
    writer.writerow(first)
    writer.writerows(results)


def read_cycles(text):
    value = float(text)
    if not math.isfinite(value) or value < 1:
        raise argparse.ArgumentTypeError("word read latency must be finite and at least one cycle")
    return value


def main():
    parser = argparse.ArgumentParser(description="Compress and replay NPC instruction PCs.")
    commands = parser.add_subparsers(dest="command", required=True)
    compress = commands.add_parser("compress", help="extract PCs from an NPC ITRACE log and compress")
    compress.add_argument("log", type=Path)
    compress.add_argument("output", type=Path)
    single = commands.add_parser("simulate", help="replay one cache configuration")
    sweep = commands.add_parser("sweep", help="replay a grid of cache configurations on multiple cores")
    for command in (single, sweep):
        command.add_argument("trace", type=Path)
        command.add_argument("--word-read-cycles", type=read_cycles, help="serial 32-bit bus read latency for TMT")
    single.add_argument("--capacity", type=int, default=64)
    single.add_argument("--ways", type=int, default=1)
    single.add_argument("--block-bytes", type=int, default=DEFAULT_BLOCK_BYTES)
    single.add_argument("--npc-log", type=Path, help="compare results to counters in the NPC log")
    sweep.add_argument("--capacity", type=int, nargs="+", default=[64, 128, 256, 512])
    sweep.add_argument("--ways", type=int, nargs="+", default=[1, 2, 4])
    sweep.add_argument("--block-bytes", type=int, nargs="+", default=[DEFAULT_BLOCK_BYTES])
    sweep.add_argument("--jobs", type=int, default=4)
    args = parser.parse_args()

    try:
        if args.command == "compress":
            compress_trace(args.log, args.output)
        elif args.command == "simulate":
            result = simulate(read_runs(args.trace), args.capacity, args.ways,
                              args.block_bytes, args.word_read_cycles)
            print_csv([result])
            if args.npc_log:
                check_npc(result, args.npc_log)
        else:
            if args.jobs < 1:
                raise ValueError("--jobs must be positive")
            configs = list(product(args.capacity, args.ways, args.block_bytes, (args.word_read_cycles,)))
            for capacity, ways, block_bytes, _ in configs:
                geometry(capacity, ways, block_bytes)
            with ProcessPoolExecutor(max_workers=min(args.jobs, len(configs)),
                                     initializer=load_worker, initargs=(args.trace,)) as pool:
                print_csv(pool.map(evaluate, configs))
    except (OSError, ValueError, EOFError, RuntimeError) as error:
        parser.exit(1, f"cachesim: {error}\n")


if __name__ == "__main__":
    main()
