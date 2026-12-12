package com.looply.browser.app

import android.content.Context
import android.net.Uri
import android.os.SystemClock
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.webkit.WebView
import androidx.webkit.Profile
import androidx.webkit.ProfileStore
import androidx.webkit.WebSettingsCompat
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import androidx.webkit.WebViewOutcomeReceiver
import androidx.webkit.WebViewStartUpConfig
import androidx.webkit.WebViewStartUpResult
import androidx.webkit.WebViewStartupException
import org.json.JSONArray
import org.json.JSONObject
import java.util.LinkedHashMap
import java.util.Locale
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import kotlin.math.roundToLong

/**
 * Moves the expensive first WebView initialization away from the first
 * navigation. AndroidX runs the work that can be moved off the UI thread in
 * the supplied executor, then reports completion on the main thread.
 *
 * This is deliberately one-shot: retrying a failed WebView startup in a loop
 * can make a broken WebView provider less stable, not more stable.
 */
internal object OrbitWebViewStartup {
    private const val TAG = "BrowseItWebViewStart"
    private val lock = Any()

    @Volatile
    var isReady: Boolean = false
        private set

    @Volatile
    var failure: String? = null
        private set

    @Volatile
    private var startRequested = false

    private var backgroundExecutor: ExecutorService? = null
    private val pendingCallbacks = mutableListOf<(Boolean, String?) -> Unit>()

    fun whenReady(context: Context, callback: (Boolean, String?) -> Unit) {
        val immediate: Pair<Boolean, String?>? = synchronized(lock) {
            when {
                isReady -> true to null
                failure != null -> false to failure
                else -> {
                    pendingCallbacks += callback
                    null
                }
            }
        }

        if (immediate != null) {
            Handler(Looper.getMainLooper()).post { callback(immediate.first, immediate.second) }
        } else {
            warmUp(context)
        }
    }

    fun warmUp(context: Context) {
        synchronized(lock) {
            if (startRequested) return
            startRequested = true

            val executor = Executors.newSingleThreadExecutor { task ->
                Thread(task, "BrowseIt-WebView-Startup").apply { isDaemon = true }
            }
            backgroundExecutor = executor

            // Load the normal profile during the cold-start phase because it
            // is the default browsing profile used by non-private tabs.
            // This avoids paying the profile initialization cost at first URL.
            val config = WebViewStartUpConfig.Builder(executor)
                .setProfilesToLoadDuringStartup(setOf(Profile.DEFAULT_PROFILE_NAME))
                .build()
            try {
                WebViewCompat.startUpWebView(
                    context.applicationContext,
                    config,
                    object : WebViewOutcomeReceiver<WebViewStartUpResult, WebViewStartupException> {
                        override fun onResult(result: WebViewStartUpResult) {
                            isReady = true
                            warmUpRendererIfSupported()
                            shutdownExecutor()
                            notifyPendingCallbacks(true, null)
                            Log.d(TAG, "WebView startup completed")
                        }

                        override fun onError(error: WebViewStartupException) {
                            failure = error.message ?: error.javaClass.simpleName
                            shutdownExecutor()
                            notifyPendingCallbacks(false, failure)
                            Log.e(TAG, "WebView startup failed", error)
                        }
                    },
                )
            } catch (error: Throwable) {
                failure = error.message ?: error.javaClass.simpleName
                shutdownExecutor()
                notifyPendingCallbacks(false, failure)
                Log.e(TAG, "Could not schedule WebView startup", error)
            }
        }
    }

    @OptIn(Profile.ExperimentalWarmUpRendererProcess::class)
    private fun warmUpRendererIfSupported() {
        // Renderer warm-up is best-effort and must never block app startup.
        runCatching {
            if (WebViewFeature.isFeatureSupported(WebViewFeature.MULTI_PROFILE) &&
                WebViewFeature.isFeatureSupported(WebViewFeature.WARM_UP_RENDERER_PROCESS)
            ) {
                ProfileStore.getInstance()
                    .getOrCreateProfile(Profile.DEFAULT_PROFILE_NAME)
                    .warmUpRendererProcess()
            }
        }.onFailure { error ->
            Log.d(TAG, "Renderer warm-up is unavailable on this WebView provider", error)
        }
    }

    private fun notifyPendingCallbacks(ready: Boolean, message: String?) {
        val callbacks = synchronized(lock) {
            pendingCallbacks.toList().also { pendingCallbacks.clear() }
        }
        Handler(Looper.getMainLooper()).post {
            callbacks.forEach { callback ->
                runCatching { callback(ready, message) }
                    .onFailure { Log.e(TAG, "Browser startup callback failed", it) }
            }
        }
    }

    private fun shutdownExecutor() {
        synchronized(lock) {
            backgroundExecutor?.shutdown()
            backgroundExecutor = null
        }
    }
}

/**
 * Navigation timings from the page's Performance Timeline. The values are
 * informational: cross-origin resource byte counts can be hidden by CORS and
 * a page may intentionally delay its load event.
 */
internal data class OrbitPageLoadMetrics(
    val domReadyMs: Double,
    val loadCompleteMs: Double,
    val firstContentfulPaintMs: Double,
    val transferredBytes: Long,
    val resourceCount: Int,
    val measuredAtElapsedMs: Long = SystemClock.elapsedRealtime(),
) {
    private fun duration(value: Double): String =
        if (value < 0.0) "—" else "${value.roundToLong()} ms"

    fun asReadableText(): String = buildString {
        append("DOM ready: ").append(duration(domReadyMs))
        append("\nLoad event: ").append(duration(loadCompleteMs))
        append("\nFirst contentful paint: ").append(duration(firstContentfulPaintMs))
        append("\nTransferred bytes: ")
        append(if (transferredBytes > 0) humanBytes(transferredBytes) else "not exposed by this page")
        append("\nResources: ").append(resourceCount)
    }

    private fun humanBytes(bytes: Long): String = when {
        bytes >= 1024L * 1024L -> String.format(Locale.getDefault(), "%.1f MB", bytes / (1024.0 * 1024.0))
        bytes >= 1024L -> String.format(Locale.getDefault(), "%.1f KB", bytes / 1024.0)
        else -> "$bytes B"
    }
}

