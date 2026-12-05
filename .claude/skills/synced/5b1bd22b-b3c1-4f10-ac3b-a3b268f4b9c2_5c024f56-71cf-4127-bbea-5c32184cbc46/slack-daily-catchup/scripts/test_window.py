#!/usr/bin/env python3
"""Tests for window.py. Run: python3 scripts/test_window.py (exit 0 = all pass)."""
import json
import subprocess
import sys
from pathlib import Path

SCRIPT = Path(__file__).with_name("window.py")

# (name, args, expected start_local, expected search_after_date) — written before running.
CASES = [
    ("weekday: Wed morning -> Tue 17:00", ["--now", "2026-11-18T09:00"], "2026-11-17T17:00:00-05:00", "2026-11-16"),
    ("Tuesday -> Mon 17:00",             ["--now", "2026-11-17T09:00"], "2026-11-16T17:00:00-05:00", "2026-11-15"),
    ("Monday (yesterday Sun) -> Fri",    ["--now", "2026-11-23T09:00"], "2026-11-20T17:00:00-05:00", "2026-11-19"),
    ("Sunday (yesterday Sat) -> Fri",    ["--now", "2026-11-22T12:00"], "2026-11-20T17:00:00-05:00", "2026-11-19"),
    ("Saturday (yesterday Fri) -> Fri",  ["--now", "2026-11-21T12:00"], "2026-11-20T17:00:00-05:00", "2026-11-19"),
    ("just after midnight Tue -> Mon",   ["--now", "2026-11-17T00:05"], "2026-11-16T17:00:00-05:00", "2026-11-15"),
    ("DST end: Mon after fall-back",     ["--now", "2026-11-02T09:00"], "2026-10-30T17:00:00-04:00", "2026-10-29"),
    ("DST start: Mon after spring-fwd",  ["--now", "2026-03-09T09:00"], "2026-03-06T17:00:00-05:00", "2026-03-05"),
    ("UTC input converted to Toronto",   ["--now", "2026-11-18T03:00+00:00"], "2026-11-16T17:00:00-05:00", "2026-11-15"),
]

# Controls: must fail with exit 2 and print nothing on stdout.
ERRORS = [
    ("bad tz",  ["--tz", "Mars/Olympus"]),
    ("bad now", ["--now", "yesterday"]),
]


def run(args):
    return subprocess.run([sys.executable, str(SCRIPT), *args], capture_output=True, text=True)


failed = 0
for name, args, start, after in CASES:
    r = run(args)
    out = json.loads(r.stdout) if r.returncode == 0 else {}
    ok = r.returncode == 0 and out.get("start_local") == start and out.get("search_after_date") == after
    print(("PASS " if ok else "FAIL ") + name + ("" if ok else f"  got {out or r.stderr.strip()}"))
    failed += not ok

for name, args in ERRORS:
    r = run(args)
    ok = r.returncode == 2 and r.stdout == "" and r.stderr.startswith("error:")
    print(("PASS " if ok else "FAIL ") + "control: " + name + ("" if ok else f"  rc={r.returncode} out={r.stdout!r}"))
    failed += not ok

sys.exit(1 if failed else 0)
