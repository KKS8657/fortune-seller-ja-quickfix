import argparse
import csv
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
from locres_tool import parse_locres, write_locres

MAX_LOCRES_BYTES = 80613


def main():
    ap = argparse.ArgumentParser(description="Build review CSV tables and Game.locres from translated JSON files.")
    ap.add_argument("--trans-dir", type=Path, default=ROOT / "source" / "translated_budoux")
    ap.add_argument("--base-locres", type=Path, default=ROOT / "mod_payload" / "FortuneSeller" / "Content" / "Localization" / "Game" / "ja" / "Game.locres")
    ap.add_argument("--out-locres", type=Path, default=ROOT / "mod_payload" / "FortuneSeller" / "Content" / "Localization" / "Game" / "ja" / "Game.locres")
    ap.add_argument("--docs-dir", type=Path, default=ROOT / "docs")
    args = ap.parse_args()

    table_csv = args.docs_dir / "FortuneSeller_localization_table.csv"
    with table_csv.open(encoding="utf-8-sig") as f:
        orig_rows = list(csv.DictReader(f))

    trans_map: dict[tuple[str, str], str] = {}
    for p in sorted(args.trans_dir.glob("*.json")):
        for it in json.loads(p.read_text(encoding="utf-8")):
            trans_map[(it["namespace"], it["key"])] = it["ja_new"]

    assert len(trans_map) == len(orig_rows), f"Count mismatch: {len(trans_map)} vs {len(orig_rows)}"

    other_langs = ["zh-Hans", "zh-Hant", "ko", "de", "fr", "es", "pt-BR", "ru", "sv", "da"]
    all_header = ["namespace", "key", "source_hash", "en", "ja_old", "ja_new"] + other_langs

    with table_csv.open("w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(all_header)
        for r in orig_rows:
            k = (r["namespace"], r["key"])
            w.writerow([
                r["namespace"], r["key"], r["source_hash"],
                r["en"], r["ja_old"], trans_map[k],
                *[r[l] for l in other_langs],
            ])

    review_csv = args.docs_dir / "FortuneSeller_ja_retranslation_review.csv"
    changed_count = 0
    with review_csv.open("w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(["namespace", "key", "en", "ja_old", "ja_new", "changed"])
        for r in orig_rows:
            k = (r["namespace"], r["key"])
            ja_new = trans_map[k]
            is_changed = ja_new != r["ja_old"]
            if is_changed:
                changed_count += 1
            w.writerow([r["namespace"], r["key"], r["en"], r["ja_old"], ja_new, "YES" if is_changed else "NO"])

    parsed_base = parse_locres(args.base_locres)
    write_locres(parsed_base, trans_map, args.out_locres)
    out_size = args.out_locres.stat().st_size
    remaining = MAX_LOCRES_BYTES - out_size

    re_parsed = parse_locres(args.out_locres)
    assert len(re_parsed["entries"]) == len(trans_map), "Entry count mismatch after rebuild!"
    for k, expected in trans_map.items():
        actual = re_parsed["entries"][k]["value"]
        assert actual == expected, f"Mismatch for {k}: {actual!r} != {expected!r}"

    print(f"Updated tables in {args.docs_dir} (changed vs ja_old: {changed_count}/{len(orig_rows)})")
    print(f"Wrote {args.out_locres}: {out_size:,} bytes (limit: {MAX_LOCRES_BYTES:,}, remaining: {remaining:,} bytes)")
    assert out_size <= MAX_LOCRES_BYTES, f"Game.locres exceeds in-place slot limit by {-remaining} bytes!"
    print("Roundtrip verification: PASSED")


if __name__ == "__main__":
    main()
