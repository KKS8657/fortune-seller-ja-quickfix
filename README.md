# Fortune Seller 日本語修正MOD

『Fortune Seller』の公式日本語訳と日本語表示を改善する非公式クイックフィックスMODです。

## 主な変更内容
1. **全817エントリの日本語再翻訳（623件を改訂）**
   - 機械翻訳による誤訳（例：`Hold to Buy`→「ホールドからバイへ」、`Place`→「場所」、`Organ`→「オルガン」、`Arcane`→「一部の人にしか理解できない」、`Blood Moon`→「負債日数」など）を全面修正。
   - 破損していたリッチテキストタグ（`MinorArcanasCodexDescription` 等）を修復。
   - ゲーム内用語（インベントリ／ストック／スロット補正／充填ボーナス／トレード／看板商品／小アルカナ等）と文体（カード説明は簡潔な常体、コーデックスは丁寧体、チュートリアルは店主口調）を統一。
2. **日本語フォントのサイズ最適化（元フォント非同梱）**
   - ゲーム由来のフォントバイナリは再配布せず、適用ツールがユーザーPC上の `pakchunk0-Windows.pak` 内にある `FF_GeneralJapanese.ufont` の `unitsPerEm` をその場で `1000` → `1460`（約 68.5% スケール）に調整します。
3. **Google BudouX による文節折り返し**
   - ツールチップ説明文や吹き出しテキストに対し、単語の途中で不自然に改行されないよう文節境界＋バランス改行を適用。

## 対応環境・検証状況
- **動作環境**: Windows 標準の Windows PowerShell 5.1 および PowerShell 7+（追加ソフト不要）
- **実機検証済み**: Epic Games Store 版（Windows / `ja/Game.locres` v3・817エントリ）
- **Steam 版・他ビルド**: 固定オフセットに依存しない動的検出と、元 `ja/Game.locres` 全817件の `(namespace, key, source_hash)` 完全照合を実装しています（Steam 版での実機起動は未検証ですが、原文変更やキー増減を検知した場合はファイルを変更せず安全に停止します）。

## 適用方法（Windows / 追加ソフト不要）
1. [Releases](../../releases) から最新の `日本語修正MOD.zip` をダウンロードし、任意のフォルダに展開します。
2. ゲームが起動している場合は終了します。
3. **`apply_mod.bat`** をダブルクリックして実行します。
   - Epic / Steam の一般的なインストール先や近隣フォルダから `pakchunk0-Windows.pak` を自動検出します（見つからない場合はゲームフォルダのパスを入力してください）。
   - 初回適用時に元の `pakchunk0-Windows.pak` が `backup/` フォルダへハッシュ付きで自動バックアップされ、`backup/manifest.json` に適用先との対応関係と処理状態（`pending` → `applied`）が記録されます。
   - 書き込みは一時ファイル経由＋SHA-256検証後の置換で行うため、途中失敗によるファイル破損を防ぎ、万一の中断後も次回実行時に自動復旧します。
   - ゲームアップデート後に再適用しても、旧バージョンのバックアップへ誤って巻き戻すことはありません。
4. 完了メッセージが出たらゲームを起動してください（ゲーム内言語が日本語になっていれば反映されます）。

### フォントサイズのカスタマイズ（任意）
PowerShell から `-FontUpem` を指定すると文字サイズを変更して再適用できます（デフォルト `1460`）：
```powershell
powershell -ExecutionPolicy Bypass -File .\apply_mod.ps1 -FontUpem 1300  # 大きめ (約76.9%)
powershell -ExecutionPolicy Bypass -File .\apply_mod.ps1 -FontUpem 1460  # 標準 (約68.5%)
powershell -ExecutionPolicy Bypass -File .\apply_mod.ps1 -FontUpem 1540  # 小さめ (約64.9%)
```

## 元に戻す方法（アンインストール）
- **`restore_original.bat`** をダブルクリックして実行すると、`backup/manifest.json` の記録と SHA-256 を検証した上で安全に元の `pakchunk0-Windows.pak` を復元します。
  - ※復元前にゲームがアップデートされていた場合は、旧バージョンへの巻き戻しを防ぐため自動で停止します。その場合は Steam / Epic Games Launcher の「ファイル整合性の確認」をご利用ください。

## 同梱構成
- `apply_mod.bat` / `apply_mod.ps1` — MOD適用ツール（動的検出・`manifest.json` 管理・アトミック置換・その場フォントスケーリング）
- `restore_original.bat` / `restore_original.ps1` — 元ファイル復元ツール（SHA-256整合性チェック・巻き戻し防止付き）
- `mod_payload/` — 再翻訳済み `ja/Game.locres`（元ゲームのフォントバイナリは非同梱）
- `HANDOFF_FOR_LLM.md` — 他のLLM／開発者向けの完全引き継ぎ仕様書
- `docs/` — 用語集（`glossary.md`）、12言語対照テーブル、新旧日本語比較表
- `source/` — 再編集用の翻訳JSON（BudouX適用前／適用後）
- `scripts/` — 再ビルド・検証用Pythonスクリプト一式（リポジトリ相対パス対応）
- `requirements.txt` — Python依存パッケージ（`budoux==0.11.0`）
