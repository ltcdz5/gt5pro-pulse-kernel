#!/usr/bin/env python3
"""Rebuild the Pulse2 #70b boot images from the #70 release images.

Only the Android boot header command line is changed. The kernel payload,
ramdisk, AVB footer and every other byte stay untouched.
"""

import argparse
import hashlib
from pathlib import Path


FULL_IN = "5e7fd04b48b7ca74aeca05dc4cd7fa4907aed2ae39b39218c1aa78d8bc83a4fe"
FULL_OUT = "556861c8ac3d4c8d01813d8787277a0e04ca3b16e810d02c5e6e1771c3847101"
SMALL_IN = "2d3d8280e3083d958fd26b8c0ce15ba5b37c4ccfd653b95c298950be4384dba4"
SMALL_OUT = "8c9409787afc18c443861dee42a1f630dac461cee72f1033dac5d14d7d138f22"
IMAGE_SHA = "03c44cecbb58654191d475b7881690f40efaa941c8608143bce0d1f62c582681"

CMDLINE = b"memcomp.compressor=lz4 memcomp.codec_wait=1"
CMDLINE_OFFSET = 0x2C
CMDLINE_SIZE = 512
KERNEL_OFFSET = 4096
KERNEL_SIZE = 37_440_000


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def patch(src: Path, dst: Path, expected_in: str, expected_out: str,
          force: bool) -> None:
    if dst.exists() and not force:
        raise SystemExit(f"refusing to overwrite {dst}; pass --force")
    if sha256(src) != expected_in:
        raise SystemExit(f"input digest mismatch: {src}")
    data = bytearray(src.read_bytes())
    field = data[CMDLINE_OFFSET:CMDLINE_OFFSET + CMDLINE_SIZE]
    if len(field) != CMDLINE_SIZE or any(field):
        raise SystemExit(f"cmdline field is not empty: {src}")
    if len(CMDLINE) + 1 > CMDLINE_SIZE:
        raise SystemExit("cmdline does not fit the boot header")
    data[CMDLINE_OFFSET:CMDLINE_OFFSET + CMDLINE_SIZE] = (
        CMDLINE + b"\0" * (CMDLINE_SIZE - len(CMDLINE))
    )
    dst.write_bytes(data)
    if sha256(dst) != expected_out:
        raise SystemExit(f"output digest mismatch: {dst}")
    print(f"{dst}: {expected_out}")


def check_kernel(image: Path) -> None:
    if not image.exists():
        raise SystemExit(f"missing kernel image: {image}")
    data = image.read_bytes()
    if len(data) != KERNEL_SIZE or hashlib.sha256(data).hexdigest() != IMAGE_SHA:
        raise SystemExit(f"kernel image digest mismatch: {image}")
    print(f"{image}: {IMAGE_SHA}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--full-in", type=Path, required=True)
    parser.add_argument("--full-out", type=Path, required=True)
    parser.add_argument("--small-in", type=Path, required=True)
    parser.add_argument("--small-out", type=Path, required=True)
    parser.add_argument("--image", type=Path, help="optional Image.r70 check")
    parser.add_argument("--force", action="store_true")
    args = parser.parse_args()

    patch(args.full_in, args.full_out, FULL_IN, FULL_OUT, args.force)
    patch(args.small_in, args.small_out, SMALL_IN, SMALL_OUT, args.force)
    if args.image:
        check_kernel(args.image)


if __name__ == "__main__":
    main()
