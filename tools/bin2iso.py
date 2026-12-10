#!/usr/bin/env python3
"""Convert a raw BIN (2352-byte sectors) of your own School Tycoon disc to a 2048-byte ISO.
usage: bin2iso.py SchoolV1.bin [out.iso]      (windows/bin2iso.ps1 is the same logic)"""
import sys

SYNC = b"\x00" + b"\xff" * 10 + b"\x00"
src = sys.argv[1]
dst = sys.argv[2] if len(sys.argv) > 2 else src.rsplit(".", 1)[0] + ".iso"
with open(src, "rb") as f, open(dst, "wb") as o:
    if f.read(12) != SYNC:
        sys.exit(f"{src} is not a raw 2352-byte-sector image (already an ISO? use it as-is)")
    f.seek(0)
    while len(s := f.read(2352)) == 2352:
        if s[15] not in (1, 2):
            sys.exit(f"unsupported sector mode {s[15]} at byte {f.tell() - 2352}")
        start = 16 if s[15] == 1 else 24  # mode 1: 16-byte header; mode 2 form 1: + 8-byte subheader
        o.write(s[start:start + 2048])
with open(dst, "rb") as o:
    o.seek(0x8028)
    label = o.read(32).decode("ascii", "replace").strip()
print(f"wrote {dst}, volume label '{label}'")
if label.upper() != "SCHOOLV1":
    print("warning: the game's disc check looks for a drive labelled SCHOOLV1; this image may not pass it")
