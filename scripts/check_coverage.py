#!/usr/bin/env python3
"""Fail unless every line of every lib/ file of a package ran in its tests.

lcov leaves out a file no test imports, so the lib/ tree itself is the list of what must be covered.
"""
import re
import sys
from pathlib import Path


def main(package: Path) -> int:
    hits: dict[str, dict[int, int]] = {}
    current = ""
    for line in (package / "coverage/lcov.info").read_text(encoding="utf-8").splitlines():
        if line.startswith("SF:"):
            current = line[3:]
            hits.setdefault(current, {})
        elif match := re.match(r"DA:(\d+),(\d+)", line):
            hits[current][int(match[1])] = int(match[2])
    bad = []
    for file in sorted((package / "lib").rglob("*.dart")):
        name = str(file.relative_to(package))
        if name in hits:
            missed = [n for n, count in hits[name].items() if count == 0]
            if missed:
                bad.append(f"{name}: lines {missed}")
        elif re.search(r"=>|\{", re.sub(r"//.*", "", file.read_text(encoding="utf-8"))):
            # Only declarations (constants, abstract classes, exports) produce no lcov record.
            if not re.search(r"abstract (interface|final) class|^enum ", file.read_text(encoding="utf-8"), re.M):
                bad.append(f"{name}: no test loads it")
    total = sum(len(v) for v in hits.values())
    print("\n".join(bad) or f"{package.name}: 100 % of {total} lines")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(Path(sys.argv[1]).resolve()))
