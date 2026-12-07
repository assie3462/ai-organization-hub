# AI Organization Hub — SQLスキーマ設計 v1.0

作成: 2026-12-07 / 作成者: Muse ， / レビュー: Jennifer / 状態: **設計のみ。本番DBへの適用は行わない**
前提: Neon DB（muse_bridge、スキーマ bridge）に hub_* テーブルを追加する。既存の bridge.agents は変更しない。

## 1. CREATE TABLE SQL

```sql
-- ============================================================
-- AI Organization Hub schema v1.0 (design only — do not apply yet)
-- Target: Neon DB / database muse_bridge / schema bridge
-- ============================================================

-- 1-1. メンバー表示プロファイル（正は bridge.agents、これは表示拡張）
CREATE TABLE bridge.hub_member_profiles (
  agent_id        TEXT PRIMARY KEY,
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

-- 1-2. 組織メタデータ（単一行、id=1 固定）
CREATE TABLE bridge.hub_org_metadata (
  id               INTEGER PRIMARY KEY CHECK (id = 1),
  org_name         TEXT NOT NULL,
  location         TEXT NOT NULL DEFAULT '',
  system_name      TEXT NOT NULL DEFAULT '',
  project_name     TEXT NOT NULL DEFAULT '',
  as_of_date       TEXT NOT NULL DEFAULT '',
  pdf_path         TEXT NOT NULL DEFAULT '',
  official_website TEXT NOT NULL DEFAULT '',
  supporters       JSONB NOT NULL DEFAULT '[]',
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 1-3. ゲート定義（メンバーとは別管理）
CREATE TABLE bridge.hub_gates (
  id                TEXT PRIMARY KEY,
  gate_name         TEXT NOT NULL,
  target_scope      TEXT NOT NULL DEFAULT '',
  required_approval TEXT NOT NULL DEFAULT '',
  description       TEXT NOT NULL DEFAULT '',
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 1-4. 事業計画（PrometAI PDF 由来）
CREATE TABLE bridge.hub_business_plans (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  source_type       TEXT NOT NULL CHECK (source_type IN ('prometai-pdf','manual')),
  source_file_ref   TEXT,
  title             TEXT NOT NULL,
  summary           TEXT NOT NULL DEFAULT '',
  market_size       TEXT,
  competitors       TEXT[] NOT NULL DEFAULT '{}',
  revenue_year1_jpy BIGINT,
  headcount_budget  INTEGER,
  required_functions TEXT[] NOT NULL DEFAULT '{}',
  raw_extract       JSONB,
  status            TEXT NOT NULL DEFAULT 'draft'
                    CHECK (status IN ('draft','reviewed','approved')),
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 1-5. 部署
CREATE TABLE bridge.hub_departments (
  id               TEXT PRIMARY KEY,
  plan_id          UUID REFERENCES bridge.hub_business_plans(id) ON DELETE SET NULL,
  name             TEXT NOT NULL,
  mission          TEXT NOT NULL DEFAULT '',
  kpis             TEXT[] NOT NULL DEFAULT '{}',
  head_position_id TEXT,
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 1-6. 役職
CREATE TABLE bridge.hub_positions (
  id                    TEXT PRIMARY KEY,
  department_id         TEXT NOT NULL REFERENCES bridge.hub_departments(id) ON DELETE CASCADE,
  title                 TEXT NOT NULL,
  role_type             TEXT NOT NULL CHECK (role_type IN
    ('leadership','planning','technical','admin','sales','research','rnd','dev','docs','execution','audit')),
  headcount             INTEGER NOT NULL DEFAULT 1 CHECK (headcount >= 0),
  reports_to_position_id TEXT REFERENCES bridge.hub_positions(id) ON DELETE SET NULL,
  permission_template   TEXT[] NOT NULL DEFAULT '{}',
  created_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at            TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- departments.head_position_id の FK は positions 作成後に付与（循環参照の回避）
ALTER TABLE bridge.hub_departments
  ADD CONSTRAINT fk_departments_head_position
  FOREIGN KEY (head_position_id) REFERENCES bridge.hub_positions(id) ON DELETE SET NULL;

-- 1-7. 人員配置
CREATE TABLE bridge.hub_assignments (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  position_id TEXT NOT NULL REFERENCES bridge.hub_positions(id) ON DELETE CASCADE,
  member_id   TEXT NOT NULL,
  is_primary  BOOLEAN NOT NULL DEFAULT true,
  assigned_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (position_id, member_id)
);

-- 1-8. kintone 対応表
CREATE TABLE bridge.hub_kintone_links (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  entity_type       TEXT NOT NULL CHECK (entity_type IN ('member','department','position')),
  entity_id         TEXT NOT NULL,
  kintone_app_id    INTEGER NOT NULL,
  kintone_record_id INTEGER NOT NULL,
  last_synced_at    TIMESTAMPTZ,
  kintone_updated_at TIMESTAMPTZ,
  UNIQUE (entity_type, entity_id),
  UNIQUE (kintone_app_id, kintone_record_id)
);

-- 1-9. 同期・監査ログ（個人情報は入れない）
CREATE TABLE bridge.hub_sync_log (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  occurred_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  actor       TEXT NOT NULL CHECK (actor IN ('muse','jennifer','assie','system')),
  action      TEXT NOT NULL CHECK (action IN
    ('import-plan','generate-design','approve','sync-read','sync-write','conflict','error','retry')),
  entity_type TEXT,
  entity_id   TEXT,
  detail      JSONB NOT NULL DEFAULT '{}',
  approval_id TEXT
);
```

