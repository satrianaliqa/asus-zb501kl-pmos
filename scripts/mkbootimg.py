#!/usr/bin/env python3
"""Minimal zero-dependency Android boot image (v0) builder for ASUS ZB501KL."""
import argparse
import hashlib
import struct
from pathlib import Path


def pad(data: bytes, page_size: int) -> bytes:
    rem = len(data) % page_size
    return data + (b"\x00" * (page_size - rem) if rem else b"")


def main() -> None:
    p = argparse.ArgumentParser(description="Build Android boot.img v0")
    p.add_argument("--kernel", required=True)
    p.add_argument("--ramdisk", required=True)
    p.add_argument("--cmdline", default="")
    p.add_argument("--base", type=lambda x: int(x, 0), default=0x00000000)
    p.add_argument("--kernel_offset", type=lambda x: int(x, 0), default=0x00008000)
    p.add_argument("--ramdisk_offset", type=lambda x: int(x, 0), default=0x02000000)
    p.add_argument("--second_offset", type=lambda x: int(x, 0), default=0x00F00000)
    p.add_argument("--tags_offset", type=lambda x: int(x, 0), default=0x00000100)
    p.add_argument("--pagesize", type=int, default=2048)
    p.add_argument("--output", required=True)
    args = p.parse_args()

    if args.pagesize < 608 or (args.pagesize & (args.pagesize - 1)) != 0:
        raise ValueError(f"--pagesize must be a power of 2 >= 608 (got {args.pagesize})")

    kernel = Path(args.kernel).read_bytes()
    ramdisk = Path(args.ramdisk).read_bytes()
    cmdline = args.cmdline.encode("utf-8")
    if len(cmdline) >= 512:
        raise ValueError("cmdline must be < 512 bytes")

    kaddr = args.base + args.kernel_offset
    raddr = args.base + args.ramdisk_offset
    saddr = args.base + args.second_offset
    taddr = args.base + args.tags_offset
    for name, val in (("kernel", kaddr), ("ramdisk", raddr), ("second", saddr), ("tags", taddr)):
        if not (0 <= val <= 0xFFFFFFFF):
            raise ValueError(f"{name} address out of uint32 range: {hex(val)}")

    sha = hashlib.sha1()
    sha.update(kernel)
    sha.update(struct.pack("<I", len(kernel)))
    sha.update(ramdisk)
    sha.update(struct.pack("<I", len(ramdisk)))
    sha.update(b"")
    sha.update(struct.pack("<I", 0))
    digest = sha.digest().ljust(32, b"\x00")

    header = struct.pack(
        "<8s10I16s512s32s",
        b"ANDROID!",
        len(kernel),
        kaddr,
        len(ramdisk),
        raddr,
        0,
        saddr,
        taddr,
        args.pagesize,
        0,
        0,
        b"".ljust(16, b"\x00"),
        cmdline.ljust(512, b"\x00"),
        digest,
    )

    out = pad(header, args.pagesize) + pad(kernel, args.pagesize) + pad(ramdisk, args.pagesize)
    Path(args.output).write_bytes(out)
    print(f"Built boot image: {args.output} ({len(out)} bytes)")


if __name__ == "__main__":
    main()
