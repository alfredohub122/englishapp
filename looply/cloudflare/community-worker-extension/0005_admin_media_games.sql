-- BrowseIt admin media storage.
-- The Worker checks PRAGMA table_info(posts) and adds image_url/game_url
-- only when those columns are missing, so existing databases remain compatible.
CREATE TABLE IF NOT EXISTS media_files (
  id TEXT PRIMARY KEY,
  mime_type TEXT NOT NULL,
  data_base64 TEXT NOT NULL,
  created_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_media_files_created_at ON media_files(created_at);