## 2. 外部キー・インデックス・制約一覧

### 外部キー
| 制約名（自動/明示） | 参照元 | 参照先 | 削除時 |
|---|---|---|---|
| hub_member_profiles_pkey | agent_id | ※ bridge.agents への FK は §3 の確認後に追加 | — |
| fk_departments_head_position | hub_departments.head_position_id | hub_positions.id | SET NULL |
| hub_departments_plan_id_fkey | hub_departments.plan_id | hub_business_plans.id | SET NULL |
| hub_positions_department_id_fkey | hub_positions.department_id | hub_departments.id | CASCADE |
| hub_positions_reports_to_position_id_fkey | hub_positions.reports_to_position_id | hub_positions.id | SET NULL |
| hub_assignments_position_id_fkey | hub_assignments.position_id | hub_positions.id | CASCADE |

### インデックス
```sql
CREATE INDEX idx_hub_positions_department   ON bridge.hub_positions (department_id);
CREATE INDEX idx_hub_assignments_member     ON bridge.hub_assignments (member_id);
CREATE INDEX idx_hub_assignments_position   ON bridge.hub_assignments (position_id);
CREATE INDEX idx_hub_kintone_links_entity   ON bridge.hub_kintone_links (entity_type, entity_id);
CREATE INDEX idx_hub_sync_log_occurred      ON bridge.hub_sync_log (occurred_at DESC);
CREATE INDEX idx_hub_sync_log_entity        ON bridge.hub_sync_log (entity_type, entity_id);
CREATE INDEX idx_hub_plans_status           ON bridge.hub_business_plans (status);
```

### 主な制約
- role_type / category / status / actor / action は CHECK で列挙固定（現行 TS 型と一致）
- hub_org_metadata は id=1 の CHECK で単一行を保証
- hub_assignments は (position_id, member_id) UNIQUE で二重配置を防止
- hub_kintone_links は Hub 側・kintone 側の両方に UNIQUE（1対1対応を保証）
- 金額・人数は「不明 = NULL」。推測値の投入を禁止（運用ルールとして明記）

## 3. bridge.agents との関連付け仕様

- **正は bridge.agents**。hub_member_profiles.agent_id は bridge.agents の agent_id と同一値を保持する
- ⚠️ **要確認（Jennifer の既存構造確認ステップで確定）**: bridge.agents の主キー列名・型。想定は `agent_id TEXT`。確定後に以下の FK を追加する：
```sql
ALTER TABLE bridge.hub_member_profiles
  ADD CONSTRAINT fk_profiles_agent
  FOREIGN KEY (agent_id) REFERENCES bridge.agents (agent_id) ON DELETE RESTRICT;
```
- FK を張るまでは、整合性は「シード投入時の突合」と「定期的な LEFT JOIN 監査クエリ」で担保する：
```sql
-- 監査: profiles にあって agents に無い ID（あってはならない）
SELECT p.agent_id FROM bridge.hub_member_profiles p
LEFT JOIN bridge.agents a ON a.agent_id = p.agent_id WHERE a.agent_id IS NULL;
```
- hub_assignments.member_id も同じ agent_id 体系を参照する（FK は profiles 経由で間接担保。当面 FK なし、監査クエリ対象）
- **既存11名の ID と表記は一切変更しない**。シードは orgChartData.ts の文字列をバイト単位でコピーする（氏名のカンマは現行ソース通り半角 `,`。例: `Reed_Mow,` — 勝手に全角化しない）

