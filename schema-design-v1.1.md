# AI Organization Hub — SQLスキーマ設計 v1.1（改訂差分）

作成: 2026-12-07 / 作成者: Muse ， / きっかけ: Jennifer の Neon 既存構造確認（読み取り専用）
状態: **設計のみ。本番DBへの適用は行わない**。本書は schema-design-v1.md（v1.0）の差分であり、記載のない部分は v1.0 が有効。

## 改訂理由

Jennifer が Neon DB を確認し、次が確定した：
- プロジェクト: assie-muse-jennifer-bridge / DB: muse_bridge / ブランチ: main
- **bridge.agents の主キーは `agent_key`（TEXT, NOT NULL）、制約名 agents_pkey、登録11件**
- agent_key 一覧: assie / jennifer / muse / jenny / chloe / rain / manus / sakana_kun / ashi_ne / reed_mow / neon_auditor

アプリ側 ID（orgChartData.ts）と agent_key は **4名分が異なる**。どちらの ID も変更しないため、profiles は2つの識別子を持つ設計に改める。

## ID 対応表（確定）

| app_member_id（アプリ側・不変） | agent_key（DB側・不変） |
|---|---|
| assie | assie |
| jennifer | jennifer |
| muse | muse |
| jenny | jenny |
| chloe | chloe |
| rain | rain |
| manus | manus |
| ashi-ne | **ashi_ne** |
| reed-mow | **reed_mow** |
| sakana-kun | **sakana_kun** |
| neon | **neon_auditor** |

## 差分1: hub_member_profiles の再定義（v1.0 の 1-1 を置き換え）

```sql
CREATE TABLE bridge.hub_member_profiles (
  agent_key       TEXT PRIMARY KEY
                  REFERENCES bridge.agents (agent_key) ON DELETE RESTRICT,
  app_member_id   TEXT NOT NULL UNIQUE,
  name            TEXT NOT NULL,
  title           TEXT NOT NULL,
  role_type       TEXT NOT NULL CHECK (role_type IN
    ('leadership','planning','technical','admin','sales','research','rnd','dev','docs','execution','audit')),
  category        TEXT NOT NULL CHECK (category IN
    ('executive','ai-core','support','operations','audit')),
  model_or_tool   TEXT NOT NULL DEFAULT '',
  summary         TEXT NOT NULL DEFAULT '',
  details         TEXT[] NOT NULL DEFAULT '{}',
  permissions     TEXT[] NOT NULL DEFAULT '{}',
  reports_to_name TEXT,
  avatar_color    TEXT NOT NULL DEFAULT '',
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_hub_profiles_app_id ON bridge.hub_member_profiles (app_member_id);
```

- v1.0 で「後付け」としていた FK（fk_profiles_agent）は、主キーが確定したため**作成時に直接設定**する形に変更
- 表示名（name）は DB 側の表記（assie， / Ashi-ne， / Reed_Mow ， など全角）とアプリ側ソースの表記（半角）が異なる可能性があるため、**どちらにも寄せず現行値を保持**し、正本の確定までは変更しない。識別は agent_key で行う

## 差分2: hub_assignments の参照先（v1.0 の 1-7 を置き換え）

```sql
CREATE TABLE bridge.hub_assignments (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  position_id TEXT NOT NULL REFERENCES bridge.hub_positions(id) ON DELETE CASCADE,
  member_id   TEXT NOT NULL REFERENCES bridge.agents (agent_key) ON DELETE RESTRICT,
  is_primary  BOOLEAN NOT NULL DEFAULT true,
  assigned_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (position_id, member_id)
);
```

- member_id は agent_key を参照する（アプリ側 ID は使わない）。API 変換時に app_member_id へ読み替える

## 差分3: OrgMember 互換 API の変換（v1.0 §5 の該当行を置き換え）

| OrgMember フィールド | 変換元（v1.1） |
|---|---|
| id | profiles.**app_member_id**（アプリ側 ID を返す。agent_key は返さない） |
| その他 | v1.0 の変換仕様通り |

## 差分4: シード

- `seed-v1.1.sql` を使用する（seed-v1.sql は破棄対象ではなく履歴として保持）
- profiles の INSERT は agent_key と app_member_id の両方を指定し、ON CONFLICT (agent_key) DO NOTHING
- metadata / gates のシードは v1.0 から変更なし

## ロールバックへの影響

- v1.0 §6 の手順はそのまま有効。追加点: profiles の FK は agents への RESTRICT のため、profiles を残したまま agents 側の行は削除できない（意図した保護）

## 残る未完了項目（Jennifer 整理）

- [ ] Muse の SQL 全文と実 DB 定義の照合
- [ ] 検証ブランチでの移行テスト
- [ ] API 実装
- 検証が通るまでは本番適用しない
