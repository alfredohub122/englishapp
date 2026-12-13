ALTER TABLE news_directory_pages ADD COLUMN opml_content TEXT;
ALTER TABLE news_directory_pages ADD COLUMN opml_cursor INTEGER NOT NULL DEFAULT 0;
