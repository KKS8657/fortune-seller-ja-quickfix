import argparse
import struct
from pathlib import Path


def calc_table_checksum(buf: bytes | bytearray) -> int:
    pad = (-len(buf)) % 4
    if pad:
        buf = bytes(buf) + b"\x00" * pad
    total = 0
    for i in range(0, len(buf), 4):
        (val,) = struct.unpack_from(">I", buf, i)
        total = (total + val) & 0xFFFFFFFF
    return total


def scale_ufont(src: Path, dst: Path, new_upem: int) -> None:
    raw = src.read_bytes()
    (ttf_len,) = struct.unpack_from("<I", raw, 0)
    assert len(raw) == 4 + ttf_len + 4, f"Unexpected ufont layout: len={len(raw)}, ttf_len={ttf_len}"
    trailer = raw[4 + ttf_len :]
    ttf = bytearray(raw[4 : 4 + ttf_len])

    sfnt, num_tables = struct.unpack_from(">4sH", ttf, 0)
    assert sfnt == b"\x00\x01\x00\x00", f"Unexpected sfnt tag: {sfnt!r}"

    head_entry_off = None
    head_off = None
    head_len = None
    for i in range(num_tables):
        entry_off = 12 + i * 16
        tag, csum, off, length = struct.unpack_from(">4sIII", ttf, entry_off)
        if tag == b"head":
            head_entry_off = entry_off
            head_off = off
            head_len = length
            break
    assert head_off is not None, "head table not found"

    (old_upem,) = struct.unpack_from(">H", ttf, head_off + 18)
    print(f"Updating head.unitsPerEm: {old_upem} -> {new_upem} (scale={old_upem / new_upem:.3f})")

    struct.pack_into(">H", ttf, head_off + 18, new_upem)
    struct.pack_into(">I", ttf, head_off + 8, 0)

    head_csum = calc_table_checksum(ttf[head_off : head_off + head_len])
    struct.pack_into(">I", ttf, head_entry_off + 4, head_csum)

    whole_csum = calc_table_checksum(ttf)
    adj = (0xB1B0AFBA - whole_csum) & 0xFFFFFFFF
    struct.pack_into(">I", ttf, head_off + 8, adj)

    verify_csum = calc_table_checksum(ttf)
    assert verify_csum == 0xB1B0AFBA, f"Whole-font checksum verify failed: {hex(verify_csum)}"

    out = struct.pack("<I", len(ttf)) + bytes(ttf) + trailer
    assert len(out) == len(raw)
    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_bytes(out)
    print(f"Wrote {dst} ({len(out):,} bytes), checksum verified OK.")


def main():
    ap = argparse.ArgumentParser(description="Scale TrueType unitsPerEm inside an Unreal Engine .ufont file.")
    ap.add_argument("--src", required=True, type=Path, help="Original extracted .ufont file")
    ap.add_argument("--dst", required=True, type=Path, help="Output scaled .ufont file")
    ap.add_argument("--upem", type=int, default=1460, help="Target unitsPerEm (default: 1460)")
    args = ap.parse_args()
    scale_ufont(args.src, args.dst, args.upem)


if __name__ == "__main__":
    main()
