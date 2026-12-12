package com.looply.browser.app

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import org.jsoup.Jsoup
import org.jsoup.parser.Parser
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.File
import java.net.URI
import java.nio.charset.StandardCharsets
import java.text.SimpleDateFormat
import java.time.Instant
import java.time.OffsetDateTime
import java.time.format.DateTimeParseException
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.Callable
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/**
 * Generates a local RSS 2.0 feed by crawling public news websites.
 *
 * Discovery strategy:
 *  - homepage / section page links
 *  - robots.txt Sitemap declarations
 *  - common sitemap endpoints and sitemap indexes
 *  - NewsArticle / Article JSON-LD
 *  - article pages' Open Graph, Twitter and standard metadata
 *
 * It does not use RSS aggregator APIs, API keys, a Worker or a remote backend.
 * It respects robots.txt Disallow rules, limits concurrent requests and never
 * attempts to bypass authentication, paywalls or CAPTCHAs.
 */
object NewsRssGenerator {
    private const val CACHE_MAX_AGE_MS = 20 * 60 * 1000L
    private const val MAX_HTML_BYTES = 1024 * 1024
    private const val MAX_SITEMAP_BYTES = 1024 * 1024
    private const val MAX_ARTICLE_PAGES_PER_SOURCE = 1

    // Fontes separadas por região e assunto. Mantemos uma amostra curta por
    // domínio para reduzir tráfego, páginas repetidas e tempo de atualização.
    private val defaultSources = listOf(
        // África
        "https://www.bbc.com/news/world/africa",
        "https://www.africanews.com/",
        "https://www.theafricareport.com/",
        "https://www.dailymaverick.co.za/",
        // Europa e notícias internacionais
        "https://www.theguardian.com/world",
        "https://www.dw.com/en/top-stories/s-9097",
        "https://www.euronews.com/news/europe",
        "https://www.france24.com/en/europe/",
        // Ásia
        "https://www.channelnewsasia.com/world",
        "https://www.scmp.com/news/asia",
        "https://asia.nikkei.com/",
        "https://www.thehindu.com/news/international/",
        // Tecnologia
        "https://www.theverge.com/tech",
        "https://arstechnica.com/",
        // Futebol
        "https://www.bbc.com/sport/football",
        "https://www.espn.com/soccer/",
        "https://www.cafonline.com/",
        // Agência global para temas não cobertos pelas fontes regionais
        "https://apnews.com/world-news"
    )

