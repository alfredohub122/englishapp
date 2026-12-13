PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS news_sources (
  source_id TEXT PRIMARY KEY NOT NULL,
  title TEXT NOT NULL,
  feed_url TEXT NOT NULL UNIQUE,
  website_url TEXT,
  category TEXT,
  country TEXT,
  language TEXT,
  catalog_source TEXT NOT NULL,
  etag TEXT,
  last_modified TEXT,
  last_checked_at INTEGER,
  last_success_at INTEGER,
  failure_count INTEGER NOT NULL DEFAULT 0,
  active INTEGER NOT NULL DEFAULT 1,
  created_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_news_sources_poll
  ON news_sources(active, last_checked_at, source_id);
CREATE INDEX IF NOT EXISTS idx_news_sources_catalog
  ON news_sources(catalog_source, active);

CREATE TABLE IF NOT EXISTS news_feed_items (
  item_id TEXT PRIMARY KEY NOT NULL,
  source_id TEXT NOT NULL,
  canonical_url TEXT NOT NULL UNIQUE,
  title TEXT NOT NULL,
  publisher TEXT NOT NULL,
  summary TEXT NOT NULL DEFAULT '',
  image_url TEXT,
  published_at TEXT,
  category TEXT,
  language TEXT,
  country TEXT,
  fetched_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_news_items_published
  ON news_feed_items(published_at DESC, fetched_at DESC);
CREATE INDEX IF NOT EXISTS idx_news_items_category
  ON news_feed_items(category, published_at DESC);
CREATE INDEX IF NOT EXISTS idx_news_items_country
  ON news_feed_items(country, published_at DESC);
CREATE INDEX IF NOT EXISTS idx_news_items_fetched
  ON news_feed_items(fetched_at DESC);

CREATE TABLE IF NOT EXISTS news_directory_pages (
  page_key TEXT PRIMARY KEY NOT NULL,
  catalog_source TEXT NOT NULL,
  catalog_url TEXT NOT NULL,
  category TEXT,
  country TEXT,
  last_attempt_at INTEGER,
  last_imported_at INTEGER,
  failure_count INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_news_directory_import
  ON news_directory_pages(last_imported_at, last_attempt_at);

CREATE TABLE IF NOT EXISTS news_discovered_hosts (
  host TEXT PRIMARY KEY NOT NULL,
  country TEXT,
  language TEXT,
  first_seen_at INTEGER NOT NULL,
  last_seen_at INTEGER NOT NULL,
  last_checked_at INTEGER,
  failure_count INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS idx_news_discovered_hosts_poll
  ON news_discovered_hosts(last_checked_at, last_seen_at DESC);

CREATE TABLE IF NOT EXISTS news_job_state (
  job_key TEXT PRIMARY KEY NOT NULL,
  value TEXT NOT NULL,
  updated_at INTEGER NOT NULL
);