internal object OrbitPageMetricsCollector {
    private val script = """(() => {
        try {
          const nav = performance.getEntriesByType('navigation')[0];
          if (!nav) return '';
          const paints = performance.getEntriesByType('paint');
          const fcp = paints.find(e => e.name === 'first-contentful-paint');
          const resources = performance.getEntriesByType('resource');
          const transferred = resources.reduce((sum, item) => sum + (item.transferSize || 0), 0);
          return JSON.stringify({
            domReady: Number(nav.domContentLoadedEventEnd || 0),
            loadComplete: Number(nav.loadEventEnd || 0),
            fcp: fcp ? Number(fcp.startTime || 0) : -1,
            transferred: Number(transferred || 0),
            resources: resources.length
          });
        } catch (_) { return ''; }
      })()"""

    fun collect(webView: WebView, callback: (OrbitPageLoadMetrics) -> Unit) {
        runCatching {
            webView.evaluateJavascript(script) { encoded ->
                val payload = runCatching {
                    JSONArray("[$encoded]").optString(0, "")
                }.getOrDefault("")
                if (payload.isBlank() || payload == "null") return@evaluateJavascript

                val parsed = runCatching { JSONObject(payload) }.getOrNull() ?: return@evaluateJavascript
                callback(
                    OrbitPageLoadMetrics(
                        domReadyMs = parsed.optDouble("domReady", -1.0),
                        loadCompleteMs = parsed.optDouble("loadComplete", -1.0),
                        firstContentfulPaintMs = parsed.optDouble("fcp", -1.0),
                        transferredBytes = parsed.optLong("transferred", 0L).coerceAtLeast(0L),
                        resourceCount = parsed.optInt("resources", 0).coerceAtLeast(0),
                    ),
                )
            }
        }.onFailure { Log.d("BrowseItMetrics", "Page timing collection skipped", it) }
    }
}

/**
 * Opens DNS/TCP/TLS for an HTTPS origin only after a user has touched a link
 * to it. The browser never preconnects to arbitrary links in the background,
 * and private tabs never use this shared-profile optimization.
 */
internal object OrbitNavigationPreconnector {
    private const val MIN_REPEAT_INTERVAL_MS = 25_000L
    private const val MAX_REMEMBERED_ORIGINS = 24
    private val lock = Any()
    private val recentOrigins = LinkedHashMap<String, Long>(MAX_REMEMBERED_ORIGINS, 0.75f, true)

    @OptIn(Profile.ExperimentalPreconnect::class)
    fun preconnect(originValue: String, incognito: Boolean) {
        if (!OrbitWebViewStartup.isReady || incognito) return
        if (!WebViewFeature.isFeatureSupported(WebViewFeature.MULTI_PROFILE) ||
            !WebViewFeature.isFeatureSupported(WebViewFeature.PRECONNECT)
        ) return

        val parsed = runCatching { Uri.parse(originValue) }.getOrNull() ?: return
        if (!parsed.scheme.equals("https", ignoreCase = true) || parsed.host.isNullOrBlank()) return
        if (parsed.userInfo != null) return

        val origin = Uri.Builder()
            .scheme("https")
            .encodedAuthority(parsed.encodedAuthority)
            .build()
            .toString()
        val now = SystemClock.elapsedRealtime()

        synchronized(lock) {
            val last = recentOrigins[origin]
            if (last != null && now - last < MIN_REPEAT_INTERVAL_MS) return
            recentOrigins[origin] = now
            while (recentOrigins.size > MAX_REMEMBERED_ORIGINS) {
                val first = recentOrigins.keys.firstOrNull() ?: break
                recentOrigins.remove(first)
            }
        }

        runCatching {
            ProfileStore.getInstance()
                .getOrCreateProfile(Profile.DEFAULT_PROFILE_NAME)
                .preconnect(origin)
        }.onFailure { error ->
            Log.d("BrowseItPreconnect", "Preconnect skipped for $origin", error)
        }
    }
}

/**
 * Browser settings that are safe to enable only when the installed System
 * WebView exposes the matching feature. The methods never assume a particular
 * WebView provider version: OEMs update System WebView independently of APKs.
 */
internal object OrbitWebViewCapabilities {
    fun configureFastHistory(settings: android.webkit.WebSettings, privateMode: Boolean, acceleratorEnabled: Boolean) {
        if (!OrbitWebViewStartup.isReady || privateMode || !acceleratorEnabled) return

        runCatching {
            if (WebViewFeature.isFeatureSupported(WebViewFeature.BACK_FORWARD_CACHE)) {
                WebSettingsCompat.setBackForwardCacheEnabled(settings, true)
            }
        }.onFailure { Log.d("BrowseItWebView", "Back/forward cache unavailable", it) }
    }

    fun configureFavicons(settings: android.webkit.WebSettings) {
        if (!OrbitWebViewStartup.isReady) return
        runCatching {
            if (WebViewFeature.isFeatureSupported(WebViewFeature.DOWNLOAD_FAVICONS_ENABLED)) {
                WebSettingsCompat.setDownloadFaviconsEnabled(settings, true)
            }
        }.onFailure { Log.d("BrowseItWebView", "Automatic favicon downloads unavailable", it) }
    }
}
