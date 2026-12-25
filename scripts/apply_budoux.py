import argparse
import json
import re
from collections import Counter
from pathlib import Path
import budoux

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_IN_DIR = ROOT / "source" / "translated"
DEFAULT_OUT_DIR = ROOT / "source" / "translated_budoux"

parser = budoux.load_default_japanese_parser()

TOOLTIP_NS = {
    "ST_TarotCards",
    "ST_Items",
    "ST_SpellCards",
    "ST_Contracts",
    "ST_ItemAlterations",
    "ST_ItemEffects",
    "ST_TarotCoatings",
    "ST_MoonEvents",
    "ST_Rewards",
    "ST_Modifiers",
    "ST_Buyables",
    "ST_Trades",
    "ST_MinorArcanas",
}

DIALOGUE_NS = {
    "ST_Tutorial",
    "ST_Customers",
}

TOKEN_RE = re.compile(r"(<img\s+[^>]+/>|<[^/>][^>]*>.*?</>|\{[^}]+\})")


def visual_width(text: str) -> float:
    w = 0.0
    pos = 0
    for m in re.finditer(r"<img\s+[^>]+/>|<[^>]+>|\{[^}]+\}", text):
        plain = text[pos : m.start()]
        w += _plain_width(plain)
        tok = m.group(0)
        if tok.startswith("<img"):
            w += 1.4
        elif tok.startswith("{"):
            if tok in ("{Amount}", "{Value}", "{CardAmount}", "{DayAmount}", "{WeekNumber}", "{Days}"):
                w += 1.8
            elif tok in ("{Percent}",):
                w += 2.6
            elif tok in ("{Multiplier}", "{MultiplierAmount}", "{Money}", "{MoneyAmount}"):
                w += 2.4
            elif tok in ("{ItemType}", "{ItemEffect}", "{TarotCoating}", "{ItemAlteration}"):
                w += 3.8
            else:
                w += 3.0
        pos = m.end()
    w += _plain_width(text[pos:])
    return w


def _plain_width(s: str) -> float:
    w = 0.0
    for ch in s:
        o = ord(ch)
        if ch in "、。，．！？：；":
            w += 0.9
        elif o < 128:
            w += 0.68
        else:
            w += 1.0
    return w


def tokenize_preserving_tags(line: str) -> list[str]:
    atoms: dict[str, str] = {}
    def repl(m):
        idx = len(atoms)
        marker = chr(0xE000 + idx)
        atoms[marker] = m.group(0)
        return marker

    masked = TOKEN_RE.sub(repl, line)
    raw_chunks = parser.parse(masked)

    refined: list[str] = []
    for ch in raw_chunks:
        parts = re.split(r"([\uE000-\uE0FF])", ch)
        for pt in parts:
            if not pt:
                continue
            if len(pt) > 5 and not ("\uE000" <= pt[0] <= "\uE0FF"):
                sub = re.split(r"(?<=[ァ-ヶー一-龥])(?=[0-9])", pt)
                refined.extend([s for s in sub if s])
            else:
                refined.append(pt)

    chunks = []
    for ch in refined:
        out = ch
        for marker, orig in atoms.items():
            if marker in out:
                out = out.replace(marker, orig)
        if out:
            chunks.append(out)

    merged: list[str] = []
    for ch in chunks:
        if not merged:
            merged.append(ch)
            continue
        prev = merged[-1]
        if re.match(r"^[、。，．！？：；」』）\)％%〜～\-]+$", ch):
            merged[-1] = prev + ch
        elif prev.endswith(("〜", "～")) and (ch.startswith("<") or ch.startswith("{") or re.match(r"^[0-9+\-]", ch)):
            merged[-1] = prev + ch
        elif re.match(r"^(倍|枚|個|つ|回|日|週|人|分|割|％|%)[、。！？]?$", ch) and (
            prev.endswith("</>") or prev.endswith("}") or re.search(r"[0-9０-９]$", prev)
        ):
            merged[-1] = prev + ch
        elif re.match(r"^(の|に|を|が|は|で|も|へ|や|と|につき|ごとに|ずつ|以上|以下|未満|まで|から|より)[、。！？]?$", ch) and (
            prev.endswith("</>") or prev.endswith("}") or re.search(r"[0-9０-９倍枚個つ回日週人]$", prev)
        ):
            merged[-1] = prev + ch
        elif re.match(r"^(つき|たび|ごと|ほど|のみ|だけ|する|される)[、。！？]?$", ch):
            merged[-1] = prev + ch
        elif len(ch) == 1 and ch in "のにはがをでもへや":
            merged[-1] = prev + ch
        else:
            merged.append(ch)

    return merged


