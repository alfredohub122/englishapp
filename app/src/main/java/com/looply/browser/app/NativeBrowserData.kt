package com.looply.browser.app

import android.app.DownloadManager
import android.content.Context
import android.net.Uri
import android.os.Environment
import org.json.JSONArray
import org.json.JSONObject

internal data class NativeBrowserEntry(val title: String, val url: String)
internal data class NativeBrowserTab(val id: String, val title: String, val url: String, val incognito: Boolean)

/** Persistent data used by the standalone Kotlin browser shell. */
internal object NativeBrowserData {
    private const val PREFS = "browseit_native_browser_data_v1"
    private const val HISTORY = "history"
    private const val BOOKMARKS = "bookmarks"
    private const val TABS = "tabs"
    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun addHistory(context: Context, title: String, url: String, incognito: Boolean) {
        if (incognito || (!url.startsWith("https://") && !url.startsWith("http://"))) return
        val entries = readEntries(prefs(context).getString(HISTORY, "[]")).filterNot { it.url == url }.toMutableList()
        entries.add(0, NativeBrowserEntry(title.ifBlank { url }, url))
        prefs(context).edit().putString(HISTORY, writeEntries(entries.take(200))).apply()
    }

    fun history(context: Context): List<NativeBrowserEntry> = readEntries(prefs(context).getString(HISTORY, "[]"))
    fun clearHistory(context: Context) { prefs(context).edit().remove(HISTORY).apply() }

    fun toggleBookmark(context: Context, title: String, url: String): Boolean {
        if (!url.startsWith("https://") && !url.startsWith("http://")) return false
        val entries = bookmarks(context).toMutableList()
        val index = entries.indexOfFirst { it.url == url }
        val added = index < 0
        if (added) entries.add(0, NativeBrowserEntry(title.ifBlank { url }, url)) else entries.removeAt(index)
        prefs(context).edit().putString(BOOKMARKS, writeEntries(entries)).apply()
        return added
    }

    fun bookmarks(context: Context): List<NativeBrowserEntry> = readEntries(prefs(context).getString(BOOKMARKS, "[]"))

    fun updateTab(context: Context, id: String, title: String, url: String, incognito: Boolean) {
        if (id.isBlank()) return
        if (incognito) {
            removeTab(context, id)
            return
        }
        val next = tabs(context).filterNot { it.id == id }.toMutableList()
        next.add(0, NativeBrowserTab(id, title.ifBlank { "Nova aba" }, url, incognito))
        val encoded = JSONArray().apply {
            next.take(16).forEach { tab ->
                put(JSONObject().put("id", tab.id).put("title", tab.title).put("url", tab.url).put("incognito", tab.incognito))
            }
        }
        prefs(context).edit().putString(TABS, encoded.toString()).apply()
    }

    fun tabs(context: Context): List<NativeBrowserTab> {
        val raw = runCatching { JSONArray(prefs(context).getString(TABS, "[]") ?: "[]") }.getOrDefault(JSONArray())
        return buildList {
            for (i in 0 until raw.length()) {
                val obj = raw.optJSONObject(i) ?: continue
                val id = obj.optString("id").takeIf { it.isNotBlank() } ?: continue
                add(NativeBrowserTab(id, obj.optString("title", "Nova aba"), obj.optString("url"), obj.optBoolean("incognito")))
            }
        }
    }

    fun removeTab(context: Context, id: String) {
        val next = tabs(context).filterNot { it.id == id }
        val encoded = JSONArray().apply { next.forEach { put(JSONObject().put("id", it.id).put("title", it.title).put("url", it.url).put("incognito", it.incognito)) } }
        prefs(context).edit().putString(TABS, encoded.toString()).apply()
    }

    private fun writeEntries(entries: List<NativeBrowserEntry>): String = JSONArray().apply {
        entries.forEach { put(JSONObject().put("title", it.title).put("url", it.url)) }
    }.toString()

    private fun readEntries(raw: String?): List<NativeBrowserEntry> {
        val array = runCatching { JSONArray(raw ?: "[]") }.getOrDefault(JSONArray())
        return buildList {
            for (i in 0 until array.length()) {
                val item = array.optJSONObject(i) ?: continue
                val url = item.optString("url")
                if (url.startsWith("https://") || url.startsWith("http://")) {
                    add(NativeBrowserEntry(item.optString("title", url), url))
                }
            }
        }
    }
}

internal object NativeDownloads {
    fun enqueue(
        context: Context,
        url: String,
        filename: String,
        mimeType: String?,
        headers: Map<String, String> = emptyMap(),
    ): Long {
        val request = DownloadManager.Request(Uri.parse(url)).apply {
            setTitle(filename.ifBlank { "Download" })
            setDescription(Uri.parse(url).host ?: "BrowseIt")
            setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
            setAllowedOverMetered(true)
            setAllowedOverRoaming(false)
            if (!mimeType.isNullOrBlank()) setMimeType(mimeType)
            headers.forEach { (key, value) -> if (key.isNotBlank() && value.isNotBlank()) addRequestHeader(key, value) }
            setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, filename.ifBlank { "download" })
        }
        val manager = context.getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
        return manager.enqueue(request)
    }
}
