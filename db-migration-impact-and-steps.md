# 組織図アプリ Neon DB 駆動化 — 影響範囲と実装手順

作成: 2026-12-07 / 担当: Muse ， / 状態: 調査のみ（コード変更・DB移行は未実行）
対象: ASSIE Office Org Chart（Remix ソースで確認、正本は AI Studio 同期リポジトリ）

## 1. 現状

- 組織データは `src/data/orgChartData.ts`（272行、メンバー14エントリ）にハードコード
- サーバー（server.ts）の API は `/api/chat` と `/api/agent-task` のみ。組織データ用 API はなし
- Neon DB（muse_bridge）には bridge.agents 等が既にあるが、アプリ本体は未接続

## 2. 影響範囲（orgChartData を参照する 8 ファイル）

| ファイル | 参照内容 | 影響度 |
|---|---|---|
| src/App.tsx | ORG_METADATA（表示名・公式サイト・プロジェクト名） | 中 |
| src/components/OrgChartGrid.tsx | ORG_MEMBERS（組織図描画、assie/jennifer/muse を ID で特定） | 高 |
| src/components/AgentDelegationPanel.tsx | ORG_MEMBERS（委任先の選択・表示） | 高 |
| src/components/LiveOperationsMonitor.tsx | ORG_MEMBERS / ORG_METADATA.supporters（稼働表示） | 中 |
| src/components/OfficeAutomationRoadmap.tsx | ORG_MEMBERS / ORG_METADATA | 中 |
| src/components/MemberModal.tsx | OrgMember 型（詳細モーダル） | 低（型のみ） |
| src/components/DocumentViewerModal.tsx | ORG_METADATA（PDF パス・組織名・日付） | 低 |
| src/components/GateSimulator.tsx | orgChartData 参照あり | 低〜中（要精査） |

ポイント:
- 全コンポーネントが **同期的に** ORG_MEMBERS / ORG_METADATA を読んでいる（import した定数をそのまま描画）
- ID 直書きの依存がある（OrgChartGrid の president='assie' 等）→ ID は移行後も変えないことが必須条件

## 3. 移行方針（壊さないための原則）

1. **インターフェースを変えない**: データ取得層だけを差し替え、コンポーネントの見た目・props は現行維持
2. **フォールバック常備**: DB/API が落ちても現行の静的データで表示できる状態を最後まで残す
3. **ID 不変**: bridge.agents の agent_id と現行 OrgMember.id を一致させる（既に同じ体系）
4. **段階ごとに動作確認**: 1ステップごとにプレビューで表示確認してから次へ

## 4. 実装手順（案）

- **Step 1: DB 側準備**（Jennifer 担当領域と調整）
  - Neon DB に `hub_member_profiles` 等を追加（共通データモデル v1.0 参照）
  - 現行 orgChartData.ts の内容をシードデータとして投入（読み取り専用で検証）
- **Step 2: API 追加**（アプリ側、読み取りのみ）
  - server.ts に `GET /api/org/members` と `GET /api/org/metadata` を追加
  - 応答形式は現行 OrgMember / OrgMetadata と完全互換にする
- **Step 3: 取得層の導入**
  - `useOrgData` フックを新設： API から取得し、失敗時は静的データにフォールバック
  - まず LiveOperationsMonitor など影響の小さい画面から差し替え
- **Step 4: 主要画面の移行**
  - OrgChartGrid / AgentDelegationPanel を順に差し替え、各ステップで表示確認
- **Step 5: 静的データの扱い決定**
  - フォールバックとして残すか、シード専用に格下げするかは動作安定後に判断

## 5. リスクと対策

| リスク | 対策 |
|---|---|
| AI Studio 環境から Neon DB への接続情報（接続文字列）の管理 | サーバー側 env のみ。クライアントに渡さない |
| 非同期化で初期表示が遅れる/崩れる | フォールバック先行描画＋取得後に差し替え |
| bridge.agents と表示データの二重管理化 | 正は bridge.agents、表示拡張は hub_member_profiles に分離（データモデル v1.0 §4） |
| AI Studio の双方向 GitHub 同期との競合 | 変更は正本リポジトリ側で管理し、同期方向を確認してから着手 |

## 6. 未決事項

- Step 1 のテーブル作成は Jennifer 側の作業とするか、Muse ，側で SQL 案を作成するか
- 着手タイミング（Phase 0 の他作業との優先順位）

※ 本書は調査・提案まで。コード変更・DB移行の実行は assie，の個別 Go が前提。
