-- ============================================================
-- AI Organization Hub — FINAL consolidated DDL v1.0+v1.1
-- Created: 2026-12-07 by Muse , / Reviewed by Jennifer
-- Target: Neon DB / database muse_bridge / schema bridge
-- *** Apply ONLY to a verification branch. NEVER to production
--     without assie,'s explicit approval. ***
-- ============================================================

-- 1. Member display profiles (source of truth for identity: bridge.agents)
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

-- 2. Org metadata (single row, id = 1)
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

-- 3. Gate rules (separate from members)
CREATE TABLE bridge.hub_gates (
  id                TEXT PRIMARY KEY,
  gate_name         TEXT NOT NULL,
  target_scope      TEXT NOT NULL DEFAULT '',
  required_approval TEXT NOT NULL DEFAULT '',
  description       TEXT NOT NULL DEFAULT '',
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 4. Business plans (from PrometAI PDF)
CREATE TABLE bridge.hub_business_plans (
  id                 UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  source_type        TEXT NOT NULL CHECK (source_type IN ('prometai-pdf','manual')),
  source_file_ref    TEXT,
  title              TEXT NOT NULL,
  summary            TEXT NOT NULL DEFAULT '',
  market_size        TEXT,
  competitors        TEXT[] NOT NULL DEFAULT '{}',
  revenue_year1_jpy  BIGINT,
  headcount_budget   INTEGER,
  required_functions TEXT[] NOT NULL DEFAULT '{}',
  raw_extract        JSONB,
  status             TEXT NOT NULL DEFAULT 'draft'
                     CHECK (status IN ('draft','reviewed','approved')),
  created_at         TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at         TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_hub_plans_status ON bridge.hub_business_plans (status);

-- 5. Departments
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

-- 6. Positions
CREATE TABLE bridge.hub_positions (
  id                     TEXT PRIMARY KEY,
  department_id          TEXT NOT NULL REFERENCES bridge.hub_departments(id) ON DELETE CASCADE,
  title                  TEXT NOT NULL,
  role_type              TEXT NOT NULL CHECK (role_type IN
    ('leadership','planning','technical','admin','sales','research','rnd','dev','docs','execution','audit')),
  headcount              INTEGER NOT NULL DEFAULT 1 CHECK (headcount >= 0),
  reports_to_position_id TEXT REFERENCES bridge.hub_positions(id) ON DELETE SET NULL,
  permission_template    TEXT[] NOT NULL DEFAULT '{}',
  created_at             TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at             TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_hub_positions_department ON bridge.hub_positions (department_id);

-- departments.head_position_id FK added after positions exists (circular reference)
ALTER TABLE bridge.hub_departments
  ADD CONSTRAINT fk_departments_head_position
  FOREIGN KEY (head_position_id) REFERENCES bridge.hub_positions(id) ON DELETE SET NULL;

-- 7. Assignments (member_id references bridge.agents.agent_key)
CREATE TABLE bridge.hub_assignments (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  position_id TEXT NOT NULL REFERENCES bridge.hub_positions(id) ON DELETE CASCADE,
  member_id   TEXT NOT NULL REFERENCES bridge.agents (agent_key) ON DELETE RESTRICT,
  is_primary  BOOLEAN NOT NULL DEFAULT true,
  assigned_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (position_id, member_id)
);
CREATE INDEX idx_hub_assignments_member   ON bridge.hub_assignments (member_id);
CREATE INDEX idx_hub_assignments_position ON bridge.hub_assignments (position_id);

-- 8. kintone links (1:1 both ways)
CREATE TABLE bridge.hub_kintone_links (
  id                 UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  entity_type        TEXT NOT NULL CHECK (entity_type IN ('member','department','position')),
  entity_id          TEXT NOT NULL,
  kintone_app_id     INTEGER NOT NULL,
  kintone_record_id  INTEGER NOT NULL,
  last_synced_at     TIMESTAMPTZ,
  kintone_updated_at TIMESTAMPTZ,
  UNIQUE (entity_type, entity_id),
  UNIQUE (kintone_app_id, kintone_record_id)
);
CREATE INDEX idx_hub_kintone_links_entity ON bridge.hub_kintone_links (entity_type, entity_id);

-- 9. Sync / audit log (never store personal information here)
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
CREATE INDEX idx_hub_sync_log_occurred ON bridge.hub_sync_log (occurred_at DESC);
CREATE INDEX idx_hub_sync_log_entity   ON bridge.hub_sync_log (entity_type, entity_id);

-- ============================================================
-- Verification queries (run after seed on the test branch)
-- ============================================================
-- V1: profile count must be 11
--   SELECT count(*) FROM bridge.hub_member_profiles;
-- V2: no profile without a matching agent (must be 0 rows)
--   SELECT p.agent_key FROM bridge.hub_member_profiles p
--   LEFT JOIN bridge.agents a ON a.agent_key = p.agent_key
--   WHERE a.agent_key IS NULL;
-- V3: ID mapping check (must return 11 rows)
--   SELECT agent_key, app_member_id, name FROM bridge.hub_member_profiles ORDER BY agent_key;
-- V4: metadata + gates (must be 1 and 3)
--   SELECT (SELECT count(*) FROM bridge.hub_org_metadata) AS metadata_rows,
--          (SELECT count(*) FROM bridge.hub_gates) AS gate_rows;

-- ============================================================
-- Seed handling note (per Jennifer's review):
-- - Initial load uses seed-v1.1.sql (ON CONFLICT DO NOTHING).
-- - Updates are a SEPARATE process: never re-run the initial seed
--   to apply changes. Update statements are to be written per change,
--   reviewed, and logged in hub_sync_log.
-- ============================================================

-- ============================================================
-- Rollback (reverse order; hub_* tables only — bridge.agents is
-- never modified by this design)
-- ============================================================
-- DROP TABLE IF EXISTS bridge.hub_sync_log;
-- DROP TABLE IF EXISTS bridge.hub_kintone_links;
-- DROP TABLE IF EXISTS bridge.hub_assignments;
-- ALTER TABLE bridge.hub_departments DROP CONSTRAINT IF EXISTS fk_departments_head_position;
-- DROP TABLE IF EXISTS bridge.hub_positions;
-- DROP TABLE IF EXISTS bridge.hub_departments;
-- DROP TABLE IF EXISTS bridge.hub_business_plans;
-- DROP TABLE IF EXISTS bridge.hub_gates;
-- DROP TABLE IF EXISTS bridge.hub_org_metadata;
-- DROP TABLE IF EXISTS bridge.hub_member_profiles;
