#!/usr/bin/env python3
"""Writes the benchmark test files into the given folder.

code-*.swift  FlaxEditor's own Swift sources, concatenated in a fixed order and repeated to the target size
text-*.txt    plain English-like prose made from a fixed word list with a fixed random seed
small.swift   the first 4 KB of the code corpus, for the launch test

The same commit always produces the same files.
"""
import random
import sys
from pathlib import Path

MB = 1024 * 1024
SIZES = {"1mb": 1 * MB, "10mb": 10 * MB, "50mb": 50 * MB}
WORDS = (
    "the of and to in is that it for was on are as with his they at be this from have or by one had not but what "
    "all were when we there can an your which their said if do will each about how up out them then she many some "
    "so these would other into has more her two like him see time could no make than first been its who now people "
    "my made over did down only way find use may water long little very after words called just where most know "
    "editor window document line column syntax theme highlight cursor selection project folder search replace"
).split()


def repeat_to(data: bytes, size: int) -> bytes:
    out = bytearray()
    while len(out) < size:
        out += data
    # Cut at a line break so the file ends on a whole line.
    cut = out.rfind(b"\n", 0, size) + 1
    return bytes(out[:cut])


def prose(size: int) -> bytes:
    rng = random.Random(42)
    lines = []
    total = 0
    while total < size:
        sentence = " ".join(rng.choice(WORDS) for _ in range(rng.randint(8, 18))).capitalize() + "."
        line = sentence if rng.random() < 0.7 else ""
        lines.append(line)
        total += len(line) + 1
    return repeat_to(("\n".join(lines) + "\n").encode(), size)


def main() -> None:
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "fixtures")
    out.mkdir(parents=True, exist_ok=True)
    root = Path(__file__).resolve().parent.parent
    sources = sorted(p for p in (root / "FlaxEditor").rglob("*.swift"))
    corpus = b"".join(p.read_bytes() for p in sources)
    (out / "small.swift").write_bytes(repeat_to(corpus, 4096))
    for name, size in SIZES.items():
        (out / f"code-{name}.swift").write_bytes(repeat_to(corpus, size))
        (out / f"text-{name}.txt").write_bytes(prose(size))
    for p in sorted(out.iterdir()):
        print(f"{p.name}\t{p.stat().st_size} bytes\t{sum(1 for _ in p.open('rb'))} lines")


if __name__ == "__main__":
    main()
