package com.looply.browser.app

import android.content.Context

/**
 * Compatibility bridge for older Flutter builds.
 *
 * RSS crawling is now performed by the Cloudflare Worker aggregator. Keeping
 * this method avoids breaking the existing MethodChannel registration in
 * MainActivity, but it deliberately performs no network requests and never
 * scans publisher homepages, sitemaps or article pages on the device.
 */
object NewsRssGenerator {
    @Suppress("UNUSED_PARAMETER")
    fun generate(
        context: Context,
        forceRefresh: Boolean = false,
        maxArticles: Int = 120,
    ): Map<String, Any?> {
        return mapOf(
            "articles" to emptyList<Map<String, Any?>>(),
            "sourcesScanned" to 0,
            "cached" to true,
            "disabled" to true,
            "source" to "cloudflare-worker",
        )
    }
}
