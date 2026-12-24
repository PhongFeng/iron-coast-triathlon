"""Check a completed Godot test log or smitharness-tool godot-verify report."""

import argparse
import json
import re
import sys
from pathlib import Path

DIAGNOSTIC = re.compile(
    r"ERROR:|\bERROR\b|resources? still in use|ObjectDB instances? (?:were )?leaked at exit"
    r"|Leaked instance:|RID allocations? .*leaked",
    re.IGNORECASE,
)
MARKER = "SMITHARNESS_TESTS_JSON:"


def check(log, exit_code, expected):
    if exit_code:
        raise ValueError(f"process exited with status {exit_code}")
    for line in log.splitlines():
        if DIAGNOSTIC.search(line):
            raise ValueError(line.strip())

    if MARKER in log:
        summary = json.loads(log.rsplit(MARKER, 1)[1].splitlines()[0])
    else:
        report = json.loads(log)
        if report.get("passed") is not True or report.get("errors"):
            raise ValueError("verification failed")
        summary = report.get("test_details", report)

    total = summary.get("total")
    if summary.get("passed") is not True or not isinstance(total, int) or total < 1:
        raise ValueError("missing or failing test summary")
    if expected is not None and total != expected:
        raise ValueError(f"expected {expected} tests, got {total}")
    cases = summary.get("cases")
    if cases is not None and (len(cases) != total or any(c.get("passed") is not True for c in cases)):
        raise ValueError("incomplete or failed cases")
    return total


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path, help="combined stdout and stderr through termination")
    parser.add_argument("--exit-code", type=int, default=0)
    parser.add_argument("--expected", type=int)
    args = parser.parse_args()
    try:
        total = check(args.log.read_text(errors="replace"), args.exit_code, args.expected)
    except (OSError, ValueError, IndexError, TypeError, AttributeError) as exc:
        print(f"{args.log}: {exc}", file=sys.stderr)
        return 1
    print(f"{args.log}: {total} passed, clean shutdown")
    return 0


if __name__ == "__main__":
    sys.exit(main())