    private val client: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .connectTimeout(6, TimeUnit.SECONDS)
            .readTimeout(7, TimeUnit.SECONDS)
            .writeTimeout(7, TimeUnit.SECONDS)
            .callTimeout(10, TimeUnit.SECONDS)
            .followRedirects(true)
            .followSslRedirects(true)
            .retryOnConnectionFailure(true)
            .build()
    }

    private data class Site(
        val startUrl: String,
        val host: String,
        val label: String
    )

    private data class RobotsRules(
        val disallowed: List<String>,
        val sitemaps: List<String>
    ) {
        fun allows(url: String): Boolean {
            val path = runCatching { URI(url).rawPath ?: "/" }.getOrDefault("/")
            return disallowed.none { rule -> rule.isNotBlank() && path.startsWith(rule) }
        }
    }

    private data class Candidate(
        val url: String,
        val site: Site,
        val score: Int
    )

    private data class Article(
        val id: String,
        val title: String,
        val publisher: String,
        val summary: String,
        val url: String,
        val imageUrl: String?,
        val publishedAt: String?
    ) {
        fun toJson(): JSONObject = JSONObject().apply {
            put("id", id)
            put("title", title)
            put("publisher", publisher)
            put("summary", summary)
            put("url", url)
            put("imageUrl", imageUrl ?: JSONObject.NULL)
            put("publishedAt", publishedAt ?: JSONObject.NULL)
        }

        fun toMap(): Map<String, Any?> = mapOf(
            "id" to id,
            "title" to title,
            "publisher" to publisher,
            "summary" to summary,
            "url" to url,
            "imageUrl" to imageUrl,
            "publishedAt" to publishedAt
        )
    }

    /** Must be called away from the UI thread. */
    fun generate(
        context: Context,
        forceRefresh: Boolean = false,
        maxArticles: Int = 120
    ): Map<String, Any?> {
        val folder = File(context.filesDir, "news/rss").apply { mkdirs() }
        val articleCache = File(folder, "articles.json")
        val rssFile = File(folder, "browseit-news.xml")

        if (!forceRefresh && articleCache.isFile && rssFile.isFile &&
            System.currentTimeMillis() - articleCache.lastModified() < CACHE_MAX_AGE_MS
        ) {
            runCatching {
                val cached = JSONArray(articleCache.readText())
                val maps = (0 until cached.length()).mapNotNull { index ->
                    val item = cached.optJSONObject(index) ?: return@mapNotNull null
                    jsonToMap(item)
                }
                if (maps.isNotEmpty()) {
                    return mapOf(
                        "articles" to maps,
                        "rssXml" to rssFile.readText(),
                        "feedFile" to rssFile.absolutePath,
                        "sourcesScanned" to defaultSources.size,
                        "cached" to true
                    )
                }
            }
        }

        // On every update we keep the stories already persisted and only open
        // candidate article pages whose canonical URL has not been cached yet.
        // Section pages/sitemaps are still checked to discover new links, but
        // previously downloaded article HTML is not fetched again.
        val cachedArticles = runCatching {
            if (!articleCache.isFile) emptyList()
            else {
                val cached = JSONArray(articleCache.readText())
                (0 until cached.length()).mapNotNull { index ->
                    jsonToArticle(cached.optJSONObject(index) ?: return@mapNotNull null)
                }
            }
        }.getOrDefault(emptyList())
        val cachedUrls = cachedArticles.map { canonicalize(it.url) }.toSet()

        val sites = defaultSources.mapNotNull(::toSite)
        val pool = Executors.newFixedThreadPool(6)
        try {
            // Fetch all landing pages and sitemap entry points concurrently.
            val discoveries = pool.invokeAll(sites.map { site ->
                Callable { discoverCandidates(site) }
            }).flatMap { future -> runCatching { future.get() }.getOrDefault(emptyList()) }

            val unique = LinkedHashMap<String, Candidate>()
            discoveries.sortedByDescending { it.score }.forEach { candidate ->
                unique.putIfAbsent(candidate.url, candidate)
            }

            // Keep the crawl bounded per publisher while still probing several
            // category/article pages from every available source.
            val selected = unique.values
                .filterNot { candidate -> canonicalize(candidate.url) in cachedUrls }
                .groupBy { it.site.host }
                .values
                .flatMap { group -> group.sortedByDescending { it.score }.take(MAX_ARTICLE_PAGES_PER_SOURCE) }

            val articleFutures = pool.invokeAll(selected.map { candidate ->
                Callable { extractArticle(candidate) }
            })
            val newArticles = articleFutures.mapNotNull { future ->
                runCatching { future.get() }.getOrNull()
            }
            val articles = (cachedArticles + newArticles)
                .distinctBy { canonicalize(it.url) }
                .sortedByDescending { parseDate(it.publishedAt) ?: Instant.EPOCH }
                .take(maxArticles.coerceIn(20, 100))

            val rss = buildRss(articles)
            val json = JSONArray().apply { articles.forEach { put(it.toJson()) } }
            articleCache.writeText(json.toString(), Charsets.UTF_8)
            rssFile.writeText(rss, Charsets.UTF_8)

            return mapOf(
                "articles" to articles.map { it.toMap() },
                "rssXml" to rss,
                "feedFile" to rssFile.absolutePath,
                "sourcesScanned" to sites.size,
                "cached" to false
            )
        } finally {
            pool.shutdownNow()
        }
    }

    private fun toSite(raw: String): Site? {
        val uri = runCatching { URI(raw) }.getOrNull() ?: return null
        val host = uri.host?.lowercase(Locale.US)?.removePrefix("www.") ?: return null
        if (uri.scheme != "https" || host.isBlank()) return null
        return Site(raw, host, publisherName(host))
    }

    private fun discoverCandidates(site: Site): List<Candidate> {
        val robots = readRobots(site)
        val found = LinkedHashMap<String, Candidate>()
        val homepage = fetchDocument(site.startUrl, MAX_HTML_BYTES)
        if (homepage != null && robots.allows(site.startUrl)) {
            collectJsonLdUrls(homepage, site).forEach { addCandidate(found, it, site, 100) }
            homepage.select("a[href]").forEach { anchor ->
                val link = anchor.absUrl("href")
                val label = anchor.text().trim()
                val score = articleLinkScore(link, label, site)
                if (score > 0 && robots.allows(link)) addCandidate(found, link, site, score)
            }
        }

        val sitemapUrls = LinkedHashSet<String>()
        sitemapUrls.addAll(robots.sitemaps)
        val origin = "https://${site.host}"
        sitemapUrls.addAll(listOf(
            "$origin/sitemap.xml",
            "$origin/sitemap_index.xml",
            "$origin/news-sitemap.xml"
        ))

        sitemapUrls.take(3).forEach { sitemapUrl ->
            val xml = fetchText(sitemapUrl, MAX_SITEMAP_BYTES) ?: return@forEach
            val document = Jsoup.parse(xml, sitemapUrl, Parser.xmlParser())
            val locations = document.select("loc").map { it.text().trim() }.filter { it.startsWith("https://") }
            val isIndex = document.select("sitemapindex").isNotEmpty() ||
                locations.any { it.lowercase(Locale.US).contains("sitemap") }
            val articleLocations = if (isIndex) {
                locations.take(3).flatMap { childUrl ->
                    val childXml = fetchText(childUrl, MAX_SITEMAP_BYTES) ?: return@flatMap emptyList()
                    Jsoup.parse(childXml, childUrl, Parser.xmlParser())
                        .select("url > loc, url loc")
                        .map { it.text().trim() }
                }
            } else {
                locations
            }
            articleLocations.forEach { url ->
                val score = articleLinkScore(url, "", site)
                if (score > 0 && robots.allows(url)) addCandidate(found, url, site, score + 12)
            }
        }

        return found.values.sortedByDescending { it.score }.take(MAX_ARTICLE_PAGES_PER_SOURCE)
    }

    private fun readRobots(site: Site): RobotsRules {
        val origin = "https://${site.host}"
        val text = fetchText("$origin/robots.txt", 512 * 1024) ?: return RobotsRules(emptyList(), emptyList())
        val disallowed = mutableListOf<String>()
        val sitemaps = mutableListOf<String>()
        var appliesToAll = false
        text.lineSequence().forEach { raw ->
            val line = raw.substringBefore('#').trim()
            if (line.isEmpty() || !line.contains(':')) return@forEach
            val key = line.substringBefore(':').trim().lowercase(Locale.US)
            val value = line.substringAfter(':').trim()
            when (key) {
                "user-agent" -> appliesToAll = value == "*"
                "disallow" -> if (appliesToAll && value.isNotEmpty()) disallowed.add(value)
                "sitemap" -> if (value.startsWith("https://")) sitemaps.add(value)
            }
        }
        return RobotsRules(disallowed, sitemaps)
    }

    private fun collectJsonLdUrls(document: org.jsoup.nodes.Document, site: Site): List<String> {
        val found = LinkedHashSet<String>()
        document.select("script[type=application/ld+json]").forEach { script ->
            val raw = script.data().ifBlank { script.html() }
            runCatching {
                val parsed = org.json.JSONTokener(raw).nextValue()
                collectJsonLdNode(parsed, found, site)
            }
        }
        return found.toList()
    }

    private fun collectJsonLdNode(node: Any?, found: MutableSet<String>, site: Site) {
        when (node) {
            is JSONObject -> {
                val type = node.optString("@type").lowercase(Locale.US)
                if (type.contains("article") || type.contains("newsarticle") || type.contains("blogposting")) {
                    val url = node.optString("url").ifBlank { node.optString("mainEntityOfPage") }
                    val resolved = resolveUrl(site.startUrl, url)
                    if (resolved != null && isSameSite(resolved, site)) found.add(resolved)
                }
                val graph = node.opt("@graph")
                if (graph != null) collectJsonLdNode(graph, found, site)
                val itemList = node.opt("itemListElement")
                if (itemList != null) collectJsonLdNode(itemList, found, site)
            }
            is JSONArray -> for (index in 0 until node.length()) collectJsonLdNode(node.opt(index), found, site)
        }
    }

    private fun articleLinkScore(rawUrl: String, label: String, site: Site): Int {
        val resolved = resolveUrl(site.startUrl, rawUrl) ?: return 0
        if (!isSameSite(resolved, site)) return 0
        val uri = runCatching { URI(resolved) }.getOrNull() ?: return 0
        val path = uri.path?.lowercase(Locale.US) ?: return 0
        if (path.length < 14 || path == "/") return 0
        if (path.matches(Regex(".*\\.(jpg|jpeg|png|webp|gif|svg|pdf|mp4|mp3|css|js)$"))) return 0
        if (listOf("/tag/", "/author/", "/category/", "/about", "/contact", "/login", "/search", "/live/", "/video/").any(path::contains)) return 0
        val slug = path.substringAfterLast('/').replace('-', ' ').replace('_', ' ')
        if (slug.length < 12 && label.trim().length < 24) return 0
        var score = 10
        if (Regex("/(news|world|africa|business|politics|sport|technology|science|article|articles|story|stories)/").containsMatchIn(path)) score += 30
        if (Regex("/20\\d{2}/|/\\d{4}/\\d{2}/").containsMatchIn(path)) score += 18
        if (label.trim().length in 25..180) score += 16
        if (slug.split(' ').size >= 4) score += 12
        if (path.count { it == '/' } >= 3) score += 8
        if (path.contains("amp")) score -= 5
        return score
    }

    private fun addCandidate(target: MutableMap<String, Candidate>, rawUrl: String, site: Site, score: Int) {
        val resolved = resolveUrl(site.startUrl, rawUrl) ?: return
        if (articleLinkScore(resolved, "headline", site) <= 0) return
        val current = target[resolved]
        if (current == null || score > current.score) target[resolved] = Candidate(resolved, site, score)
    }

    private fun extractArticle(candidate: Candidate): Article? {
        val document = fetchDocument(candidate.url, MAX_HTML_BYTES) ?: return null
        val canonical = document.selectFirst("link[rel=canonical]")?.absUrl("href")
            ?.takeIf { it.startsWith("https://") && isSameSite(it, candidate.site) }
            ?: candidate.url
        val title = firstNonBlank(
            document.selectFirst("meta[property=og:title]")?.attr("content"),
            document.selectFirst("meta[name=twitter:title]")?.attr("content"),
            document.selectFirst("article h1")?.text(),
            document.selectFirst("h1")?.text(),
            document.title()
        ).cleanText()
        if (title.length < 12 || isBoilerplate(title)) return null

        val summary = firstNonBlank(
            document.selectFirst("meta[property=og:description]")?.attr("content"),
            document.selectFirst("meta[name=description]")?.attr("content"),
            document.selectFirst("meta[name=twitter:description]")?.attr("content"),
            document.selectFirst("article p")?.text(),
            document.selectFirst("main p")?.text()
        ).cleanText().take(520)

        val articleImage = document.selectFirst("article img, main img, [itemprop=image] img, img[itemprop=image]")
        val image = firstNonBlank(
            document.selectFirst("meta[property=og:image]")?.attr("content"),
            document.selectFirst("meta[property=og:image:secure_url]")?.attr("content"),
            document.selectFirst("meta[name=twitter:image]")?.attr("content"),
            preferredSrcSet(articleImage?.attr("srcset")),
            articleImage?.absUrl("data-src"),
            articleImage?.absUrl("data-original"),
            articleImage?.absUrl("data-lazy-src"),
            articleImage?.absUrl("data-original-src"),
            articleImage?.absUrl("src"),
            document.selectFirst("main img")?.absUrl("data-src"),
            document.selectFirst("main img")?.absUrl("src")
        ).let { resolveMediaUrl(canonical, it) }

        val published = firstNonBlank(
            document.selectFirst("meta[property='article:published_time']")?.attr("content"),
            document.selectFirst("meta[name=datePublished]")?.attr("content"),
            document.selectFirst("meta[itemprop=datePublished]")?.attr("content"),
            document.selectFirst("time[datetime]")?.attr("datetime"),
            findJsonLdPublishedDate(document)
        ).let { normalizeDate(it) }

        val publisher = firstNonBlank(
            document.selectFirst("meta[property=og:site_name]")?.attr("content"),
            document.selectFirst("meta[name=publisher]")?.attr("content"),
            candidate.site.label
        ).cleanText()

        return Article(
            id = canonical,
            title = title,
            publisher = publisher,
            summary = summary,
            url = canonical,
            imageUrl = image,
            publishedAt = published
        )
    }

    private fun findJsonLdPublishedDate(document: org.jsoup.nodes.Document): String? {
        document.select("script[type=application/ld+json]").forEach { script ->
            val raw = script.data().ifBlank { script.html() }
            val found = runCatching {
                val parsed = org.json.JSONTokener(raw).nextValue()
                findDateInJson(parsed)
            }.getOrNull()
            if (!found.isNullOrBlank()) return found
        }
        return null
    }

    private fun findDateInJson(node: Any?): String? = when (node) {
        is JSONObject -> {
            val direct = firstNonBlank(node.optString("datePublished"), node.optString("dateCreated"))
            if (direct.isNotBlank()) direct else {
                val graph = findDateInJson(node.opt("@graph"))
                graph ?: findDateInJson(node.opt("mainEntity"))
            }
        }
        is JSONArray -> (0 until node.length()).firstNotNullOfOrNull { findDateInJson(node.opt(it)) }
        else -> null
    }

    private fun fetchDocument(url: String, maxBytes: Int): org.jsoup.nodes.Document? {
        val text = fetchText(url, maxBytes) ?: return null
        return runCatching { Jsoup.parse(text, url) }.getOrNull()
    }

    private fun fetchText(url: String, maxBytes: Int): String? {
        if (!url.startsWith("https://")) return null
        val request = Request.Builder()
            .url(url)
            .header("User-Agent", "BrowseItNewsReader/1.0 (Android; news feed generator)")
            .header("Accept", "text/html,application/xhtml+xml,application/xml,text/xml;q=0.9,*/*;q=0.7")
            .header("Accept-Language", "en-US,en;q=0.9,pt;q=0.8")
            .get()
            .build()
        return try {
            client.newCall(request).execute().use { response ->
                if (!response.isSuccessful) return null
                val body = response.body ?: return null
                val length = body.contentLength()
                if (length > maxBytes) return null
                val bytes = body.bytes()
                if (bytes.size > maxBytes) return null
                String(bytes, StandardCharsets.UTF_8)
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun buildRss(articles: List<Article>): String {
        val now = rssDate(Date())
        val channelLink = articles.firstOrNull()?.url ?: "https://www.bbc.com/news"
        val xml = StringBuilder(64 * 1024)
        xml.append("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n")
        xml.append("<rss version=\"2.0\" xmlns:media=\"http://search.yahoo.com/mrss/\"><channel>")
        xml.append("<title>BrowseIt — Notícias</title>")
        xml.append("<link>").append(xmlEscape(channelLink)).append("</link>")
        xml.append("<description>Feed RSS gerado localmente pelo BrowseIt a partir de sites públicos de notícias.</description>")
        xml.append("<language>en</language><lastBuildDate>").append(now).append("</lastBuildDate>")
        xml.append("<generator>BrowseIt Native RSS Generator</generator>")
        articles.forEach { article ->
            xml.append("<item>")
            xml.append("<title>").append(xmlEscape(article.title)).append("</title>")
            xml.append("<link>").append(xmlEscape(article.url)).append("</link>")
            xml.append("<guid isPermaLink=\"true\">").append(xmlEscape(article.id)).append("</guid>")
            xml.append("<description>").append(xmlEscape(article.summary)).append("</description>")
            xml.append("<source url=\"").append(xmlEscape(article.url)).append("\">")
                .append(xmlEscape(article.publisher)).append("</source>")
            article.publishedAt?.let { xml.append("<pubDate>").append(rssDate(Date.from(parseDate(it) ?: Instant.now()))).append("</pubDate>") }
            article.imageUrl?.let { image ->
                xml.append("<enclosure url=\"").append(xmlEscape(image)).append("\" type=\"image/jpeg\" />")
                xml.append("<media:content url=\"").append(xmlEscape(image)).append("\" medium=\"image\" />")
            }
            xml.append("</item>")
        }
        xml.append("</channel></rss>")
        return xml.toString()
    }

    private fun jsonToArticle(item: JSONObject): Article? {
        val url = item.optString("url").takeIf { it.isNotBlank() && it != "null" } ?: return null
        val title = item.optString("title").takeIf { it.isNotBlank() && it != "null" } ?: return null
        return Article(
            id = item.optString("id").ifBlank { url },
            title = title,
            publisher = item.optString("publisher").ifBlank { "Notícias" },
            summary = item.optString("summary").takeUnless { it == "null" }.orEmpty(),
            url = url,
            imageUrl = item.optString("imageUrl").takeIf { it.isNotBlank() && it != "null" },
            publishedAt = item.optString("publishedAt").takeIf { it.isNotBlank() && it != "null" }
        )
    }

    private fun jsonToMap(item: JSONObject): Map<String, Any?> = mapOf(
        "id" to item.optString("id"),
        "title" to item.optString("title"),
        "publisher" to item.optString("publisher"),
        "summary" to item.optString("summary"),
        "url" to item.optString("url"),
        "imageUrl" to item.optString("imageUrl").takeIf { it.isNotBlank() && it != "null" },
        "publishedAt" to item.optString("publishedAt").takeIf { it.isNotBlank() && it != "null" }
    )

    private fun resolveUrl(base: String, raw: String?): String? {
        if (raw.isNullOrBlank()) return null
        return runCatching {
            val resolved = URI(base).resolve(raw.trim()).normalize()
            if (resolved.scheme != "https" || resolved.host.isNullOrBlank()) null
            else resolved.toString().substringBefore('#')
        }.getOrNull()
    }

    /** Prefers the widest entry from responsive images rather than a 1x thumbnail. */
    private fun preferredSrcSet(raw: String?): String? {
        if (raw.isNullOrBlank()) return null
        return raw.split(',')
            .mapNotNull { candidate ->
                val parts = candidate.trim().split(Regex("\\s+"))
                val url = parts.firstOrNull()?.takeIf { it.isNotBlank() } ?: return@mapNotNull null
                val descriptor = parts.getOrNull(1).orEmpty()
                val width = descriptor.removeSuffix("w").toDoubleOrNull()
                    ?: descriptor.removeSuffix("x").toDoubleOrNull()?.times(1000.0)
                    ?: 1.0
                url to width
            }
            .maxByOrNull { it.second }
            ?.first
    }

    /** Resolves publisher image URLs, including HTTP and protocol-relative CDN paths.
     * Article navigation remains HTTPS-only in [resolveUrl]; this method is
     * limited to passive media URLs and rejects non-network schemes. */
    private fun resolveMediaUrl(base: String, raw: String?): String? {
        if (raw.isNullOrBlank()) return null
        return runCatching {
            val resolved = URI(base).resolve(raw.trim()).normalize()
            val scheme = resolved.scheme?.lowercase(Locale.US)
            if (scheme !in setOf("http", "https") || resolved.host.isNullOrBlank()) null
            else resolved.toString().substringBefore('#')
        }.getOrNull()
    }

    private fun isSameSite(url: String, site: Site): Boolean {
        val host = runCatching { URI(url).host?.lowercase(Locale.US)?.removePrefix("www.") }.getOrNull() ?: return false
        return host == site.host || host.endsWith(".${site.host}")
    }

    private fun canonicalize(url: String): String = url.substringBefore('#').trimEnd('/')

    private fun firstNonBlank(vararg values: String?): String =
        values.firstOrNull { !it.isNullOrBlank() && it != "null" }?.trim().orEmpty()

    private fun String.cleanText(): String =
        Jsoup.parse(this).text().replace(Regex("\\s+"), " ").trim()

    private fun isBoilerplate(title: String): Boolean {
        val value = title.lowercase(Locale.US)
        return value in setOf("home", "homepage", "latest news", "breaking news", "404", "access denied")
    }

    private fun publisherName(host: String): String = host.substringBefore('.').split('-', '_')
        .filter { it.isNotBlank() }
        .joinToString(" ") { it.replaceFirstChar { char -> char.uppercase() } }

    private fun normalizeDate(raw: String): String? {
        if (raw.isBlank()) return null
        val instant = parseDate(raw) ?: return null
        return instant.toString()
    }

    private fun parseDate(raw: String?): Instant? {
        if (raw.isNullOrBlank()) return null
        return try {
            Instant.parse(raw.trim())
        } catch (_: DateTimeParseException) {
            try {
                OffsetDateTime.parse(raw.trim()).toInstant()
            } catch (_: DateTimeParseException) {
                null
            }
        }
    }

    private fun rssDate(date: Date): String =
        SimpleDateFormat("EEE, dd MMM yyyy HH:mm:ss 'GMT'", Locale.US).apply {
            timeZone = TimeZone.getTimeZone("GMT")
        }.format(date)

    private fun xmlEscape(value: String): String = value
        .replace("&", "&amp;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
        .replace("\"", "&quot;")
        .replace("'", "&apos;")
}
