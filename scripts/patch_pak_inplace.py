import argparse
import hashlib
import shutil
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
from locres_tool import parse_locres


def main():
    ap = argparse.ArgumentParser(description="In-place patcher for pakchunk0-Windows.pak (developer helper).")
    ap.add_argument("--game-pak", required=True, type=Path, help="Path to FortuneSeller/Content/Paks/pakchunk0-Windows.pak")
    ap.add_argument("--orig-locres", required=True, type=Path, help="Original extracted ja/Game.locres")
    ap.add_argument("--orig-ufont", required=True, type=Path, help="Original extracted FF_GeneralJapanese.ufont")
    ap.add_argument("--new-locres", type=Path, default=ROOT / "mod_payload" / "FortuneSeller" / "Content" / "Localization" / "Game" / "ja" / "Game.locres")
    ap.add_argument("--new-ufont", required=True, type=Path, help="Scaled FF_GeneralJapanese.ufont")
    ap.add_argument("--backup-pak", type=Path, default=ROOT / "backup" / "pakchunk0-Windows.pak.orig")
    args = ap.parse_args()

    args.backup_pak.parent.mkdir(parents=True, exist_ok=True)
    if not args.backup_pak.exists():
        print(f"Creating backup: {args.backup_pak}")
        shutil.copy2(args.game_pak, args.backup_pak)

    pak_data = bytearray(args.backup_pak.read_bytes())
    orig_loc = args.orig_locres.read_bytes()
    orig_font = args.orig_ufont.read_bytes()
    new_loc_raw = args.new_locres.read_bytes()
    new_font = args.new_ufont.read_bytes()

    assert len(new_font) == len(orig_font), f"Font size mismatch: {len(new_font)} != {len(orig_font)}"
    assert len(new_loc_raw) <= len(orig_loc), f"New locres larger than original: {len(new_loc_raw)} > {len(orig_loc)}"

    pad_len = len(orig_loc) - len(new_loc_raw)
    new_loc_padded = new_loc_raw + (b"\x00" * pad_len)

    tmp_loc = args.backup_pak.parent / "_verify_padded_ja.locres"
    tmp_loc.write_bytes(new_loc_padded)
    assert parse_locres(tmp_loc)["entries"] == parse_locres(args.new_locres)["entries"]
    tmp_loc.unlink()

    for label, orig_b, new_b in [
        ("ja/Game.locres", orig_loc, new_loc_padded),
        ("FF_GeneralJapanese.ufont", orig_font, new_font),
    ]:
        off = pak_data.find(orig_b)
        assert off != -1, f"Could not locate {label} in backup pak!"
        hdr_off = off - 53
        pos, sz, uncomp_sz, comp_method = struct.unpack_from("<QQQI", pak_data, hdr_off)
        old_sha = bytes(pak_data[hdr_off + 28 : hdr_off + 48])
        assert sz == len(orig_b) and uncomp_sz == len(orig_b) and comp_method == 0
        assert old_sha == hashlib.sha1(orig_b).digest()

        new_sha = hashlib.sha1(new_b).digest()
        pak_data[off : off + len(new_b)] = new_b
        pak_data[hdr_off + 28 : hdr_off + 48] = new_sha
        print(f"Patched {label} @ {off} (len={len(new_b):,}, sha1={new_sha.hex()})")

    tmp_pak = args.game_pak.with_suffix(".pak.tmp")
    tmp_pak.write_bytes(pak_data)
    tmp_pak.replace(args.game_pak)
    print(f"Atomically wrote patched pak to {args.game_pak} ({args.game_pak.stat().st_size:,} bytes)")


if __name__ == "__main__":
    main()
