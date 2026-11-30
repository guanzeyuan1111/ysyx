import argparse
from collections import Counter
from pathlib import Path
import re
import sys
from tempfile import NamedTemporaryFile


MASK32 = 0xFFFFFFFF

# Match both NPC formats. UART output can precede an itrace record.
ITRACE = re.compile(
    rb"0x([0-9a-fA-F]{8}): (?:(?P<word>[0-9a-fA-F]{8})\s*$"
    rb"|(?P<bytes>(?:[0-9a-fA-F]{2} ){3}[0-9a-fA-F]{2})  )"
)
HEX32 = re.compile(r"0x[0-9a-fA-F]{8}")


def is_branch(inst):
    # RV32 conditional branches use opcode 0x63. funct3 010 and 011 are reserved.
    return (inst & 0x7F) == 0x63 and ((inst >> 12) & 7) not in (2, 3)


def branch_offset(inst):
    offset = (
        ((inst >> 31) & 1) << 12
        | ((inst >> 7) & 1) << 11
        | ((inst >> 25) & 0x3F) << 5
        | ((inst >> 8) & 0xF) << 1
    )
    return offset - 0x2000 if offset & 0x1000 else offset


def extract(source, output):
    if source.resolve() == output.resolve():
        raise ValueError("input and output must be different files")
    instructions = branches = exceptions = 0
    committed = None
    with NamedTemporaryFile(dir=output.parent, delete=False) as trace:
        temporary = Path(trace.name)

    try:
        with source.open("rb") as log, temporary.open("w", encoding="ascii") as trace:
            for line in log:
                if line.startswith(b"  Dynamic instructions committed:"):
                    committed = int(line.split(b":", 1)[1])
                if line.startswith(b"  Synchronous exceptions:"):
                    exceptions = int(line.split(b":", 1)[1])
                for match in ITRACE.finditer(line):
                    pc = int(match[1], 16)
                    word = match["word"] or match["bytes"].replace(b" ", b"")
                    inst = int(word, 16)
                    instructions += 1
                    if is_branch(inst):
                        branches += 1
                        trace.write(f"0x{pc:08x} 0x{inst:08x}\n")
                    else:
                        trace.write(f"0x{pc:08x}\n")
            if not instructions:
                raise ValueError(f"no NPC itrace entries in {source}")
            if committed is not None and instructions != committed + exceptions:
                raise ValueError(
                    f"itrace contains {instructions} entries, NPC reported "
                    f"{committed} commits and {exceptions} exceptions"
                )
        temporary.replace(output)
    finally:
        temporary.unlink(missing_ok=True)
    print(f"Extracted {instructions:,} PCs and {branches:,} conditional branches to {output}")


def read_trace(path):
    with path.open(encoding="ascii") as trace:
        for line_number, line in enumerate(trace, 1):
            fields = line.split()
            if len(fields) not in (1, 2) or any(not HEX32.fullmatch(word) for word in fields):
                raise ValueError(f"{path}:{line_number}: expected PC and optional branch word")
            pc = int(fields[0], 16)
            inst = int(fields[1], 16) if len(fields) == 2 else None
            if inst is not None and not is_branch(inst):
                raise ValueError(f"{path}:{line_number}: instruction is not a conditional branch")
            yield pc, inst


def simulate(path, start_pc):
    # Track each dynamic branch until its successor PC is available.
    started = start_pc is None
    previous = None
    instructions = 0
    stats = Counter()
    for pc, inst in read_trace(path):
        if pc == start_pc:
            started = True
        if not started:
            continue
        instructions += 1
        if previous is not None and previous[1] is not None:
            branch_pc, branch_inst = previous
            offset = branch_offset(branch_inst)
            target = (branch_pc + offset) & MASK32
            fallthrough = (branch_pc + 4) & MASK32
            stats["branches"] += 1
            if target == fallthrough:
                stats["ambiguous"] += 1
            elif pc == target or pc == fallthrough:
                taken = pc == target
                predicted_taken = offset < 0
                direction = "backward" if predicted_taken else "forward_or_zero"
                stats["scored"] += 1
                stats["taken"] += taken
                stats[direction] += 1
                stats["correct"] += taken == predicted_taken
                stats[direction + "_correct"] += taken == predicted_taken
            else:
                stats["unexpected_successor"] += 1
        previous = (pc, inst)
    if not instructions:
        message = f"PC 0x{start_pc:08x} was not found" if start_pc is not None else "trace is empty"
        raise ValueError(f"{path}: {message}")
    if previous[1] is not None:
        stats["branches"] += 1
        stats["no_successor"] += 1
    return instructions, stats


def report(instructions, stats, start_pc):
    scope = "full trace" if start_pc is None else f"from PC 0x{start_pc:08x}"
    print(f"BTFN ({scope})")
    print(f"  Dynamic instructions: {instructions:,}")
    print(f"  Conditional branches: {stats['branches']:,}")
    print(f"  Scored: {stats['scored']:,} (taken {stats['taken']:,}, "
          f"not taken {stats['scored'] - stats['taken']:,})")
    for key, label in (("scored", "Overall"), ("backward", "Backward"),
                       ("forward_or_zero", "Forward or zero offset")):
        total = stats[key]
        correct = stats["correct" if key == "scored" else key + "_correct"]
        accuracy = f"{correct / total:.2%}" if total else "n/a"
        print(f"  {label}: {correct:,}/{total:,} correct ({accuracy})")
    print(f"  Unscored: {stats['ambiguous']:,} target equals fall-through, "
          f"{stats['unexpected_successor']:,} unexpected successor, "
          f"{stats['no_successor']:,} missing successor")


def main():
    parser = argparse.ArgumentParser(description="Extract NPC itrace and simulate BTFN")
    commands = parser.add_subparsers(dest="command", required=True)
    extract_args = commands.add_parser("extract", help="save dynamic PCs and conditional branch words")
    extract_args.add_argument("source", type=Path)
    extract_args.add_argument("output", type=Path)
    simulate_args = commands.add_parser("simulate", help="score BTFN from observed successor PCs")
    simulate_args.add_argument("trace", type=Path)
    simulate_args.add_argument("--start-pc", type=lambda pc: int(pc, 0))
    args = parser.parse_args()
    try:
        if args.command == "extract":
            extract(args.source, args.output)
        else:
            instructions, stats = simulate(args.trace, args.start_pc)
            report(instructions, stats, args.start_pc)
    except (OSError, ValueError) as error:
        parser.exit(1, f"branchsim: {error}\n")


if __name__ == "__main__":
    main()
