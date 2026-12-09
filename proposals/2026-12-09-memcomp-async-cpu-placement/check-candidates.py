#!/usr/bin/env python3
"""Check candidate patches independently without changing a kernel tree.

Run: python3 check-candidates.py /path/to/kernel/common
Requires git and Python 3. Copies only the affected source files to temporary
directories; does not build, boot, modify the original tree, or apply to main.
"""
import argparse
import hashlib
import pathlib
import re
import shutil
import subprocess
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent
ALLOWED = {"mm/memcomp.c", "mm/vmscan.c"}


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def apply(cwd, patch, *flags):
    return subprocess.run(
        ["git", "apply", *flags, str(patch)],
        cwd=cwd, text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE
    )


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("kernel", type=pathlib.Path)
    args = ap.parse_args()
    kernel = args.kernel.resolve()
    patches = sorted(ROOT.glob("000[1-9]-*.patch"))
    if not patches:
        ap.error("no candidate patches found")
    for name in sorted(ALLOWED):
        path = kernel / name
        if not path.is_file():
            ap.error("missing kernel source: " + str(path))
        print("BASE", name, sha(path))
    failed = 0
    for patch in patches:
        touched = set(re.findall(r"^diff --git a/(\S+) b/\S+$",
                                 patch.read_text(), re.M))
        if not touched or not touched <= ALLOWED:
            print("UNSUPPORTED", patch.name, touched)
            failed += 1
            continue
        with tempfile.TemporaryDirectory(prefix="memcomp-candidate-") as d:
            tmp = pathlib.Path(d)
            for name in touched:
                dst = tmp / name
                dst.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(kernel / name, dst)
            checks = [
                ("forward check", ("--check",)),
                ("forward apply", ()),
                ("reverse check", ("--reverse", "--check")),
                ("reverse apply", ("--reverse",)),
            ]
            for label, flags in checks:
                res = apply(tmp, patch, *flags)
                if res.returncode:
                    print("FAIL", patch.name, label, res.stderr.strip())
                    failed += 1
                    break
            else:
                if any(sha(tmp / name) != sha(kernel / name)
                       for name in touched):
                    print("FAIL", patch.name, "round-trip hash mismatch")
                    failed += 1
                else:
                    print("PASS", patch.name, "independent apply/reverse")
    print("Independent candidates:", len(patches), "failed:", failed)
    print("This is a source-context check, not a compilation or correctness test.")
    return int(bool(failed))


if __name__ == "__main__":
    raise SystemExit(main())