def balanced_wrap(chunks: list[str], max_width: float) -> str:
    n = len(chunks)
    if n <= 1:
        return "".join(chunks)

    widths = [visual_width(c) for c in chunks]
    if sum(widths) <= max_width:
        return "".join(chunks)

    pref = [0.0] * (n + 1)
    for i in range(n):
        pref[i + 1] = pref[i] + widths[i]

    INF = 1e18
    dp = [INF] * (n + 1)
    nxt = [n] * (n + 1)
    dp[n] = 0.0

    for i in range(n - 1, -1, -1):
        for j in range(i + 1, n + 1):
            line_w = pref[j] - pref[i]
            if line_w > max_width and j > i + 1:
                break
            if line_w > max_width:
                badness = (line_w - max_width) * 2000.0
            else:
                short_pen = 0.0
                if line_w < 2.8:
                    short_pen = (2.8 - line_w + 1.0) ** 2 * 80.0
                elif line_w < 3.8:
                    short_pen = (3.8 - line_w) ** 2 * 12.0

                if j == n:
                    badness = short_pen
                else:
                    slack = max_width - line_w
                    badness = slack ** 2 + 2.5 + short_pen
            cost = badness + dp[j]
            if cost < dp[i]:
                dp[i] = cost
                nxt[i] = j

    lines = []
    i = 0
    while i < n:
        j = nxt[i]
        lines.append("".join(chunks[i:j]))
        i = j
    return "\n".join(lines)


def wrap_text(text: str, max_width: float) -> str:
    out_lines = []
    for para in text.split("\n"):
        if not para.strip() or para == "\u200b":
            out_lines.append(para)
            continue
        chunks = tokenize_preserving_tags(para)
        out_lines.append(balanced_wrap(chunks, max_width))
    return "\n".join(out_lines)


def should_wrap(ns: str, key: str, tooltip_width: float, dialogue_width: float) -> float | None:
    if ns in TOOLTIP_NS:
        if any(s in key for s in ("Description", "Decorator")) and key != "PaymentDescriptionTemplate":
            return tooltip_width
        return None
    if ns in DIALOGUE_NS:
        if "Dialogue" in key or "Dialouge" in key:
            return dialogue_width
        return None
    return None


def main():
    ap = argparse.ArgumentParser(description="Apply Google BudouX balanced line wrapping to translated JSON files.")
    ap.add_argument("--in-dir", type=Path, default=DEFAULT_IN_DIR)
    ap.add_argument("--out-dir", type=Path, default=DEFAULT_OUT_DIR)
    ap.add_argument("--tooltip-width", type=float, default=9.3)
    ap.add_argument("--dialogue-width", type=float, default=15.0)
    args = ap.parse_args()

    args.out_dir.mkdir(parents=True, exist_ok=True)
    wrapped_count = 0
    short_lines = []
    wide_lines = []

    for p in sorted(args.in_dir.glob("*.json")):
        items = json.loads(p.read_text(encoding="utf-8"))
        out_items = []
        for it in items:
            ns, key, ja = it["namespace"], it["key"], it["ja_new"]
            mw = should_wrap(ns, key, args.tooltip_width, args.dialogue_width)
            if mw is not None:
                ja_w = wrap_text(ja, mw)
                assert Counter(re.findall(r"<[^>]+>", ja_w)) == Counter(re.findall(r"<[^>]+>", ja)), f"Tag mismatch on {ns}.{key}"
                assert Counter(re.findall(r"\{[^}]+\}", ja_w)) == Counter(re.findall(r"\{[^}]+\}", ja)), f"PH mismatch on {ns}.{key}"
                if ja_w != ja:
                    wrapped_count += 1
                    lines = ja_w.split("\n")
                    for ln in lines:
                        if not ln.strip() or ln == "\u200b":
                            continue
                        w = visual_width(ln)
                        if len(lines) > 1 and w < 2.2:
                            short_lines.append((ns, key, ln, round(w, 2)))
                        if w > mw + 0.5:
                            wide_lines.append((ns, key, ln, round(w, 2), mw))
                out_items.append({"namespace": ns, "key": key, "ja_new": ja_w})
            else:
                out_items.append(it)
        (args.out_dir / p.name).write_text(json.dumps(out_items, ensure_ascii=False, indent=2), encoding="utf-8")

    print(f"BudouX wrapping complete. Wrapped entries: {wrapped_count}")
    print(f"Audit: ultra-short lines (<2.2w): {len(short_lines)}, wide lines (>max+0.5): {len(wide_lines)}")


if __name__ == "__main__":
    main()
