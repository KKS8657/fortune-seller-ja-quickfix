# Fortune Seller 日本語修正MOD — LLM / 開発者向け引き継ぎ資料

このドキュメントは、他の LLM（AI エージェント）や開発者が本 MOD の設計意図・技術的制約・ビルド手順を正確に把握し、そのまま翻訳修正やフォント／折り返し調整を引き継げるようにまとめたものです。

---

## 1. 対象ゲームと環境仕様
- **ゲーム**: *Fortune Seller*（Unreal Engine 5 / `bUseIoStore=True` / 非暗号化 / `.sig` 署名ファイルなし）
- **対象パッケージ**: `FortuneSeller/Content/Paks/pakchunk0-Windows.pak`
  - Format: UE5 Pak **V11** (`Fnv64BugFix`), `MountPoint: ../../../`, `Compression: None` (無圧縮), `EncryptedIndex: false`
- **ローカライズ対象ファイル**:
  - `FortuneSeller/Content/Localization/Game/ja/Game.locres`（UE `.locres` v3 / `Optimized_CityHash64_UTF16`、817エントリ・20 Namespace）
  - `FortuneSeller/Content/Art/Fonts/Japanese/FF_GeneralJapanese.ufont`（TrueType フォントをラップした `.ufont`、7,658,772 bytes）

---

## 2. パッチ方式と安全設計
- 本作（`bUseIoStore=True` の Shipping ビルド）では、追加の `_P.pak`（`Content/Paks/` 直下および `~mods/`）がゲームに無視されたため、**元の `pakchunk0-Windows.pak` 内の無圧縮2エントリをサイズ固定でインプレース差し替え＋53バイト `FPakEntry` ヘッダの SHA-1 を更新する方式**を採用しています。
- **制約**: 差し替える `ja/Game.locres` のサイズは **元のスロットサイズ（検証済みビルドでは `80,613 bytes`）以下** である必要があります（小さい分は末尾を `0x00` でパディング）。現在のビルド済み `Game.locres` は `80,587 bytes`（残り余裕 **26 bytes**）です。
- **インストーラーの安全機構（`apply_mod.ps1` / `restore_original.ps1`、Windows PowerShell 5.1 / C# 5 完全互換）**:
  1. **動的オフセット検出**: 固定オフセットに依存せず、`.pak` 全体から無圧縮 `FPakEntry`＋SHA-1一致＋ファイル固有特徴（`LOCRES_MAGIC`・日本語マーカー・TTFメトリクス）で対象を一意特定。
  2. **全件互換性ゲート**: 検出した元 `ja/Game.locres` と配布側 `Game.locres` の全817件について `(namespace, key, source_hash)` を照合。ゲーム更新で原文やキーが1件でも変更されていた場合は差分を報告して安全停止。
  3. **巻き戻し・誤上書き防止＆異常終了復旧**: `backup/manifest.json` に適用先ごとの `original_sha256` / `patched_sha256` / ハッシュ別バックアップ名に加え、置換直前に `status: "pending"` を記録。置換完了後に `status: "applied"` へ遷移し、異常終了後も実ファイルハッシュから状態を自動判定・安全復旧。ファイル名も `pakchunk0-Windows.pak` に厳格制限。
  4. **アトミック書き込み**: 一時ファイルへ書き出し→SHA-256検証→`File.Replace` による置換→置換後検証。開発者用の重複パッチャーは廃止し、`apply_mod.ps1 -PakPath <path> -NonInteractive` に一本化。

---

## 3. 3つの変更柱

### 3.1 全817エントリの日本語再翻訳（`source/translated/*.json`）
- 全12言語を抽出し、`en` を一次ソースとして全20 Namespace・817エントリを再翻訳（623件を改訂）。用語・文体は `docs/glossary.md` に定義済み。
- リッチテキストタグ（`<Amount>`, `</>`, `<Multiplier>`, `<Percent>`, `<img .../>` 等）とプレースホルダ（`{Amount}`, `{ItemType}` 等）は `en` と種類・個数・綴りを 100% 完全一致させること。

### 3.2 日本語フォントサイズ調整（`apply_mod.ps1` / `scripts/scale_ufont.py`）
- 元ゲームの `.ufont` バイナリは再配布せず、`apply_mod.ps1` がユーザーPC上の `pakchunk0-Windows.pak` 内 `FF_GeneralJapanese.ufont` の `head.unitsPerEm` をその場で `1000` → `1460`（約 **68.5%** スケール）に書き換え、`head` チェックサムおよびフォント全体の `checkSumAdjustment`（`0xB1B0AFBA - total_checksum`）を再計算します。

### 3.3 Google BudouX による文節折り返し（`scripts/apply_budoux.py`）
- `budoux==0.11.0` で文節分割し、動的計画法（DP）でツールチップ説明文（最大幅 `9.3` 全角幅）と吹き出しセリフ（最大幅 `15.0` 全角幅）に最適な `\n` を自動挿入。タグ直後の助詞結合や極短行ペナルティにより孤立行を抑制しています。

---

## 4. 引き継ぎ作業の具体的な手順

前提環境: Python 3.10+、`pip install -r requirements.txt`（`budoux==0.11.0`）。
すべてのスクリプトはリポジトリルートからの相対パスで動作します。

### ケースA：特定の翻訳文を修正したい場合
1. **必ず `source/translated/<Namespace>.json`（BudouX 適用前のクリーン版）を編集**します。
2. リポジトリルートで以下を実行します：
   ```bash
   python scripts/apply_budoux.py
   python scripts/build_outputs.py
   python scripts/validate_translations.py
   ```
3. `Game.locres` のサイズが `80,613 bytes` 以下で、`ALL VALIDATION CHECKS PASSED!` になることを確認します。
4. `apply_mod.bat` で実機適用します。

### ケースB：フォントサイズを微調整したい場合
- `apply_mod.ps1` 冒頭の `$TargetFontUpem = 1460` を変更するだけです（目安：`1300`=76.9%、`1380`=72.5%、`1460`=68.5%、`1540`=64.9%）。
- 必要なら `python scripts/apply_budoux.py --tooltip-width <幅>` で折り返し幅も合わせて調整し、`build_outputs.py` と `validate_translations.py` を再実行します。

### ケースC：ゲームアップデート時や `80,613 bytes` 上限を超えた場合
- **ゲームアップデート時**: `repak unpack` で新しい `pakchunk0-Windows.pak` から全言語の `Game.locres` を抽出し、`python scripts/locres_tool.py --loc-dir <抽出先>` で差分を確認した上で `source/translated/*.json` を更新してください。
- **サイズ上限超過時**: 表現の簡潔化で収めるか、`pakchunk0-Windows.pak` の V11 `EncodedPakEntries` 内で `ja/Game.locres` のオフセットをデータ部末尾（Index 直前）へ移動し、サイズ・`IndexOffset`・`IndexHash` を更新する方式へ拡張してください。