## 4. シード SQL

別ファイル `seed-v1.sql`（同フォルダ）:
- hub_member_profiles: 現行11名分（id / name / title / roleType / category / modelOrTool / summary / details / permissions / reportsTo / avatarColor を現行値のまま投入、ON CONFLICT DO NOTHING）
- hub_org_metadata: 現行 ORG_METADATA を単一行で投入（supporters は JSONB）
- hub_gates: GATE_RULES 3件を投入
- いずれも冪等（再実行しても既存行を上書きしない）

## 5. OrgMember 互換 API のデータ変換仕様

新 API（読み取り専用）:
- `GET /api/org/members` → OrgMember[]（現行型と完全互換）
- `GET /api/org/metadata` → OrgMetadata（現行型と完全互換）

変換ルール（DB → OrgMember）:
| OrgMember フィールド | 変換元 | 変換 |
|---|---|---|
| id | hub_member_profiles.agent_id | そのまま |
| name | profiles.name | そのまま（表記不変） |
| title | profiles.title | 当面は profiles が正。将来は positions.title（assignment 経由）に切替 |
| roleType | profiles.role_type | snake_case → camelCase のキー変換のみ |
| category | profiles.category | そのまま |
| modelOrTool | profiles.model_or_tool | キー変換のみ |
| summary / details / permissions | profiles 同名列 | TEXT[] → string[] そのまま |
| reportsTo | profiles.reports_to_name | 現行は「表示名」文字列。ID 化は将来フェーズ（互換のため当面は名前のまま返す） |
| avatarColor | profiles.avatar_color | そのまま |

OrgMetadata も同方式（supporters は JSONB → 配列オブジェクト）。
取得失敗時はクライアントが静的データ（現行 orgChartData.ts）にフォールバックする（移行方針書 §3）。

## 6. ロールバック手順

前提: 適用は必ず Neon の検証用ブランチで先行実施し、本番反映は assie，の承認後。

1. **テーブル作成の巻き戻し**（データ投入前）: 作成と逆順に DROP する
```sql
DROP TABLE IF EXISTS bridge.hub_sync_log;
DROP TABLE IF EXISTS bridge.hub_kintone_links;
DROP TABLE IF EXISTS bridge.hub_assignments;
ALTER TABLE bridge.hub_departments DROP CONSTRAINT IF EXISTS fk_departments_head_position;
DROP TABLE IF EXISTS bridge.hub_positions;
DROP TABLE IF EXISTS bridge.hub_departments;
DROP TABLE IF EXISTS bridge.hub_business_plans;
DROP TABLE IF EXISTS bridge.hub_gates;
DROP TABLE IF EXISTS bridge.hub_org_metadata;
DROP TABLE IF EXISTS bridge.hub_member_profiles;
```
2. **シード投入後の巻き戻し**: hub_* は新規テーブルのため、行削除で原状回復できる（既存テーブルに一切触れていない）
```sql
TRUNCATE bridge.hub_member_profiles, bridge.hub_org_metadata, bridge.hub_gates;
```
3. **Neon ブランチ運用**: 検証ブランチで問題が出たらブランチごと破棄。本番ブランチには承認まで何も適用しない
4. **アプリ側の巻き戻し**: API 取得層はフォールバック付きのため、API を止めれば即座に現行の静的表示に戻る。コード側は差し替えた取得層の revert のみで復旧可能
5. **bridge.agents への影響**: 本設計では bridge.agents への書き込み・変更は一切なし（FK 追加のみ、削除も ALTER TABLE の DROP CONSTRAINT で可逆）

## 7. 次のステップ（Jennifer の実装順序に沿う）

1. Neon DB の既存構造確認（bridge.agents の主キー確定）← 次はここ
2. bridge.agents の既存11名を保護（変更禁止の明示）
3. 本 SQL 案のレビュー（Jennifer）
4. 検証用ブランチでテスト
5. 現行 OrgMember との互換性検証
6. 承認後に本番反映

※ 本書は設計成果物。DB への適用・コード変更は行っていない。
