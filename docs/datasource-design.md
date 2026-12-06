# rubicure gem脱却の設計メモ

## 経緯

rubicureライブラリはRubyの実装としての正しさを追求しているが、肝心のデータに間違いがあり方向性の違いを感じたため、自前のデータソースに切り替えることにした。

## データソース

- girls / series / singers でそれぞれ別のGoogle Spreadsheetを使用
  - [girls用スプレッドシート](https://docs.google.com/spreadsheets/d/1Tba5B-l2zwLkYs-SRhI_whKHNY86CYmlIp_Xu6WPILk/edit)
  - [series用スプレッドシート](https://docs.google.com/spreadsheets/d/1BLJXOFMqayF75-sVLJY56XwnNhmyck_RGRLWKm3wXB4/edit)
  - [singers用スプレッドシート（プリキュア歌手辞書）](https://docs.google.com/spreadsheets/d/1ZAtmhHN5mTsmRUB5yekBDEHC6G5fw8vWvCp14vkSNB8/edit)
- GAS (Google Apps Script) でJSON APIとして公開
- GASのコードは `gas/girls/`, `gas/series/`, `gas/singers/` で管理し、claspでデプロイ
- Rakeタスクでpush/deployが可能:
  - `rake clasp:girls:push` / `rake clasp:series:push` / `rake clasp:singers:push` — コードをpush
  - `rake clasp:girls:deploy` / `rake clasp:series:deploy` / `rake clasp:singers:deploy` — push後にdeploy

## スプレッドシート構成

### girlsスプレッドシート

| カラム | 内容 |
|---|---|
| `key` | 識別キー (例: `cure_sword`) |
| `cure_name` | プリキュア名 (例: キュアソード) |
| `human_name` | 人間名 (例: 剣崎 真琴) |
| `cv` | 声優 |
| `nickname` | ニックネーム (カンマ区切り) |
| `nickname_unofficial` | 非公式ニックネーム (カンマ区切り) |
| `birthday` | 誕生日 (m/d形式) |
| `cv_birthday` | 声優誕生日 (m/d形式) |
| `title` | 称号 (例: 光の使者) |
| `favorites` | 好きなもの・趣味 (カンマ区切り・例: キュアアルカナ → `アイス`)。⚠ 全員ぶんは揃っていない（空は「載せていない」で「無い」ではない・#400）。API は配列で返す |
| `catchphrase` | 名乗り (例: みなぎる愛！キュアハート！)。⚠ 列だけ先に足した（2026-12-07・#400）。空は null |
| `color` | テーマカラー (例: ピンク)。空は null |
| `motif` | モチーフ (例: ハート・トランプ)。空は null |

### seriesスプレッドシート

| カラム | 内容 | 使用 |
|---|---|---|
| `series` | シリーズ名 (例: ドキドキ!プリキュア) | o |
| `nicknames` | ニックネーム (カンマ区切り) | aliasesのみ |
| `related_series` | 関連シリーズ (カンマ区切り) | aliasesのみ |
| `key` | 識別キー (例: `dokidoki`) | o |

### singersスプレッドシート（プリキュア歌手辞書）

| カラム | 内容 |
|---|---|
| `name` | 歌手・グループ名 (例: 宮本 佳那子) |
| `members` | グループの構成員 (カンマ区切り。ソロ名義は空) |

⚠ **`key` 列を持たない。**識別子は `name` そのもの（人名に機械的なキーを振る意味が薄く、スプレッドシートの列を増やすことになるため）。

⚠⚠ **表記の揺れは `Datasource.normalize_name` が吸収する。**スプレッドシートは「宮本 佳那子」のように姓名の間に空白を持つが、iTunes 由来の曲データの名義は「宮本佳那子」。NFKC 正規化して空白を落として比較する。**利用側でそれぞれ正規化を書かせない。**

## GAS APIエンドポイント

### girls (`gas/girls/`)

- `?action=girls` — 全プリキュアの詳細データ (JSON配列)
- パラメータなし — 名前の関連付けマップ (既存互換)

### series (`gas/series/`)

- `?action=series` — 全シリーズデータ (JSON配列、`key`と`series`のみ)
- パラメータなし — ニックネーム/関連シリーズのマッピング (既存互換)

### singers (`gas/singers/`)

- `?action=singers`（既定） — 全歌手データ (JSON配列、`name` と `members`)
- `?action=index` — 歌手名の配列

## 新しいスプレッドシートを足すとき

⚠ **GAS プロジェクトの作成とデプロイは Google アカウントの操作なので、リポジトリ側だけでは完結しない。**

1. `gas/{name}/` に `main.gs` / `appsscript.json` / `.clasp.json` を置く
2. ⚠ **対象のスプレッドシートを開き、拡張機能 → Apps Script でコンテナバインドのプロジェクトを作る**（スタンドアロンだと `SpreadsheetApp.getActiveSpreadsheet()` が nil になる）
3. そのプロジェクトの **スクリプト ID** を `gas/{name}/.clasp.json` の `scriptId` に書く
4. `rake clasp:{name}:push` → `rake clasp:{name}:deploy`
   - ⚠ deploy タスクが `config/application.yaml` の `/gas/{name}/url` を自動で書き換える
5. `app/task/clasp.rb` の対象リストに `{name}` を足す
6. `Datasource#fetch_{name}` / `{Name}Tool` / `Controller` のルート / `config` の `tools` を足す

⚠ **デプロイのアクセス設定は `ANYONE_ANONYMOUS`**（`appsscript.json`）。cure-api は認証を持たない公開 API なので、GAS 側も匿名アクセスで揃える。

## Ruby側の構成

- `Datasource` — GAS APIからデータを取得しキャッシュするシングルトン
- `Girl` — 各プリキュアのデータラッパー。rubicureの`Girl`互換メソッドを提供
- 各Tool/Calendarクラスは `Datasource.instance` 経由でデータにアクセス

## rubicureからの主な変更点

- `Precure.all` → `Datasource.instance.girls`
- `::Rubicure::Girl.find(sym)` → `Datasource.instance.find_girl(name)`
- `::Rubicure::Series.find(sym)` → `Datasource.instance.find_series(name)`
- `transform_message` は廃止 (スプレッドシートに該当データなし)

## 設定

`config/application.yaml` にGAS URLをgirls/series別に設定:

```yaml
gas:
  girls:
    url: https://script.google.com/macros/s/DEPLOYMENT_ID/exec
  series:
    url: https://script.google.com/macros/s/DEPLOYMENT_ID/exec
```
