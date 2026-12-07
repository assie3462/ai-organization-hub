# AI Organization Hub — 現状調査・実現可能性評価レポート

作成: 2026-12-07 / 担当: Muse ， / 依頼: assie，（Muse向け開発依頼書に基づく）

## 結論サマリー

| 項目 | 評価 | 備考 |
|---|---|---|
| 既存組織図アプリの構造確認 | ○ 完了 | 下記 §1 |
| PrometAI の API 連携 | × 公開APIなし | PDF受け渡しが現実解（§2） |
| PrometAI の PDF 受け渡し | ○ 可能 | 有料プランで PDF エクスポート可 |
| kintone REST API 連携設計 | ○ 標準方式で可能 | kintone 契約が前提（§3） |
| 共通データモデル設計 | ○ 叩き台作成 | §4 |
| 全自動化アーキテクチャ | △ 段階導入なら可能 | §5。完全自動は PrometAI 側がボトルネック |

## §1 既存組織図アプリ（確認済み）

- 技術構成: React 19 + Vite + TypeScript + Tailwind 4、Express サーバー（server.ts）
- API: `POST /api/chat`（AI相談）、`POST /api/agent-task`（業務委任）。どちらもサーバー側 Gemini 呼び出し
- 組織データ: `src/data/orgChartData.ts` にハードコード（DB未接続）
  - `OrgMember`: id / name / title / roleType（11種）/ category（5種）/ modelOrTool / summary / details[] / permissions[] / reportsTo / avatarColor
  - `OrgMetadata`: orgName / location / systemName / projectName / date / pdfPath / officialWebsite / supporters[]
- 共有バックエンドは Neon DB（muse_bridge）が既に存在し、bridge.agents 等を保持 → **Hub のデータ基盤は Neon DB を正とするのが自然**
- 課題: アプリ本体に永続化・外部連携の仕組みがない。データはコード内定義のため、Hub 化には「データ外部化（Neon DB 駆動）」が最初の改修になる

## §2 PrometAI 連携可能性（調査結果）

- **公開 API は提供されていない**（複数ソースで一致: Software Finder / ColdIQ / Agent Skills Atlas 等）
- 連携として公表されているのは QuickBooks / NetSuite 等の ERP 連携で、**Enterprise 向け個別対応**（sales@prometai.app への相談制・有料）
- パートナー向けには Headless API / ホワイトラベルのライセンス提供の言及あり（代理店・プラットフォーム事業者向け、個別契約）
- プラン: 無料 Explore（事業計画1件・月25 AIリクエスト）、有料は $55/月〜（PDF エクスポートは有料プラン）
- **現実解: PrometAI から PDF（または PPT）をエクスポート → Hub 側で AI 解析して構造化 JSON に変換**。依頼書 §2① にある「PDFなどによる事業計画データの受け渡し」と一致する
- 注意: PDF 解析はレイアウト依存で精度に限界があるため、変換結果は必ず人間（または Jennifer）の確認を挟む設計にする

## §3 kintone 連携方式（設計概要）

- 前提: kintone 契約（スタンダードコース等）＋ サブドメイン発行が未実施。**契約は有料**（無料優先方針との調整が必要。30日間無料お試しあり）
- 連携方式:
  - 取得: kintone REST API（レコード取得 API）＋ APIトークン認証（アプリ単位）
  - 変更検知: kintone Webhook（レコード追加・編集・削除イベント）→ Hub 側エンドポイントで受信
  - 書き込み: レコード登録・更新 API。**削除と重要変更は承認ゲート必須**（依頼書 §6 の方針通り）
- アプリ設計（kintone 側）: 社員マスタ / 部署マスタ / 役職マスタ / 業務管理 / KPI管理 の5アプリ構成を想定
- 競合・重複防止: レコード番号＋更新日時での楽観ロック相当の照合、同期ログを Neon DB に記録

## §4 共通データモデル（叩き台）

```json
{
  "businessPlan": {
    "id": "plan-2026-001",
    "source": "prometai-pdf",
    "title": "事業計画タイトル",
    "summary": "事業概要",
    "market": { "size": "...", "competitors": ["..."] },
    "financials": { "revenueYear1": 0, "headcountBudget": 0 },
    "requiredFunctions": ["営業", "開発", "事務"]
  },
  "orgDesign": {
    "departments": [
      { "id": "dept-sales", "name": "営業", "mission": "...", "kpis": ["..."], "head": "member-id" }
    ],
    "positions": [
      { "id": "pos-sales-lead", "departmentId": "dept-sales", "title": "営業担当", "headcount": 1 }
    ]
  },
  "members": [
    { "id": "member-001", "name": "...", "positionId": "pos-sales-lead", "kintoneRecordId": 123 }
  ]
}
```

- `members` は既存 `OrgMember` へマッピング可能（title ← position.title、reportsTo ← 上位 position の担当者、permissions は役職テンプレートから付与）
- kintone 側レコードとは `kintoneRecordId` で相互参照し、Neon DB を対応表の正とする

## §5 アーキテクチャ提案（段階導入）

- **Phase 0（読み取り専用テスト）**: PrometAI の PDF を手動投入 → AI 解析 → 組織設計 JSON の生成 → 組織図アプリに下書き表示（保存しない）。整合性と解析精度を評価
- **Phase 1**: kintone 読み取り連携（社員・部署の取得と組織図への反映、同期ログ）
- **Phase 2**: 承認付き書き込み（組織変更案 → assie， の Go → kintone 反映）
- **Phase 3**: 変更検知（Webhook）と KPI 連携、エラー時リトライ・通知
- 基盤: 変換エンジンは既存 Express サーバーに追加（/api/hub/*）、データの正は Neon DB、認証情報はサーバー側のみ保持

## §6 リスク・前提・未決事項

1. PrometAI のアカウント/プラン: 未確認。PDF エクスポートには有料プラン（$55/月〜）が必要な見込み → 無料優先方針との判断が必要
2. kintone 契約: 未契約。有料 SaaS であり、まず無料お試しで検証するのが安全
3. 個人情報: 社員情報を扱うため、kintone 側のアクセス権限設計と、AI 解析時に個人情報を渡さない分離設計が必要
4. PrometAI の Enterprise API は個別契約・有料のため、初期段階では対象外とする

## 次の判断ポイント（assie，）

- A: Phase 0（PDF 解析テスト）から始めるか
- B: PrometAI / kintone の契約判断（無料お試しの範囲で検証するか）
- C: 本レポートを Jennifer に共有するか（依頼書 §7-7）
