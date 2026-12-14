-- BrowseIt Community social-management schema.
-- This schema was already applied to the connected production D1 database on 2026-12-14.
-- Do NOT run the ALTER TABLE statements again against that production database.

CREATE TABLE IF NOT EXISTS monetization_access (
  user_id TEXT PRIMARY KEY NOT NULL,
  enabled INTEGER NOT NULL DEFAULT 0,
  note TEXT,
  enabled_by TEXT,
  enabled_at INTEGER,
  updated_at INTEGER NOT NULL,
  FOREIGN KEY(user_id) REFERENCES editorial_users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS account_profiles (
  user_id TEXT PRIMARY KEY NOT NULL,
  legal_name TEXT,
  date_of_birth TEXT,
  bio TEXT NOT NULL DEFAULT '',
  verification_status TEXT NOT NULL DEFAULT 'incomplete'
    CHECK(verification_status IN ('incomplete','submitted','verified','rejected')),
  verification_note TEXT,
  verified_at INTEGER,
  updated_at INTEGER NOT NULL,
  FOREIGN KEY(user_id) REFERENCES editorial_users(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_notifications_user_read_created
  ON notifications(user_id, read_at, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_monetization_access_enabled
  ON monetization_access(enabled, updated_at DESC);

-- These three columns were added directly to the current production D1 database.
-- For a fresh D1 database only, apply each statement once:
-- ALTER TABLE notifications ADD COLUMN category TEXT NOT NULL DEFAULT 'general';
-- ALTER TABLE notifications ADD COLUMN action_url TEXT;
-- ALTER TABLE notifications ADD COLUMN sender TEXT NOT NULL DEFAULT 'BrowseIt';


-- Serper results cache: one web search per normalized question per TTL;
-- image results are cached separately because the app loads them on demand.
CREATE TABLE IF NOT EXISTS ai_search_cache (
  query_hash TEXT NOT NULL,
  search_type TEXT NOT NULL CHECK (search_type IN ('web', 'images')),
  payload_json TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL,
  PRIMARY KEY (query_hash, search_type)
);
CREATE INDEX IF NOT EXISTS idx_ai_search_cache_expiry
  ON ai_search_cache(expires_at);
