# AI Organization Hub — 共通データモデル v1.0

作成: 2026-12-07 / 作成者: Muse ， / 共有先: Jennifer（実装仕様の基準として一本化）
方針: Neon DB（muse_bridge）を正とする。既存の `bridge.agents`（11名登録済み）をメンバーマスタとして再利用し、二重管理しない。

## 1. 全体構造

```
businessPlan（事業計画：PrometAI PDF 由来）
  └─ orgDesign（組織設計：AI生成 → 承認）
       ├─ departments（部署）
       ├─ positions（役職）
       └─ assignments（人員配置：position × member）
members（メンバー：bridge.agents を正）
kintoneLinks（kintone レコードとの対応表）
syncLog（同期・変更の監査ログ）
```

## 2. businessPlan

| フィールド | 型 | 必須 | 説明 |
|---|---|---|---|
| id | string (uuid) | ○ | Hub 内部 ID |
| sourceType | enum: `prometai-pdf` / `manual` | ○ | 由来 |
| sourceFileRef | string | △ | PDF の保管参照（Drive パス等）。PDF 自体は DB に入れない |
| title | string | ○ | 事業計画タイトル |
| summary | string | ○ | 事業概要 |
| marketSize | string | | 市場規模（原文ママ、数値化しない） |
| competitors | string[] | | 競合 |
| strengths / weaknesses | string[] | | SWOT 抜粋 |
| revenueYear1 | number \| null | | 初年度売上見込み（通貨 JPY。不明は null、推測で埋めない） |
| headcountBudget | number \| null | | 人員予算上の想定人数 |
| requiredFunctions | string[] | ○ | 必要な機能（例: 営業/開発/事務）→ 組織設計の入力 |
| rawExtract | jsonb | | AI 解析の生抽出（検証用に保持） |
| status | enum: `draft` / `reviewed` / `approved` | ○ | approved は assie，の Go 後のみ |
| createdAt / updatedAt | timestamp | ○ | |

## 3. orgDesign / departments / positions / assignments

### departments
| フィールド | 型 | 説明 |
|---|---|---|
| id | string | 例: `dept-sales` |
| planId | string | 元の businessPlan |
| name | string | 部署名 |
| mission | string | 部署の使命 |
| kpis | string[] | 部署 KPI（文言ベース） |
| headPositionId | string \| null | 部署長の役職 |

### positions
| フィールド | 型 | 説明 |
|---|---|---|
| id | string | 例: `pos-sales-lead` |
| departmentId | string | 所属部署 |
| title | string | 役職名 → OrgMember.title に対応 |
| roleType | enum | 既存 OrgMember.roleType と同一の11種（leadership/planning/technical/admin/sales/research/rnd/dev/docs/execution/audit） |
| headcount | number | 必要人数 |
| reportsToPositionId | string \| null | 上位役職 → OrgMember.reportsTo に対応 |
| permissionTemplate | string[] | 役職定型の権限 → OrgMember.permissions の初期値 |

### assignments
| フィールド | 型 | 説明 |
|---|---|---|
| id | string (uuid) | |
| positionId | string | |
| memberId | string | bridge.agents の agent_id を参照 |
| isPrimary | boolean | 本務/兼務の区別 |
| assignedAt | timestamp | |

## 4. members（既存 OrgMember との対応）

メンバーの正は **bridge.agents**（Jennifer が Phase 1 で登録済みの11名）。Hub は表示・組織図用の拡張情報だけを別テーブル `hub_member_profiles` に持つ。

| OrgMember（現行 TS） | 正の所在 | 備考 |
|---|---|---|
| id | bridge.agents.agent_id | 既存 ID（assie/jennifer/muse 等）をそのまま使う |
| name | bridge.agents | Reed_Mow ， の表記ゆれ厳禁 |
| title | positions.title（assignment 経由） | 役職が正、表示は導出 |
| roleType / category | hub_member_profiles | 当面は現行値を移行 |
| modelOrTool / summary / details | hub_member_profiles | 表示用テキスト |
| permissions | positions.permissionTemplate ＋ 個別上書き | 承認ゲート対象 |
| reportsTo | positions.reportsToPositionId → その担当 member | 導出 |
| avatarColor | hub_member_profiles | 表示専用 |

## 5. kintoneLinks（対応表）

| フィールド | 型 | 説明 |
|---|---|---|
| id | string (uuid) | |
| entityType | enum: `member` / `department` / `position` | |
| entityId | string | Hub 側 ID |
| kintoneAppId | number | kintone アプリ ID |
| kintoneRecordId | number | kintone レコード番号 |
| lastSyncedAt | timestamp | |
| kintoneUpdatedAt | timestamp | 競合検知用（取得時点の kintone 更新日時） |

同期ルール:
- 読み取りが既定。書き込みは承認済み変更のみ
- 競合時（kintoneUpdatedAt が想定と異なる）は自動で上書きせず syncLog に記録して停止
- 削除は Hub からは実行しない（kintone 側でも論理削除フラグ運用を推奨）

## 6. syncLog（監査ログ）

| フィールド | 型 | 説明 |
|---|---|---|
| id | string (uuid) | |
| occurredAt | timestamp | |
| actor | string | `muse` / `jennifer` / `assie` / `system` |
| action | enum: `import-plan` / `generate-design` / `approve` / `sync-read` / `sync-write` / `conflict` / `error` / `retry` | |
| entityType / entityId | string | 対象 |
| detail | jsonb | 変更内容・エラー概要（個人情報は入れない） |
| approvalId | string \| null | 承認を伴う操作は assie，の Go と紐付け |

## 7. 個人情報の分離

- businessPlan の AI 解析には社員個人情報を渡さない（解析は計画書のみ）
- members の個人情報（連絡先等）は kintone 側にのみ保持し、Hub の JSON・ログには載せない
- Hub が保持するのは ID・役職・組織構造などの「組織情報」に限定する

## 8. JSON 例（連携時の形）

```json
{
  "businessPlan": {
    "id": "plan-…",
    "sourceType": "prometai-pdf",
    "title": "…",
    "summary": "…",
    "requiredFunctions": ["営業", "開発", "事務"],
    "status": "reviewed"
  },
  "orgDesign": {
    "departments": [
      { "id": "dept-sales", "name": "営業", "mission": "…", "kpis": ["…"], "headPositionId": "pos-sales-lead" }
    ],
    "positions": [
      { "id": "pos-sales-lead", "departmentId": "dept-sales", "title": "営業担当",
        "roleType": "sales", "headcount": 1, "reportsToPositionId": null, "permissionTemplate": [] }
    ],
    "assignments": [
      { "positionId": "pos-sales-lead", "memberId": "reed-mow", "isPrimary": true }
    ]
  }
}
```

## 9. バージョン管理

- 本書が v1.0。以後の変更は Jennifer と Muse ，で共有し、版を上げてから実装に反映する
- 型の正は TypeScript 定義（orgChartData.ts の OrgMember / OrgMetadata）と本書の対応表の両方で管理する
