package com.looply.browser.app

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

internal data class BrowserEntry(
    val title: String,
    val url: String,
    val savedAt: Long = System.currentTimeMillis(),
)

internal object BrowserStore {
    private const val PREFS = "browseit_native_store"
    private const val KEY_BOOKMARKS = "bookmarks_v1"
    private const val KEY_HISTORY = "history_v1"
    private const val KEY_OPEN_TABS = "open_tabs_v1"
    private const val KEY_AD_BLOCK = "ad_block_enabled"
    private const val KEY_DESKTOP = "desktop_mode"
    private const val KEY_DARK = "dark_mode"
    private const val KEY_LAST_URL = "last_url"

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun bookmarks(context: Context): List<BrowserEntry> = decode(prefs(context).getString(KEY_BOOKMARKS, "[]"))
    fun history(context: Context): List<BrowserEntry> = decode(prefs(context).getString(KEY_HISTORY, "[]"))

    fun isBookmarked(context: Context, url: String): Boolean =
        bookmarks(context).any { it.url == url }

    fun toggleBookmark(context: Context, title: String, url: String): Boolean {
        val all = bookmarks(context).toMutableList()
        val existing = all.indexOfFirst { it.url == url }
        val added = existing < 0
        if (added) all.add(0, BrowserEntry(title.ifBlank { url }, url)) else all.removeAt(existing)
        prefs(context).edit().putString(KEY_BOOKMARKS, encode(all)).apply()
        return added
    }

    fun addHistory(context: Context, title: String, url: String) {
        if (!url.startsWith("http://") && !url.startsWith("https://")) return
        val next = history(context).filterNot { it.url == url }.toMutableList()
        next.add(0, BrowserEntry(title.ifBlank { url }, url))
        prefs(context).edit().putString(KEY_HISTORY, encode(next.take(300))).apply()
    }

    fun clearHistory(context: Context) {
        prefs(context).edit().remove(KEY_HISTORY).apply()
    }

    fun removeBookmark(context: Context, url: String) {
        prefs(context).edit().putString(
            KEY_BOOKMARKS,
            encode(bookmarks(context).filterNot { it.url == url }),
        ).apply()
    }

    fun saveTabs(context: Context, urls: List<String>, activeIndex: Int) {
        val json = JSONObject()
            .put("urls", JSONArray(urls.filter { it.startsWith("http://") || it.startsWith("https://") }))
            .put("active", activeIndex.coerceAtLeast(0))
        prefs(context).edit().putString(KEY_OPEN_TABS, json.toString()).apply()
    }

    fun loadTabs(context: Context): Pair<List<String>, Int> {
        val json = runCatching { JSONObject(prefs(context).getString(KEY_OPEN_TABS, "{}") ?: "{}") }
            .getOrDefault(JSONObject())
        val array = json.optJSONArray("urls") ?: JSONArray()
        val urls = buildList {
            for (index in 0 until array.length()) {
                array.optString(index).takeIf { it.startsWith("http://") || it.startsWith("https://") }
                    ?.let { add(it) }
            }
        }
        return urls to json.optInt("active", 0).coerceIn(0, (urls.size - 1).coerceAtLeast(0))
    }

    fun adBlockEnabled(context: Context) = prefs(context).getBoolean(KEY_AD_BLOCK, true)
    fun setAdBlockEnabled(context: Context, enabled: Boolean) = prefs(context).edit().putBoolean(KEY_AD_BLOCK, enabled).apply()
    fun desktopEnabled(context: Context) = prefs(context).getBoolean(KEY_DESKTOP, false)
    fun setDesktopEnabled(context: Context, enabled: Boolean) = prefs(context).edit().putBoolean(KEY_DESKTOP, enabled).apply()
    fun darkEnabled(context: Context) = prefs(context).getBoolean(KEY_DARK, false)
    fun setDarkEnabled(context: Context, enabled: Boolean) = prefs(context).edit().putBoolean(KEY_DARK, enabled).apply()
    fun lastUrl(context: Context) = prefs(context).getString(KEY_LAST_URL, "").orEmpty()
    fun setLastUrl(context: Context, url: String) = prefs(context).edit().putString(KEY_LAST_URL, url).apply()

    private fun encode(entries: List<BrowserEntry>): String = JSONArray().apply {
        entries.forEach { entry ->
            put(JSONObject().put("title", entry.title).put("url", entry.url).put("savedAt", entry.savedAt))
        }
    }.toString()

    private fun decode(raw: String?): List<BrowserEntry> {
        val array = runCatching { JSONArray(raw ?: "[]") }.getOrDefault(JSONArray())
        return buildList {
            for (index in 0 until array.length()) {
                val item = array.optJSONObject(index) ?: continue
                val url = item.optString("url")
                if (url.startsWith("http://") || url.startsWith("https://")) {
                    add(BrowserEntry(item.optString("title", url), url, item.optLong("savedAt", 0L)))
                }
            }
        }
    }
}
