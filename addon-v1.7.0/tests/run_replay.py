#!/usr/bin/env python3
"""Build small policy-replay inputs and exercise the compiled controller."""

import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
HOST = ROOT / "bin" / "pulse-reclaim-host"
W2 = Path(
    "/mnt/c/Users/xutengfa/Documents/Codex/2026-11-18/nei/work/"
    "memcomp/performance/results/stage-r68-eff/O-w2-norm320/raw_extract.txt"
)


def block_map(text, path):
    result = {}
    pattern = re.compile(
        r"COMPARE_RAW_BEGIN monotonic_ns=(\d+) phase=w2_periodic_1s path="
        + re.escape(path)
        + r"\n(.*?)\nCOMPARE_RAW_END",
        re.S,
    )
    for match in pattern.finditer(text):
        result[int(match.group(1))] = match.group(2)
    return result


def parse_psi(body):
    some = re.search(r"^some avg10=([\d.]+)", body, re.M)
    full = re.search(r"^full avg10=([\d.]+)", body, re.M)
    return float(some.group(1)) if some else 0.0, float(full.group(1)) if full else 0.0


def actual_series():
    text = W2.read_text(errors="replace")
    meminfo = block_map(text, "/proc/meminfo")
    memory = block_map(text, "/proc/pressure/memory")
    cpu = block_map(text, "/proc/pressure/cpu")
    rows = []
    for ts, body in sorted(meminfo.items()):
        total = re.search(r"^MemTotal:\s+(\d+) kB", body, re.M)
        avail = re.search(r"^MemAvailable:\s+(\d+) kB", body, re.M)
        if not total or not avail:
            continue
        near = min(memory, key=lambda t: abs(t - ts))
        near_cpu = min(cpu, key=lambda t: abs(t - ts))
        psi_some, psi_full = parse_psi(memory[near])
        cpu_some, _ = parse_psi(cpu[near_cpu])
        rows.append(
            (
                ts // 1_000_000,
                int(avail.group(1)) * 100.0 / int(total.group(1)),
                psi_some,
                psi_full,
                cpu_some,
                1,
                10001,
                200,
                900,
                8,
            )
        )
    return rows


def write_csv(path, rows):
    with path.open("w") as handle:
        handle.write("# t_ms,avail_pct,psi_some,psi_full,cpu_some,screen,uid,anon_mb,adj,release_mb\n")
        for row in rows:
            handle.write(",".join(str(value) for value in row) + "\n")


def scenario(path, count, avail, psi, full, cpu, screen, adj, release, same_uid=False):
    rows = []
    for index in range(count):
        rows.append(
            (
                index * 1000,
                avail,
                psi,
                full,
                cpu,
                screen,
                10001 if same_uid else 10001 + index,
                200,
                adj,
                release,
            )
        )
    write_csv(path, rows)


def run(path):
    result = subprocess.run(
        [str(HOST), "--replay", str(path)],
        text=True,
        capture_output=True,
        check=True,
    )
    match = re.search(r"^actions=(\d+)$", result.stdout, re.M)
    return int(match.group(1)), result.stdout


def main():
    tests = ROOT / "tests"
    actual = tests / "replay-idle.csv"
    write_csv(actual, actual_series())
    scenario(tests / "replay-pressure.csv", 16, 7, 0.8, 0.1, 5, 1, 900, 8)
    scenario(tests / "replay-ineffective.csv", 8, 7, 0.8, 0.1, 5, 1, 900, 0,
             same_uid=True)
    scenario(tests / "replay-foreground.csv", 8, 7, 0.8, 0.1, 5, 1, 100, 8)
    scenario(tests / "replay-cpu.csv", 8, 7, 0.8, 0.1, 40, 1, 900, 8)
    scenario(tests / "replay-stop.csv", 8, 20, 0.05, 0.0, 5, 1, 900, 8)

    expected = {
        actual: 0,
        tests / "replay-pressure.csv": 8,
        tests / "replay-ineffective.csv": 1,
        tests / "replay-foreground.csv": 0,
        tests / "replay-cpu.csv": 0,
        tests / "replay-stop.csv": 0,
    }
    failures = 0
    for path, want in expected.items():
        got, output = run(path)
        status = "PASS" if got == want else "FAIL"
        print(f"{status} {path.name}: actions={got} expected={want}")
        if got != want:
            failures += 1
            print(output)
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
