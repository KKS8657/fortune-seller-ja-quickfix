import argparse
import csv
import struct
from pathlib import Path

LOCRES_MAGIC = bytes([
    0x0E, 0x14, 0x74, 0x75, 0x67, 0x4A, 0x03, 0xFC,
    0x4A, 0x15, 0x90, 0x9D, 0xC3, 0x37, 0x7F, 0x1B,
])


def read_fstring(data: bytes, offset: int) -> tuple[str, int]:
    (length,) = struct.unpack_from("<i", data, offset)
    offset += 4
    if length == 0:
        return "", offset
    if length > 0:
        raw = data[offset : offset + length]
        offset += length
        if raw.endswith(b"\x00"):
            raw = raw[:-1]
        return raw.decode("utf-8", errors="replace"), offset
    else:
        char_count = -length
        byte_len = char_count * 2
        raw = data[offset : offset + byte_len]
        offset += byte_len
        if raw.endswith(b"\x00\x00"):
            raw = raw[:-2]
        return raw.decode("utf-16-le", errors="replace"), offset


def write_fstring(s: str, force_utf16: bool = False) -> bytes:
    if not s:
        return struct.pack("<i", 0)
    is_ascii = all(ord(c) < 128 for c in s)
    if is_ascii and not force_utf16:
        b = s.encode("ascii") + b"\x00"
        return struct.pack("<i", len(b)) + b
    else:
        b = s.encode("utf-16-le") + b"\x00\x00"
        return struct.pack("<i", -(len(b) // 2)) + b


def parse_locres(path: Path) -> dict:
    data = path.read_bytes()
    offset = 0
    if data[:16] == LOCRES_MAGIC:
        offset = 16
        (version,) = struct.unpack_from("<B", data, offset)
        offset += 1
        (str_array_offset,) = struct.unpack_from("<q", data, offset)
        offset += 8
    else:
        version = 0
        str_array_offset = -1

    string_table: list[str] = []
    if version >= 1:
        so = str_array_offset
        (str_count,) = struct.unpack_from("<i", data, so)
        so += 4
        for _ in range(str_count):
            s, so = read_fstring(data, so)
            if version >= 2:
                (_ref_count,) = struct.unpack_from("<i", data, so)
                so += 4
            string_table.append(s)

    if version >= 2:
        (entries_count,) = struct.unpack_from("<I", data, offset)
        offset += 4
    else:
        entries_count = None

    (ns_count,) = struct.unpack_from("<I", data, offset)
    offset += 4

    namespaces = []
    entries = {}
    for _ in range(ns_count):
        ns_hash = None
        if version >= 2:
            (ns_hash,) = struct.unpack_from("<I", data, offset)
            offset += 4
        ns_name, offset = read_fstring(data, offset)
        (key_count,) = struct.unpack_from("<I", data, offset)
        offset += 4
        ns_keys = []
        for _ in range(key_count):
            key_hash = None
            if version >= 2:
                (key_hash,) = struct.unpack_from("<I", data, offset)
                offset += 4
            key_name, offset = read_fstring(data, offset)
            (source_hash,) = struct.unpack_from("<I", data, offset)
            offset += 4
            if version >= 1:
                (str_idx,) = struct.unpack_from("<i", data, offset)
                offset += 4
                value = string_table[str_idx]
            else:
                value, offset = read_fstring(data, offset)
                str_idx = -1
            ns_keys.append({
                "key_hash": key_hash,
                "key": key_name,
                "source_hash": source_hash,
                "value": value,
            })
            entries[(ns_name, key_name)] = {
                "value": value,
                "source_hash": source_hash,
            }
        namespaces.append({
            "ns_hash": ns_hash,
            "namespace": ns_name,
            "keys": ns_keys,
        })

    return {
        "version": version,
        "entries_count": entries_count,
        "namespaces": namespaces,
        "entries": entries,
    }


def write_locres(parsed: dict, overrides: dict[tuple[str, str], str], out_path: Path) -> int:
    version = parsed["version"]
    assert version >= 2, f"Unsupported version for writing: {version}"

    str_to_idx: dict[str, int] = {}
    string_list: list[str] = []
    ref_counts: list[int] = []

    updated = 0
    resolved_namespaces = []
    total_entries = 0
    for ns in parsed["namespaces"]:
        ns_name = ns["namespace"]
        new_keys = []
        for k in ns["keys"]:
            key_name = k["key"]
            val = k["value"]
            if (ns_name, key_name) in overrides:
                new_val = overrides[(ns_name, key_name)]
                if new_val != val:
                    updated += 1
                val = new_val
            if val not in str_to_idx:
                str_to_idx[val] = len(string_list)
                string_list.append(val)
                ref_counts.append(1)
            else:
                ref_counts[str_to_idx[val]] += 1
            new_keys.append((k["key_hash"], key_name, k["source_hash"], str_to_idx[val]))
            total_entries += 1
        resolved_namespaces.append((ns["ns_hash"], ns_name, new_keys))

    body = bytearray()
    body += struct.pack("<I", total_entries)
    body += struct.pack("<I", len(resolved_namespaces))
    for ns_hash, ns_name, keys in resolved_namespaces:
        body += struct.pack("<I", ns_hash)
        body += write_fstring(ns_name)
        body += struct.pack("<I", len(keys))
        for key_hash, key_name, source_hash, str_idx in keys:
            body += struct.pack("<I", key_hash)
            body += write_fstring(key_name)
            body += struct.pack("<I", source_hash)
            body += struct.pack("<i", str_idx)

    str_array_offset = 25 + len(body)

    str_sec = bytearray()
    str_sec += struct.pack("<i", len(string_list))
    for s, rc in zip(string_list, ref_counts):
        str_sec += write_fstring(s)
        str_sec += struct.pack("<i", rc)

    header = LOCRES_MAGIC + struct.pack("<Bq", version, str_array_offset)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_bytes(header + body + str_sec)
    return updated


def main():
    ap = argparse.ArgumentParser(description="Extract all language Game.locres files into a unified CSV/TSV table.")
    ap.add_argument("--loc-dir", required=True, type=Path, help="Path to extracted Content/Localization/Game directory")
    ap.add_argument("--out-dir", type=Path, default=Path(__file__).resolve().parents[1] / "docs", help="Output directory")
    args = ap.parse_args()

    langs = sorted([p.name for p in args.loc_dir.iterdir() if p.is_dir()])
    print("Languages found:", langs)

    parsed_by_lang = {}
    for lang in langs:
        parsed = parse_locres(args.loc_dir / lang / "Game.locres")
        parsed_by_lang[lang] = parsed
        print(f"  {lang:8s}: version={parsed['version']}, entries={len(parsed['entries'])}, namespaces={len(parsed['namespaces'])}")

    ordered_keys = []
    seen = set()
    for ns in parsed_by_lang["en"]["namespaces"]:
        for k in ns["keys"]:
            pair = (ns["namespace"], k["key"])
            if pair not in seen:
                seen.add(pair)
                ordered_keys.append(pair)
    for lang in langs:
        for ns in parsed_by_lang[lang]["namespaces"]:
            for k in ns["keys"]:
                pair = (ns["namespace"], k["key"])
                if pair not in seen:
                    seen.add(pair)
                    ordered_keys.append(pair)

    col_langs = ["en", "ja", "zh-Hans", "zh-Hant", "ko", "de", "fr", "es", "pt-BR", "ru", "sv", "da"]
    col_langs = [l for l in col_langs if l in parsed_by_lang] + [l for l in langs if l not in col_langs]

    header = ["namespace", "key", "source_hash"] + col_langs
    args.out_dir.mkdir(parents=True, exist_ok=True)
    csv_path = args.out_dir / "localization_table_all_langs.csv"
    with csv_path.open("w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(header)
        for ns, key in ordered_keys:
            sh = parsed_by_lang["en"]["entries"].get((ns, key), {}).get("source_hash", "")
            w.writerow([ns, key, sh] + [parsed_by_lang[l]["entries"].get((ns, key), {}).get("value", "") for l in col_langs])
    print(f"Wrote {csv_path} ({len(ordered_keys)} entries)")


if __name__ == "__main__":
    main()
