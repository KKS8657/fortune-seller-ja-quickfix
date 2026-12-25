# Fortune Seller 日本語翻訳 用語集・スタイルガイド

## 1. 絶対遵守ルール（技術制約）
- 原文（`en`）に含まれるすべてのリッチテキストタグ（`<Amount>`, `<Percent>`, `<Multiplier>`, `<Money>`, `<Score>`, `<Junk>`, `<Heirloom>`, `<Antique>`, `<Organic>`, `<Alchemy>`, `<Eldritch>`, `<Charged>`, `<Fire>`, `<Wave>`, `<Common>`, `<Uncommon>`, `<Rare>`, `<Legendary>`, `<*Outline>`, `</>`, `<img id="..." .../>`）は**種類・個数・綴りを100%完全保持**すること。
- 原文（`en`）に含まれるすべてのプレースホルダ（`{Amount}`, `{Percent}`, `{Multiplier}`, `{Value}`, `{ItemType}`, `{Money}`, `{CardAmount}`, `{InputKey}` 等）は**一字一句変更せず100%完全保持**すること。
- 改行（`\n`）および段落区切り（`\n\n` や `\n​\n`）の構造は原文のレイアウト意図を尊重すること。
- 既存の誤訳（`ja_old`）に引きずられず、必ず `en` を一次ソースとし、必要に応じて `zh_hans` を文脈補助として参照すること。

## 2. 確定用語集（Glossary）

### 基本システム
| English | 日本語（統一訳） | 備考 |
|---|---|---|
| Debt | 負債 | 「借金」は使わない |
| Score | スコア | 「得点」と混在させない |
| Money / Coins | お金 / コイン | 通貨アイコン `<img id="Money" .../>` はそのまま使用 |
| Fill Bonus | 充填ボーナス | `fill` は「埋める」（「記入」NG） |
| Inventory | インベントリ | 自分のインベントリ / 客のインベントリ |
| Item Supply / Supply | ストック | Inventoryと明確分離（「在庫」の混同を避ける） |
| Restock | 補充 | 「再入荷」は使わない |
| Reroll | リロール | |
| Stack(s) | スタック | |
| Slot(s) | スロット | |
| Slot Modifier / Modifier | スロット補正 / 補正 | Positive=プラス補正、Negative=マイナス補正、Wildcard=ワイルド補正 |
| Trade (class) | トレード | 「貿易」「取引」「交易」は使わない |
| Signature Item / Signature | 看板商品 | 「署名」NG |
| Run | ラン | This Run=今回のラン、Ever=累計 |
| Buying Phase | 購入フェーズ | |
| Selling Phase | 販売フェーズ | |
| Reward Phase | 報酬フェーズ | |
| Compendium | 図鑑 | 「概要」NG |
| Codex | コーデックス | |
| Leaderboard | ランキング | |
| Receipt / Receipt breakdown | レシート / レシート精算 | |
| Customer(s) | 客 / 顧客 | UIラベルや解説では「客」または「顧客」で自然に統一（基本「客」） |
| Box | ボックス | |

### アイテムタイプ
| English | 日本語（統一訳） |
|---|---|
| `<Junk>Junk</>` | `<Junk>ジャンク</>` |
| `<Heirloom>Heirloom</>` | `<Heirloom>家宝</>` |
| `<Antique>Antique</>` | `<Antique>骨董品</>` |
| `<Organic>Organic</>` | `<Organic>有機物</>` |
| `<Alchemy>Alchemical</>` | `<Alchemy>錬金術</>` |
| `<Eldritch>Anomalous</>` | `<Eldritch>異常</>` |

### レアリティ
| English | 日本語（統一訳） |
|---|---|
| Common | コモン |
| Uncommon | アンコモン |
| Rare | レア |
| Legendary | レジェンダリー |

### 小アルカナ
| English | 日本語（統一訳） |
|---|---|
| Minor Arcana(s) | 小アルカナ |
| Pentacles | ペンタクル |
| Cups | カップ |
| Swords | ソード |
| Wands | ワンド |
| Ace / Two..Ten / Jack / Queen / King | エース / 2..10 / ジャック / クイーン / キング |
| `{CardValue} of {CardSuit}` | `{CardSuit}の{CardValue}` |

### カード・効果・変質・コーティング
| English | 日本語（統一訳） |
|---|---|
| Tarot Card | タロットカード |
| Spell Card | スペルカード |
| Organ Card / Organ | 臓器カード / 臓器 |
| Tarot Box / Spell Box | タロットボックス / スペルボックス |
| Reverse (verb) / Reversed / Upright | 逆位置にする（反転する） / 逆位置 / 正位置 |
| Item Effect | アイテム効果 |
| Charge / Flame / Wave | チャージ / フレイム / ウェーブ |
| Item Alteration | アイテム変質 |
| Blessed / Counterfeit / Diseased / Egg / Flesh / Golden / Magic / Mirrored / Polished / Signature | 祝福 / 偽造 / 汚染 / 卵化 / 血肉 / 黄金 / 魔力 / 鏡像 / 研磨 / 看板商品 |
| Tarot Coating | タロットコーティング |
| Arcane / Bewitched / Bloody / Cursed / Ghastly / Golden / Jewelled / Malformed | 秘術 / 魅惑 / 鮮血 / 呪い / 霊体 / 黄金 / 宝飾 / 異形 |
| Ongoing: | 常時効果： |

### 契約（Contracts）
| English | 日本語（統一訳） |
|---|---|
| Contract | 契約 |
| Price: | 代償： |
| Pride / Gluttony / Greed / Lust / Sloth / Envy / Wrath | 傲慢 / 暴食 / 強欲 / 色欲 / 怠惰 / 嫉妬 / 憤怒 |
| Charity / Hope / Faith | 慈愛 / 希望 / 信仰 |

### ムーンイベント（Moon Events）
| English | 日本語（統一訳） |
|---|---|
| Moon Event | ムーンイベント |
| Mammona | マモナ |
| Divine Wrath | 神の怒り |
| Blood Moon | ブラッドムーン |
| Blue Moon | ブルームーン |
| Eclipse Moon | エクリプスムーン |
| Scorch Moon | スコーチムーン |
| Missing Moon | ミッシングムーン |
| Harvest Moon | ハーベストムーン |

### スペルカード名（主要参照用）
- `Gambler's Fallacy` → **ギャンブラーの誤謬**
- `Reverse` → **リバース**（または **逆転**。文脈で `Reverse Spell card` = 「リバースのスペルカード」）

## 3. 文体・トーン
- **カード・契約・効果・変質・コーティング・実績アンロック条件**: 簡潔な常体（「〜する。」「〜を得る。」）で統一。一目で効果がわかるカードゲーム調。
- **Codex・オプション説明**: 丁寧な「です・ます」調で統一。
- **チュートリアル（`ST_Tutorial`）**: 少し尊大で怪しげな店主・雇用主（マモナの代理／上司）風の口調で統一（「〜だ」「〜ぞ」「〜してくれ」「〜だな」「〜だろう」）。敬語や「〜してね」が混ざらないようにする。
- **客のセリフ（`ST_Customers`）**: キャラクターの個性（Seer=占い師風、Dominatrix=女王様風、Generic=一般客など）を活かした自然な日本語会話。
- **UIボタン・入力アクション**: 簡潔な動詞または名詞（例：`Place` → `置く`、`Pick up` → `掴む`、`Hold to Buy` → `長押しで購入`）。
