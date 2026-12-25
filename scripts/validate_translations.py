import argparse
import csv
import json
import re
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
from locres_tool import parse_locres

MAX_LOCRES_BYTES = 80613

BANNED_TERMS = [
    "変更子", "修飾子", "修飾語", "借金", "再入荷", "呪文のカード", "呪文カード",
    "オーガニック品", "ジャンク品", "異質品", "ホールドからバイへ", "オルガン",
    "在庫が麺", "一部の人にしか理解できない", "不正な形式", "負債日数", "月ごと",
    "ランダム且つ", "量のスタック", "ボーナスを埋める", "タロット・カード",
    "スペル・カード", "タロット・コーティング", "ブラッド・ムーン", "ブラッド･ムーン",
    "スコーチ・ムーン", "スコーチ･ムーン", "ラッキーなコイン", "ギャンブラーの間違った考え",
]


def main():
    ap = argparse.ArgumentParser(description="Validate translated JSON files and built Game.locres integrity.")
    ap.add_argument("--trans-dir", type=Path, default=ROOT / "source" / "translated_budoux")
    ap.add_argument("--locres", type=Path, default=ROOT / "mod_payload" / "FortuneSeller" / "Content" / "Localization" / "Game" / "ja" / "Game.locres")
    args = ap.parse_args()

    table_csv = ROOT / "docs" / "FortuneSeller_localization_table.csv"
    with table_csv.open(encoding="utf-8-sig") as f:
        orig_rows = list(csv.DictReader(f))

    trans_map: dict[tuple[str, str], str] = {}
    dup_keys = []
    for p in sorted(args.trans_dir.glob("*.json")):
        for it in json.loads(p.read_text(encoding="utf-8")):
            k = (it["namespace"], it["key"])
            if k in trans_map:
                dup_keys.append(k)
            trans_map[k] = it["ja_new"]

    errors = []
    if len(trans_map) != len(orig_rows) or dup_keys:
        errors.append(f"Count/dup mismatch: trans={len(trans_map)}, orig={len(orig_rows)}, dups={len(dup_keys)}")

    for r in orig_rows:
        ns, key, en = r["namespace"], r["key"], r["en"]
        ja = trans_map.get((ns, key))
        if ja is None:
            errors.append(f"Missing key: {ns}.{key}")
            continue
        if en.strip() and not ja.strip():
            errors.append(f"Empty translation: {ns}.{key}")
        if Counter(re.findall(r"<[^>]+>", en)) != Counter(re.findall(r"<[^>]+>", ja)):
            errors.append(f"Tag mismatch: {ns}.{key}")
        if Counter(re.findall(r"\{[^}]+\}", en)) != Counter(re.findall(r"\{[^}]+\}", ja)):
            errors.append(f"Placeholder mismatch: {ns}.{key}")

        tags = [t for t in re.findall(r"<[^>]+>", ja) if t == "</>" or not t.endswith("/>")]
        depth = 0
        for t in tags:
            depth += -1 if t == "</>" else 1
            if depth < 0:
                errors.append(f"Unbalanced tag: {ns}.{key}")
                break
        if depth != 0:
            errors.append(f"Unclosed tag: {ns}.{key}")

        for term in BANNED_TERMS:
            if term in ja:
                errors.append(f"Banned term '{term}' in {ns}.{key}")

    # Verify built Game.locres parity and byte budget
    loc_size = args.locres.stat().st_size
    remaining = MAX_LOCRES_BYTES - loc_size
    parsed = parse_locres(args.locres)
    if len(parsed["entries"]) != len(trans_map):
        errors.append(f"locres entry count mismatch: {len(parsed['entries'])} != {len(trans_map)}")
    else:
        for k, expected in trans_map.items():
            if parsed["entries"][k]["value"] != expected:
                errors.append(f"locres value mismatch: {k}")
                break
    if loc_size > MAX_LOCRES_BYTES:
        errors.append(f"Game.locres exceeds max size: {loc_size} > {MAX_LOCRES_BYTES}")

    print(f"Validated {len(orig_rows)} entries.")
    print(f"Game.locres size: {loc_size:,} / {MAX_LOCRES_BYTES:,} bytes (remaining: {remaining:,} bytes)")
    if errors:
        print(f"FAILED with {len(errors)} error(s):")
        for e in errors[:20]:
            print("  -", e)
        sys.exit(1)
    print("ALL VALIDATION CHECKS PASSED!")


if __name__ == "__main__":
    main()
