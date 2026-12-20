package com.looply.browser.app

import android.app.Activity
import android.Manifest
import android.app.Dialog
import android.animation.ValueAnimator
import android.app.DownloadManager
import android.content.Context
import android.content.DialogInterface
import android.content.ClipData
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Color
import android.graphics.PorterDuff
import android.graphics.Rect
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.GradientDrawable
import android.webkit.MimeTypeMap
import android.webkit.GeolocationPermissions
import android.webkit.PermissionRequest
import android.webkit.WebStorage
import android.webkit.HttpAuthHandler
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.Parcel
import android.os.SystemClock
import android.net.NetworkCapabilities
import android.net.ConnectivityManager
import android.os.Handler
import android.os.Looper
import android.util.Base64
import android.print.PrintAttributes
import android.print.PrintManager
import android.text.InputType
import android.view.Gravity
import android.view.MotionEvent
import android.view.PixelCopy
import android.widget.PopupWindow
import android.widget.ScrollView
import android.view.animation.DecelerateInterpolator
import android.view.animation.LinearInterpolator
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.webkit.CookieManager
import android.webkit.DownloadListener
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.SslErrorHandler
import android.webkit.ServiceWorkerClient
import android.webkit.ServiceWorkerController
import android.webkit.WebView
import android.webkit.JsResult
import android.webkit.JsPromptResult
import android.webkit.WebViewClient
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.HorizontalScrollView
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import android.widget.Toast
import androidx.activity.OnBackPressedCallback
import androidx.appcompat.app.AppCompatActivity
import androidx.appcompat.app.AppCompatDelegate
import androidx.core.content.FileProvider
import androidx.core.content.ContextCompat
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import androidx.webkit.WebSettingsCompat
import androidx.webkit.WebViewFeature
import androidx.webkit.WebViewCompat
import androidx.webkit.ScriptHandler
import androidx.webkit.WebViewAssetLoader
import com.google.android.material.snackbar.Snackbar
import androidx.swiperefreshlayout.widget.SwipeRefreshLayout
import java.io.ByteArrayInputStream
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.io.ByteArrayOutputStream
import java.net.URLConnection
import java.util.zip.ZipInputStream
import java.lang.ref.WeakReference
import java.util.Locale
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.abs
import kotlin.math.roundToInt

private data class BrowserElementHit(
    val kind: String,
    val linkUrl: String = "",
    val mediaUrl: String = "",
    val pageUrl: String = "",
    val title: String = "",
    val description: String = "",
    val thumbnailUrl: String = "",
)

private data class PendingWebPermission(
    val request: PermissionRequest,
    val origin: String,
    val resources: Array<String>,
    val androidPermissions: Array<String>,
)

private data class PendingGeolocationPermission(
    val origin: String,
    val callback: GeolocationPermissions.Callback,
)

open class OrbitBrowserActivity : AppCompatActivity() {

    /** True only for Android links opened from another app/default-browser routing. */
    protected open val isExternalEntry: Boolean get() = false

    companion object {
        const val EXTRA_URL = "com.looply.browser.app.orbit.URL"
        const val EXTRA_HTML_DOCUMENT_URI = "com.looply.browser.app.orbit.HTML_DOCUMENT_URI"
        const val EXTRA_TAB_ID = "com.looply.browser.app.orbit.TAB_ID"
        const val EXTRA_INCOGNITO = "com.looply.browser.app.orbit.INCOGNITO"
        const val EXTRA_TAB_COUNT = "com.looply.browser.app.orbit.TAB_COUNT"
        const val EXTRA_PREVIEW_ONLY = "com.looply.browser.app.orbit.PREVIEW_ONLY"
        const val EXTRA_MENU_LABELS_JSON = "com.looply.browser.app.orbit.MENU_LABELS_JSON"
        private const val EXTRA_RESUME_RETAINED_SESSION = "com.looply.browser.app.orbit.RESUME_RETAINED_SESSION"
        const val EXTRA_INSTANCE_ID = "com.looply.browser.app.orbit.INSTANCE_ID"
        const val EXTRA_SETTINGS_RETURN_ANIMATION = "com.looply.browser.app.orbit.SETTINGS_RETURN_ANIMATION"

        const val RESULT_URL = "com.looply.browser.app.orbit.RESULT_URL"
        const val RESULT_TITLE = "com.looply.browser.app.orbit.RESULT_TITLE"
        const val RESULT_TAB_ID = "com.looply.browser.app.orbit.RESULT_TAB_ID"
        const val RESULT_ACTION = "com.looply.browser.app.orbit.RESULT_ACTION"
        const val RESULT_THUMBNAIL = "com.looply.browser.app.orbit.RESULT_THUMBNAIL"
        const val RESULT_TRANSITION_SCREENSHOT = "com.looply.browser.app.orbit.RESULT_TRANSITION_SCREENSHOT"
        const val RESULT_NEW_URL = "com.looply.browser.app.orbit.RESULT_NEW_URL"
        const val RESULT_INSTANCE_ID = "com.looply.browser.app.orbit.RESULT_INSTANCE_ID"

        private const val INTERNAL_ERROR_BASE = "https://browseit.internal/error/"
        private const val PREFS = "FlutterSharedPreferences"
        private const val PREF_THEME_MODE = "flutter.looply_theme_mode"
        private const val PREF_PURE_BLACK = "flutter.looply_theme_pure_dark"
        private const val PREF_AD_BLOCK = "flutter.looply_ad_block_enabled"
        private const val PREF_NAVIGATION_ACCELERATOR = "flutter.looply_navigation_accelerator_enabled"
        private const val PREF_FORCE_DARK = "flutter.looply_force_dark_websites"
        private const val PREF_SITE_THEME_FOLLOWS_APP = "flutter.looply_site_theme_follows_app"
        private const val PREF_ADAPTIVE_TOOLBAR = "flutter.looply_adaptive_toolbar_color"
        private const val PREF_BROWSER_AUTO_HIDE_TOOLBAR = "flutter.looply_browser_auto_hide_toolbar"
        private const val PREF_BROWSER_PULL_TO_REFRESH = "flutter.looply_browser_pull_to_refresh_enabled"
        private const val PREF_ADBLOCK_STATS = "flutter.looply_adblock_daily_history_v2"

        private const val STATE_WEBVIEW = "orbit.webview.state"
        private const val STATE_URL = "orbit.url"
        private const val STATE_TITLE = "orbit.title"
        private const val STATE_SCROLL_X = "orbit.scroll.x"
        private const val STATE_SCROLL_Y = "orbit.scroll.y"

        private const val TAB_STATE_PREFS = "looply_orbit_native_tab_state_v1"
        private const val MAX_TAB_STATE_CHARS = 3_000_000
        private const val MAX_OFFLINE_PROJECT_BYTES = 160L * 1024L * 1024L
        private const val MAX_OFFLINE_PROJECT_ENTRIES = 6000
        private const val OFFLINE_PROJECT_REQUEST_CODE = 0xB18
        private const val WEB_PERMISSION_REQUEST_CODE = 0xB19
        private const val GEOLOCATION_PERMISSION_REQUEST_CODE = 0xB1A

        private const val MAX_RETAINED_LIVE_TABS = 3
        private val retainedSessions = LinkedHashMap<String, WeakReference<OrbitBrowserActivity>>()

        /** Reuses the exact live WebView for a tab while that Activity remains in the task. */
        fun createRetainedResumeIntent(
            context: Context,
            requestedTabId: String,
            requestedIncognito: Boolean,
            count: Int,
            labelsJson: String,
        ): Intent? {
            val activity = synchronized(retainedSessions) {
                val candidate = retainedSessions[requestedTabId]?.get()
                if (candidate == null || candidate.isDestroyed || candidate.isFinishing) {
                    retainedSessions.remove(requestedTabId)
                    null
                } else {
                    // Promote a tab when it is reused so the retention bound
                    // evicts the least recently used live WebView.
                    retainedSessions.remove(requestedTabId)
                    retainedSessions[requestedTabId] = WeakReference(candidate)
                    candidate
                }
            } ?: return null

            if (!activity.retainedForFlutter || activity.tabId != requestedTabId ||
                activity.incognito != requestedIncognito) return null

            return Intent(context, OrbitBrowserActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                putExtra(EXTRA_RESUME_RETAINED_SESSION, true)
                putExtra(EXTRA_INSTANCE_ID, activity.browserInstanceId)
                putExtra(EXTRA_TAB_COUNT, count.coerceAtLeast(1))
                putExtra(EXTRA_MENU_LABELS_JSON, labelsJson)
            }
        }

        private fun retainLiveActivity(activity: OrbitBrowserActivity) {
            val evicted = mutableListOf<OrbitBrowserActivity>()
            synchronized(retainedSessions) {
                retainedSessions.entries.removeAll { it.value.get() == null }
                retainedSessions.remove(activity.tabId)
                retainedSessions[activity.tabId] = WeakReference(activity)
                while (retainedSessions.size > MAX_RETAINED_LIVE_TABS) {
                    val iterator = retainedSessions.entries.iterator()
                    if (!iterator.hasNext()) break
                    val oldest = iterator.next()
                    iterator.remove()
                    oldest.value.get()?.takeIf { it !== activity }?.let(evicted::add)
                }
            }
            evicted.forEach { old ->
                old.runOnUiThread {
                    if (old.retainedForFlutter && !old.isFinishing) {
                        old.finish()
                        old.overridePendingTransition(0, 0)
                    }
                }
            }
        }

        private fun releaseRetainedActivity(activity: OrbitBrowserActivity) {
            synchronized(retainedSessions) {
                val current = retainedSessions[activity.tabId]?.get()
                if (current === activity) retainedSessions.remove(activity.tabId)
            }
        }

        private val AD_COSMETIC_FILTER_SCRIPT = """
            (function(){
              if (window.__browseItCosmeticFilterInstalled) return;
              window.__browseItCosmeticFilterInstalled = true;
              const selectors = [
                'ins.adsbygoogle', '[data-ad-slot]', '[data-ad-client]',
                '.ad-container', '.ad-banner', '.advertisement', '.advertising',
                '.sponsored-ad', '.sponsored-content', '.taboola', '.outbrain',
                'iframe[src*="doubleclick"]', 'iframe[src*="googlesyndication"]',
                'iframe[src*="adservice"]', '[id^="google_ads_"]'
              ];
              const hideAds = root => {
                try { root.querySelectorAll(selectors.join(',')).forEach(el => {
                  if (el && el.dataset && el.dataset.browseItKeep === 'true') return;
                  if (el) { el.style.setProperty('display', 'none', 'important'); el.setAttribute('aria-hidden', 'true'); }
                }); } catch (_) {}
              };
              const prepareMedia = root => {
                try { root.querySelectorAll('video,audio').forEach(media => {
                  media.setAttribute('playsinline', '');
                  media.setAttribute('webkit-playsinline', '');
                  if (!media.hasAttribute('preload')) media.setAttribute('preload', 'metadata');
                }); } catch (_) {}
              };
              hideAds(document);
              prepareMedia(document);
              const observer = new MutationObserver(records => records.forEach(record =>
                record.addedNodes && record.addedNodes.forEach(node => {
                  if (node && node.nodeType === 1) {
                    hideAds(node.parentElement || document);
                    prepareMedia(node.parentElement || document);
                    prepareMedia(node);
                  }
                })
              ));
              observer.observe(document.documentElement, {childList:true, subtree:true});
              document.querySelectorAll('video').forEach(v => {
                try { v.playsInline = true; v.preload = v.preload || 'metadata'; } catch (_) {}
              });
            })();
        """.trimIndent()

        private val MEDIA_COMPATIBILITY_SCRIPT = """
            (function(){
              if (window.__browseItMediaCompatibilityInstalled) return;
              window.__browseItMediaCompatibilityInstalled = true;
              const style = document.createElement('style');
              style.textContent = `
                video,audio { background: transparent !important; max-width: 100%; }
                video { object-fit: contain; }
                video::-webkit-media-controls-enclosure { background: transparent !important; }
                video::-webkit-media-controls-panel { background: rgba(20,20,20,.72); }
                video::-webkit-media-controls-start-playback-button,
                video::-webkit-media-controls-overlay-play-button {
                  display: none !important; -webkit-appearance: none;
                }
              `;
              (document.head || document.documentElement).appendChild(style);
              const prepare = root => {
                try { root.querySelectorAll('video,audio').forEach(media => {
                  media.setAttribute('playsinline', '');
                  media.setAttribute('webkit-playsinline', '');
                  if (!media.hasAttribute('preload')) media.setAttribute('preload', 'metadata');
                  if (media.tagName === 'VIDEO' && !media.hasAttribute('poster')) {
                    media.style.setProperty('background-color', 'transparent', 'important');
                  }
                }); } catch (_) {}
              };
              prepare(document);
              const observer = new MutationObserver(records => records.forEach(record =>
                record.addedNodes && record.addedNodes.forEach(node => {
                  if (node && node.nodeType === 1) prepare(node.parentElement || document);
                  if (node && node.nodeType === 1) prepare(node);
                })
              ));
              if (document.documentElement) observer.observe(document.documentElement, {childList:true, subtree:true});
            })();
        """.trimIndent()

        private const val DESKTOP_VIEWPORT_SCRIPT = """
            (() => {
              try {
                const doc = document.documentElement;
                let viewport = document.querySelector('meta[name="viewport"]');
                if (!window.__browseItViewportBackup) {
                  window.__browseItViewportBackup = {
                    existed: !!viewport,
                    content: viewport ? viewport.getAttribute('content') : null,
                    htmlMinWidth: doc.style.minWidth || '',
                    bodyMinWidth: document.body ? document.body.style.minWidth || '' : ''
                  };
                }
                if (!viewport) {
                  viewport = document.createElement('meta');
                  viewport.name = 'viewport';
                  viewport.setAttribute('data-browseit-desktop-viewport', '1');
                  (document.head || doc).appendChild(viewport);
                }
                viewport.content = 'width=1280, initial-scale=0.8, minimum-scale=0.25, maximum-scale=5, user-scalable=yes';
                doc.style.minWidth = '980px';
                if (document.body) document.body.style.minWidth = '980px';
              } catch (_) {}
            })();
        """

        // Mobile pages keep the publisher's own viewport declaration. If a
        // site omitted it, add the standard device-width viewport so local
        // development servers and responsive SPAs do not render at 980px.
        private const val MOBILE_VIEWPORT_SCRIPT = """
            (() => {
              try {
                const viewport = document.querySelector('meta[name="viewport"]');
                if (!viewport) {
                  const tag = document.createElement('meta');
                  tag.name = 'viewport';
                  tag.content = 'width=device-width, initial-scale=1, viewport-fit=cover';
                  (document.head || document.documentElement).appendChild(tag);
                }
                document.documentElement.style.minWidth = '';
                if (document.body) document.body.style.minWidth = '';
              } catch (_) {}
            })();
        """

        private val blockedHostLabels = setOf(
            "ad", "ads", "adserver", "adservice", "advertising", "banner",
            "popunder", "tracking", "tracker", "pixel", "beacon", "affiliate", "prebid",
        )
        private val adPathPattern = Regex(
            "(?:^|/)(?:ads?|adserver|adservice|advertising|banners?|popunder|trackers?|tracking|pixels?|beacons?|prebid)(?:[/._-]|$)",
            RegexOption.IGNORE_CASE,
        )
        private val blockedDomains = setOf(
            "doubleclick.net", "googlesyndication.com",
            "googleadservices.com", "google-analytics.com",
            "googletagmanager.com", "googletagservices.com",
            "adservice.google.com", "adsystem.com",
            "amazon-adsystem.com",
            "ads.facebook.com", "taboola.com",
            "outbrain.com", "criteo.com",
            "criteo.net", "adroll.com",
            "adnxs.com", "rubiconproject.com",
            "pubmatic.com", "openx.net",
            "casalemedia.com", "smartadserver.com",
            "advertising.com", "adform.net",
            "adtech.com", "media.net",
            "yieldmo.com", "bidswitch.net",
            "contextweb.com", "exoclick.com",
            "popads.net", "propellerads.com",
            "revcontent.com", "mgid.com",
            "zedo.com", "adblade.com",
            "adcolony.com", "applovin.com",
            "chartboost.com", "unityads.unity3d.com",
            "vungle.com", "inmobi.com",
            "mopub.com", "scorecardresearch.com",
            "quantserve.com", "hotjar.com",
            "mixpanel.com", "segment.io",
            "segment.com", "amplitude.com",
            "crazyegg.com", "optimizely.com",
            "newrelic.com", "nr-data.net",
            "bugsnag.com", "sentry.io",
            "intercom.io", "drift.com",
            "onesignal.com", "pushwoosh.com",
            "branch.io", "adjust.com",
            "appsflyer.com", "kochava.com",
            "tapjoy.com", "ironsrc.com",
            "smaato.net", "sharethrough.com",
            "teads.tv", "triplelift.com",
            "spotxchange.com", "adsrvr.org",
            "turn.com", "mathtag.com",
            "bluekai.com", "krxd.net",
            "demdex.net", "everesttech.net",
            "serving-sys.com", "atdmt.com",
            "adbrite.com", "adtechus.com",
            "burstnet.com", "chitika.com",
            "clicksor.com", "infolinks.com",
            "kontera.com", "lijit.com",
            "media6degrees.com", "pointroll.com",
            "quantcast.com", "rlcdn.com",
            "simpli.fi", "tribalfusion.com",
            "tremorhub.com", "undertone.com",
            "yieldlab.net", "zergnet.com",
            "popcash.net", "adsterra.com",
            "propellerclick.com", "clickadu.com",
            "galaksion.com", "adspyglass.com",
            "hilltopads.net", "juicyads.com",
            "trafficjunky.com", "exosrv.com",
            "moatads.com", "adsafeprotected.com",
            "doubleverify.com", "ensighten.com",
            "tynt.com", "addthis.com",
            "sharethis.com", "disqus.com",
            "gemius.pl", "histats.com",
            "statcounter.com", "clicky.com",
            "getclicky.com", "woopra.com",
            "kissmetrics.com", "heap.io",
            "fullstory.com", "luckyorange.com",
            "trafficstars.com", "plugrush.com",
            "tsyndicate.com", "adcash.com",
            "adnium.com", "ero-advertising.com",
            "adxpansion.com", "onclickads.net",
            "onclickalgo.com", "onclckmn.com",
            "adk2x.com", "adtrafico.com",
            "bebi.com", "a-ads.com",
            "trafficfactory.biz", "mouseflow.com",
            "smartlook.com", "clarity.ms"
        )
    }

    private lateinit var root: LinearLayout
    private lateinit var toolbar: LinearLayout
    private lateinit var appBarContainer: LinearLayout
    private lateinit var titlePill: LinearLayout
    private lateinit var swipeRefreshLayout: SwipeRefreshLayout
    private lateinit var moreButton: View
    private lateinit var faviconView: ImageView
    private lateinit var titleView: TextView
    private lateinit var progress: ProgressBar
    private lateinit var webView: WebView
    private val extensionScriptHandlers = mutableListOf<ScriptHandler>()
    private var fallbackExtensionInjections: List<String> = emptyList()
    private lateinit var homeButtonIcon: TextView
    private lateinit var findBar: LinearLayout
    private lateinit var findField: EditText
    private lateinit var tabsButton: android.widget.FrameLayout
    private lateinit var newTabButton: View

    @Volatile private var currentUrl = "https://www.google.com"
    private var currentTitle = "Google"
    private var tabId = ""
    private var browserInstanceId = ""
    private var tabCount = 1
    private var incognito = false
    private var previewOnly = false
    private var desktopMode = false
    private var toolbarHidden = false
    private var pageToolbarColor: Int? = null
    private var originalUserAgent: String? = null
    private var textSizePercent = 100
    private var pageZoomPercent = 100
    private var appliedPageZoomPercent = 100
    private var pageZoomRequestId = 0
    private var localHtmlDocumentUri: Uri? = null
    private var pendingRestoredScrollX: Int? = null
    private var pendingRestoredScrollY: Int? = null
    private var appBarAnimator: ValueAnimator? = null
    private var progressAnimator: ValueAnimator? = null
    private var progressTarget: Int = 0
    private var lastScrollDirection = 0
    private var accumulatedScrollDelta = 0
    private var reverseScrollDelta = 0
    private var toolbarScrollFreezeUntilMs = 0L
    private var menuLabels = JSONObject()
    private var isFinishingWithResult = false
    private var retainedForFlutter = false
    private var suspendingToFlutter = false
    private var rendererRecoveryAttempts = 0
    private var activeOfflineProjectId: String? = null
    private val offlineProjectsDirectory by lazy {
        File(filesDir, "browseit_offline_projects").apply { mkdirs() }
    }
    private val offlineAssetLoader by lazy {
        WebViewAssetLoader.Builder()
            .setDomain("appassets.androidplatform.net")
            .addPathHandler(
                "/offline/",
                WebViewAssetLoader.InternalStoragePathHandler(applicationContext, offlineProjectsDirectory),
            )
            .build()
    }
    private var lastTouchX = 0f
    private var lastTouchY = 0f
    @Volatile private var pullRefreshBlockedByNestedScroll = false
    @Volatile private var pullRefreshProbePending = false
    @Volatile private var pullRefreshProbeAllows = false
    @Volatile private var pullRefreshCanStart = false
    private var pullRefreshGestureActive = false
    private var pullRefreshGestureHorizontal = false
    // If the DOM hit-test has not completed before the finger starts moving,
    // keep this gesture protected. This prevents SwipeRefreshLayout from
    // taking over a nested carousel/list halfway through the gesture.
    private var pullRefreshGestureId = 0
    private var pullRefreshGestureStartX = 0f
    private var pullRefreshGestureStartY = 0f
    private val pullRefreshGuardHandler = Handler(Looper.getMainLooper())
    private var pullRefreshProbeTimeout: Runnable? = null
    private var lastLinkProbeAtMs = 0L
    private var latestPageMetrics: OrbitPageLoadMetrics? = null
    private var imagesEnabled = true
    private var browserSurfaceInitialized = false
    private var pendingResumeIntent: Intent? = null
    @Volatile private var showingInternalErrorPage = false
    @Volatile private var failedNavigationUrl: String? = null
    @Volatile private var lastSuccessfulHistoryIndex: Int = -1
    @Volatile private var errorPageBackTargetIndex: Int? = null
    @Volatile private var discardCurrentNativeTabState = false
    private val adBlockRules by lazy { NativeAdBlockRules.get(applicationContext).also { it.start() } }

    private var customView: View? = null
    private var customViewCallback: WebChromeClient.CustomViewCallback? = null
    private var uploadFileCallback: android.webkit.ValueCallback<Array<Uri>>? = null
    private val uploadFileRequestCode = 0xB17
    private var pendingWebPermission: PendingWebPermission? = null
    private var pendingGeolocationPermission: PendingGeolocationPermission? = null
    private var webPermissionDialog: Dialog? = null
    private var geolocationPermissionDialog: Dialog? = null
    private val sitePermissionPrefs by lazy {
        getSharedPreferences("browseit_web_permissions", Context.MODE_PRIVATE)
    }

    private val prefs by lazy {
        getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    }

    private val tabStatePrefs by lazy {
        getSharedPreferences(TAB_STATE_PREFS, Context.MODE_PRIVATE)
    }

    private val dark: Boolean
        get() {
            if (incognito) return true

            return when (prefs.getString(PREF_THEME_MODE, "system")) {
                "dark" -> true
                "light" -> false
                else -> {
                    (resources.configuration.uiMode and
                        android.content.res.Configuration.UI_MODE_NIGHT_MASK) ==
                        android.content.res.Configuration.UI_MODE_NIGHT_YES
                }
            }
        }

    private val pureBlack: Boolean
        get() = incognito || prefs.getBoolean(PREF_PURE_BLACK, false)

    private val pageBg: Int
        get() = when {
            !dark -> Color.WHITE
            pureBlack -> Color.BLACK
            else -> Color.rgb(15, 15, 15)
        }

    private val toolbarBg: Int
        get() = pageToolbarColor ?: when {
            !dark -> Color.WHITE
            pureBlack -> Color.rgb(18, 18, 18)
            else -> Color.rgb(28, 29, 30)
        }

    private val primaryText: Int
        get() = if (dark) {
            Color.rgb(245, 245, 245)
        } else {
            Color.rgb(32, 33, 36)
        }

    private val secondaryText: Int
        get() = if (dark) {
            Color.rgb(168, 168, 168)
        } else {
            Color.rgb(95, 99, 104)
        }

    private val accent: Int
        get() = if (dark) {
            Color.rgb(0, 149, 246)
        } else {
            Color.rgb(26, 115, 232)
        }

    private val adBlockEnabled: Boolean
        get() = prefs.getBoolean(PREF_AD_BLOCK, true)

    private val navigationAcceleratorEnabled: Boolean
        get() = !incognito && prefs.getBoolean(PREF_NAVIGATION_ACCELERATOR, true)

    /** Avoid aggressive off-screen raster on low-memory devices where it can
     * increase process pressure and make tab eviction/reloads more frequent. */
    private val allowOffscreenPreRaster: Boolean
        get() {
            if (!navigationAcceleratorEnabled) return false
            val manager = getSystemService(Context.ACTIVITY_SERVICE) as? android.app.ActivityManager
                ?: return false
            return !manager.isLowRamDevice && manager.memoryClass >= 192
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        // A WebView derives prefers-color-scheme from android:isLightTheme.
        // Set this Activity's local mode before creating the WebView.
        val requestedTheme = if (intent.getBooleanExtra(EXTRA_INCOGNITO, false)) {
            "dark"
        } else {
            getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .getString(PREF_THEME_MODE, "system") ?: "system"
        }
        delegate.localNightMode = when (requestedTheme) {
            "dark" -> AppCompatDelegate.MODE_NIGHT_YES
            "light" -> AppCompatDelegate.MODE_NIGHT_NO
            else -> AppCompatDelegate.MODE_NIGHT_FOLLOW_SYSTEM
        }

        super.onCreate(savedInstanceState)

        WindowCompat.setDecorFitsSystemWindows(window, false)
        window.setSoftInputMode(
            android.view.WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE
        )

        localHtmlDocumentUri = intent.getStringExtra(EXTRA_HTML_DOCUMENT_URI)
            ?.let { runCatching { Uri.parse(it) }.getOrNull() }
        currentUrl = savedInstanceState?.getString(STATE_URL)
            ?: localHtmlDocumentUri?.toString()
            ?: intent.getStringExtra(EXTRA_URL)?.takeIf { it.isNotBlank() }
            ?: intent.data?.toString()?.takeIf { isExternalEntry && isSafeWebUrl(it) }
            ?: "https://www.google.com"

        currentTitle = savedInstanceState?.getString(STATE_TITLE).orEmpty()
        pendingRestoredScrollX = savedInstanceState?.getInt(STATE_SCROLL_X)
        pendingRestoredScrollY = savedInstanceState?.getInt(STATE_SCROLL_Y)
        tabId = intent.getStringExtra(EXTRA_TAB_ID).orEmpty()
        browserInstanceId = intent.getStringExtra(EXTRA_INSTANCE_ID)
            ?.takeIf { it.isNotBlank() }
            ?: java.util.UUID.randomUUID().toString()
        tabCount = intent.getIntExtra(EXTRA_TAB_COUNT, 1).coerceAtLeast(1)
        incognito = intent.getBooleanExtra(EXTRA_INCOGNITO, false)
        previewOnly = intent.getBooleanExtra(EXTRA_PREVIEW_ONLY, false)
        menuLabels = runCatching {
            JSONObject(intent.getStringExtra(EXTRA_MENU_LABELS_JSON) ?: "{}")
        }.getOrDefault(JSONObject())
        activeOfflineProjectId = currentUrl.takeIf {
            it.startsWith("https://appassets.androidplatform.net/offline/")
        }?.substringAfter("/offline/")?.substringBefore('/')

        // Do not construct a WebView before AndroidX reports asynchronous
        // provider startup completion. A weak reference prevents the queued
        // callback from retaining an Activity the system has already destroyed.
        showBrowserEngineStarting()
        val activityReference = WeakReference(this)
        OrbitWebViewStartup.whenReady(applicationContext) { ready, reason ->
            val activity = activityReference.get() ?: return@whenReady
            if (activity.isFinishing || activity.isDestroyed) return@whenReady
            if (!ready) {
                activity.showBrowserEngineFailure(reason)
            } else {
                activity.initializeBrowserSurface(savedInstanceState)
            }
        }
    }

    private fun initializeBrowserSurface(savedInstanceState: Bundle?) {
        if (browserSurfaceInitialized || isFinishing || isDestroyed) return
        browserSurfaceInitialized = true

        createInterface()
        configureWebView()

        onBackPressedDispatcher.addCallback(
            this,
            object : OnBackPressedCallback(true) {
                override fun handleOnBackPressed() {
                    if (customView != null) {
                        hideCustomView()
                    } else if (::findBar.isInitialized && findBar.visibility == View.VISIBLE) {
                        closeFindBar()
                    } else if (::webView.isInitialized && showingInternalErrorPage) {
                        returnFromInternalErrorPage()
                    } else if (::webView.isInitialized && webView.canGoBack()) {
                        webView.goBack()
                    } else if (isExternalEntry) {
                        finish()
                        overridePendingTransition(0, 0)
                    } else {
                        finishToFlutter(
                            if (previewOnly) "previewClosed" else "home"
                        )
                    }
                }
            }
        )

        // Prefer a framework Bundle when one exists, but fall back to the
        // bounded private tab snapshot. The latter avoids putting a large
        // WebView history Bundle inside Android's 1 MB saved-state transaction.
        val restoredFromBundle = savedInstanceState?.getBundle(STATE_WEBVIEW)
            ?.let { webView.restoreState(it) != null } == true
        val restored = restoredFromBundle || restoreTabState()

        if (restored) {
            lastSuccessfulHistoryIndex = runCatching { webView.copyBackForwardList().currentIndex }.getOrDefault(-1)
            currentUrl = webView.url?.takeIf { it.isNotBlank() } ?: currentUrl
            currentTitle = webView.title?.takeIf { it.isNotBlank() } ?: currentTitle
            refreshTitle()
            // restoreState restores the navigation list, not the rendered DOM.
            // Revalidate the active page after Activity/process recreation.
            applyPageModeForUrl(webView, currentUrl)
            webView.reload()
        } else {
            applyPageModeForUrl(webView, currentUrl)
            webView.loadUrl(currentUrl)
        }

        pendingResumeIntent?.let { queued ->
            pendingResumeIntent = null
            handleRetainedResumeIntent(queued)
        }
    }

    private fun showBrowserEngineStarting() {
        window.statusBarColor = toolbarBg
        window.navigationBarColor = pageBg
        val screen = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(pageBg)
            setPadding(dp(28), dp(24), dp(28), dp(24))
        }
        val spinner = ProgressBar(this).apply {
            isIndeterminate = true
            setIndeterminateTintList(android.content.res.ColorStateList.valueOf(accent))
        }
        screen.addView(spinner, LinearLayout.LayoutParams(dp(34), dp(34)))
        screen.addView(TextView(this).apply {
            text = if (resources.configuration.locales[0].language == "pt") {
                "A preparar o motor do browser…"
            } else {
                "Preparing browser engine…"
            }
            setTextColor(primaryText)
            textSize = 14f
            gravity = Gravity.CENTER
            setPadding(0, dp(16), 0, 0)
        }, LinearLayout.LayoutParams(-2, -2))
        setContentView(screen)
    }

    private fun showBrowserEngineFailure(reason: String?) {
        val screen = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(pageBg)
            setPadding(dp(28), dp(24), dp(28), dp(24))
        }
        screen.addView(TextView(this).apply {
            text = if (resources.configuration.locales[0].language == "pt") {
                "Não foi possível iniciar o motor do browser."
            } else {
                "The browser engine could not be started."
            }
            setTextColor(primaryText)
            textSize = 17f
            gravity = Gravity.CENTER
        }, LinearLayout.LayoutParams(-1, -2))
        screen.addView(TextView(this).apply {
            text = reason.orEmpty()
            setTextColor(secondaryText)
            textSize = 12f
            gravity = Gravity.CENTER
            setPadding(0, dp(12), 0, dp(20))
        }, LinearLayout.LayoutParams(-1, -2))
        screen.addView(TextView(this).apply {
            text = if (resources.configuration.locales[0].language == "pt") "Voltar" else "Back"
            setTextColor(accent)
            textSize = 14f
            gravity = Gravity.CENTER
            setPadding(dp(20), dp(12), dp(20), dp(12))
            setOnClickListener {
                finish()
                overridePendingTransition(0, 0)
            }
        }, LinearLayout.LayoutParams(-2, -2))
        setContentView(screen)
    }

    private fun handleRetainedResumeIntent(intent: Intent) {
        if (!intent.getBooleanExtra(EXTRA_RESUME_RETAINED_SESSION, false) ||
            intent.getStringExtra(EXTRA_INSTANCE_ID) != browserInstanceId) return

        retainedForFlutter = false
        suspendingToFlutter = false
        isFinishingWithResult = false
        tabCount = intent.getIntExtra(EXTRA_TAB_COUNT, tabCount).coerceAtLeast(1)
        menuLabels = runCatching {
            JSONObject(intent.getStringExtra(EXTRA_MENU_LABELS_JSON) ?: "{}")
        }.getOrDefault(menuLabels)
        if (::tabsButton.isInitialized) {
            (tabsButton.getChildAt(0) as? ImageView)?.setImageDrawable(
                MaterialSymbolsRounded.tabsCounterDrawable(this, tabCount, toolbarText(), dp(27))
            )
        }
        if (::webView.isInitialized && webView.url.isNullOrBlank()) {
            applyPageModeForUrl(webView, currentUrl)
            webView.loadUrl(currentUrl)
        }
        hideToolbar(false)
        updateToolbarColors()
    }


    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (!browserSurfaceInitialized) {
            pendingResumeIntent = intent
            return
        }
        handleRetainedResumeIntent(intent)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        persistTabState()
        super.onSaveInstanceState(outState)
        outState.putString(STATE_URL, currentUrl)
        outState.putString(STATE_TITLE, currentTitle)
        if (::webView.isInitialized) {
            outState.putInt(STATE_SCROLL_X, webView.scrollX)
            outState.putInt(STATE_SCROLL_Y, webView.scrollY)
        }
        // WebView history is stored in the bounded app-private tab snapshot,
        // not in savedInstanceState, to prevent TransactionTooLargeException.
    }

    private fun createInterface() {
        root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(pageBg)
            layoutParams = ViewGroup.LayoutParams(-1, -1)
        }

        ViewCompat.setOnApplyWindowInsetsListener(root) { view, insets ->
            val bars = insets.getInsets(WindowInsetsCompat.Type.systemBars())
            val ime = insets.getInsets(WindowInsetsCompat.Type.ime())
            view.setPadding(0, bars.top, 0, maxOf(bars.bottom, ime.bottom))
            insets
        }

        toolbar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(6), dp(5), dp(6), dp(5))
            setBackgroundColor(toolbarBg)
        }

        homeButtonIcon = MaterialSymbolsRounded.textView(
            this,
            if (isExternalEntry) "close" else "home",
            toolbarText(),
            26f,
            if (isExternalEntry) "Fechar" else "Início",
        )
        homeButtonIcon.translationY = dp(2).toFloat()
        val home = android.widget.FrameLayout(this).apply {
            contentDescription = if (isExternalEntry) "Fechar" else "Início"
            isClickable = true
            isFocusable = true
            background = selectableBackground()
            addView(homeButtonIcon, android.widget.FrameLayout.LayoutParams(dp(34), dp(34), Gravity.CENTER))
            setOnClickListener {
                if (isExternalEntry) {
                    finish()
                    overridePendingTransition(0, 0)
                } else finishToFlutter("home")
            }
        }
        toolbar.addView(home, LinearLayout.LayoutParams(dp(42), dp(46)))

        titlePill = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(12), 0, dp(12), 0)
            background = rounded(toolbarPillColor(), 10)
            isClickable = !isExternalEntry
            isFocusable = !isExternalEntry
            // Open the address/search sheet over this exact WebView instance.
            // Leaving the Activity here would destroy the live document and
            // force a reload when the user returns from Search.
            setOnClickListener { if (!isExternalEntry) finishToFlutter("search") }
        }

        faviconView = ImageView(this).apply {
            scaleType = ImageView.ScaleType.CENTER_CROP
            setImageDrawable(
                MaterialSymbolsRounded.svgDrawable(
                    this@OrbitBrowserActivity,
                    "search",
                    secondaryText,
                    dp(24),
                )
            )
        }

        titlePill.addView(
            faviconView,
            LinearLayout.LayoutParams(dp(24), dp(24))
        )

        titleView = TextView(this).apply {
            text = currentTitle.ifBlank { hostOf(currentUrl) }
            setTextColor(toolbarText())
            textSize = 14f
            maxLines = 1
            ellipsize = android.text.TextUtils.TruncateAt.END
            setPadding(dp(9), 0, 0, 0)
            typeface = android.graphics.Typeface.create(
                "sans-serif-medium",
                android.graphics.Typeface.NORMAL
            )
        }

        titlePill.addView(
            titleView,
            LinearLayout.LayoutParams(0, -2, 1f)
        )

        toolbar.addView(
            titlePill,
            LinearLayout.LayoutParams(0, dp(40), 1f).apply {
                marginStart = dp(2)
                marginEnd = dp(2)
            }
        )

        newTabButton = actionButton("add", "Nova aba") {
            finishToFlutter("newTab")
        }.also { button ->
            (button as? ViewGroup)?.getChildAt(0)?.translationY = dp(2).toFloat()
        }
        toolbar.addView(newTabButton, LinearLayout.LayoutParams(dp(38), dp(46)).apply {
            if (isExternalEntry) width = 0
        })
        if (isExternalEntry) newTabButton.visibility = View.GONE

        tabsButton = tabCountButton(tabCount) {
            finishToFlutter("tabs")
        }
        if (isExternalEntry) tabsButton.visibility = View.GONE

        toolbar.addView(
            tabsButton,
            LinearLayout.LayoutParams(if (isExternalEntry) 0 else dp(42), dp(46))
        )

        // Mantém os três pontos verticais do Orbit; o menu usa PopupWindow
        // arredondado, mas o botão original da barra não é substituído.
        moreButton = actionButton("more_vert", menuText("options", "More options")) {
            showBrowserPopupMenu(moreButton)
        }.also { button ->
            (button as? ViewGroup)?.getChildAt(0)?.translationY = dp(2).toFloat()
        }
        toolbar.addView(moreButton, LinearLayout.LayoutParams(dp(42), dp(46)))

        progress = ProgressBar(
            this,
            null,
            android.R.attr.progressBarStyleHorizontal
        ).apply {
            // Mais passos internos evitam o movimento aos saltos quando o
            // WebView actualiza o progresso em rajadas curtas.
            max = 1000
            progress = 0
            progressTintList =
                android.content.res.ColorStateList.valueOf(accent)
            progressBackgroundTintList =
                android.content.res.ColorStateList.valueOf(toolbarBg)
            visibility = View.GONE
        }

        // A barra e a linha de progresso pertencem ao mesmo contentor. Ao
        // recolher o app bar, a altura real do contentor passa a zero; não
        // fica uma faixa vazia entre a barra e a página.
        appBarContainer = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(toolbarBg)
            clipChildren = true
            clipToPadding = true
            addView(toolbar, LinearLayout.LayoutParams(-1, dp(56)))
            addView(progress, LinearLayout.LayoutParams(-1, dp(2)))
        }
        root.addView(appBarContainer, LinearLayout.LayoutParams(-1, dp(58)))

        findBar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(12), dp(4), dp(6), dp(4))
            setBackgroundColor(toolbarBg)
            visibility = View.GONE
        }

        findField = EditText(this).apply {
            setSingleLine(true)
            textSize = 14f
            setTextColor(primaryText)
            setHintTextColor(secondaryText)
            hint = "Localizar na página"
            background = null
            imeOptions = EditorInfo.IME_ACTION_SEARCH
            inputType = InputType.TYPE_CLASS_TEXT

            setOnEditorActionListener { _, _, _ ->
                webView.findNext(true)
                true
            }

            addTextChangedListener(object : android.text.TextWatcher {
                override fun beforeTextChanged(
                    s: CharSequence?,
                    start: Int,
                    count: Int,
                    after: Int
                ) = Unit

                override fun onTextChanged(
                    s: CharSequence?,
                    start: Int,
                    before: Int,
                    count: Int
                ) {
                    val query = s?.toString().orEmpty()
                    if (query.isBlank()) {
                        webView.clearMatches()
                    } else {
                        webView.findAllAsync(query)
                    }
                }

                override fun afterTextChanged(s: android.text.Editable?) = Unit
            })
        }

        findBar.addView(
            findField,
            LinearLayout.LayoutParams(0, dp(42), 1f)
        )

        findBar.addView(
            actionButton("arrow_upward", "Resultado anterior") {
                webView.findNext(false)
            },
            LinearLayout.LayoutParams(dp(38), dp(42))
        )

        findBar.addView(
            actionButton("arrow_downward", "Resultado seguinte") {
                webView.findNext(true)
            },
            LinearLayout.LayoutParams(dp(38), dp(42))
        )

        findBar.addView(
            actionButton("close", menuText("closeSearch", "Close search")) {
                closeFindBar()
            },
            LinearLayout.LayoutParams(dp(38), dp(42))
        )

        root.addView(findBar, LinearLayout.LayoutParams(-1, dp(50)))

        webView = WebView(this).apply {
            setBackgroundColor(pageBg)
            overScrollMode = View.OVER_SCROLL_NEVER
        }

        swipeRefreshLayout = object : SwipeRefreshLayout(this) {
            // Decide before SwipeRefreshLayout evaluates interception for this event.
            override fun onInterceptTouchEvent(event: MotionEvent): Boolean {
                if (this@OrbitBrowserActivity::webView.isInitialized) {
                    updatePullRefreshGuard(webView, event)
                }
                return super.onInterceptTouchEvent(event)
            }
        }.apply {
            setColorSchemeColors(accent)
            setProgressBackgroundColorSchemeColor(toolbarPillColor())
            setOnChildScrollUpCallback { _, _ ->
                !prefs.getBoolean(PREF_BROWSER_PULL_TO_REFRESH, true) ||
                    !pullRefreshCanStart ||
                    pullRefreshProbePending ||
                    pullRefreshBlockedByNestedScroll ||
                    webView.canScrollVertically(-1) ||
                    webView.scrollY > dp(1)
            }
            isEnabled = !previewOnly && prefs.getBoolean(PREF_BROWSER_PULL_TO_REFRESH, true)
            setOnRefreshListener {
                pullRefreshCanStart = false
                pullRefreshGestureActive = false
                pullRefreshProbePending = false
                pullRefreshProbeAllows = false
                pullRefreshBlockedByNestedScroll = true
                if (!prefs.getBoolean(PREF_BROWSER_PULL_TO_REFRESH, true)) {
                    isRefreshing = false
                } else if (::webView.isInitialized) {
                    reloadCurrentPage()
                } else {
                    isRefreshing = false
                }
            }
            addView(webView, ViewGroup.LayoutParams(-1, -1))
        }
        root.addView(swipeRefreshLayout, LinearLayout.LayoutParams(-1, 0, 1f))
        setContentView(root)
        applySystemBars()

        attachToolbarScrollHandling(webView)
    }

    /**
     * Usa o escurecimento moderno do Android System WebView.
     *
     * O algoritmo respeita o tema escuro implementado pelo próprio site e
     * só tenta escurecer algoritmicamente páginas sem tema escuro próprio,
     * quando o site não desativou explicitamente esta possibilidade.
     */
    private fun setProgressSmooth(target: Int, immediate: Boolean = false) {
        if (!::progress.isInitialized) return
        progressTarget = target.coerceIn(0, 100) * 10

        if (immediate) {
            progressAnimator?.cancel()
            progressAnimator = null
            progress.progress = progressTarget
            return
        }

        // As atualizações do WebView chegam em rajadas. Não reinicia a animação
        // por cada percentagem: a animação ativa segue o alvo mais recente e,
        // se necessário, inicia uma segunda fase contínua até o alcançar.
        if (progressAnimator?.isRunning == true) return
        val startValue = progress.progress
        if (startValue == progressTarget) return
        val initialDistance = kotlin.math.abs(progressTarget - startValue)
        val animator = ValueAnimator.ofFloat(0f, 1f).apply {
            duration = (360L + initialDistance / 2L).coerceIn(380L, 680L)
            interpolator = LinearInterpolator()
        }
        animator.addUpdateListener { update ->
            if (::progress.isInitialized && !isFinishing) {
                val targetNow = progressTarget
                val fraction = update.animatedFraction
                progress.progress = (startValue + (targetNow - startValue) * fraction)
                    .toInt().coerceIn(0, 1000)
            }
        }
        animator.addListener(object : android.animation.AnimatorListenerAdapter() {
            override fun onAnimationEnd(animation: android.animation.Animator) {
                if (progressAnimator === animator) progressAnimator = null
                if (!isFinishing && progress.progress != progressTarget) {
                    setProgressSmooth((progressTarget / 10).coerceIn(0, 100))
                } else if (!isFinishing && progressTarget >= 1000 && progress.progress >= 1000) {
                    hideProgressIfComplete()
                }
            }
        })
        progressAnimator = animator
        animator.start()
    }

    private fun hideProgressIfComplete() {
        if (!::progress.isInitialized || isFinishing ||
            progressTarget < 1000 || progress.progress < 1000 ||
            progress.visibility != View.VISIBLE
        ) return

        progress.animate().cancel()
        progress.animate()
            .alpha(0f)
            .setDuration(160L)
            .withEndAction {
                if (!isFinishing && progressTarget >= 1000 && progress.progress >= 1000) {
                    progress.visibility = View.GONE
                }
                progress.alpha = 1f
            }
            .start()
    }

    override fun onResume() {
        super.onResume()
        if (::swipeRefreshLayout.isInitialized) {
            swipeRefreshLayout.isEnabled = !previewOnly && prefs.getBoolean(PREF_BROWSER_PULL_TO_REFRESH, true)
        }
        if (!prefs.getBoolean(PREF_BROWSER_AUTO_HIDE_TOOLBAR, true) && toolbarHidden) {
            hideToolbar(false)
        }
        if (::webView.isInitialized) {
            // The Activity can sit underneath Flutter while Settings/Search is
            // open. Resume this exact WebView instead of recreating or reloading
            // its document, preserving DOM, JS state and the current scroll.
            webView.onResume()
            webView.resumeTimers()
            applyWebsiteDarkMode(webView.settings)
            webView.settings.cacheMode = when {
                incognito -> WebSettings.LOAD_NO_CACHE
                else -> WebSettings.LOAD_DEFAULT
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                webView.settings.offscreenPreRaster = allowOffscreenPreRaster
            }
            if (adBlockEnabled) {
                webView.post {
                    if (!isFinishing && ::webView.isInitialized && webView.url == currentUrl) {
                        webView.evaluateJavascript(AD_COSMETIC_FILTER_SCRIPT, null)
                    }
                }
            }
            updateToolbarColors()
        }
    }

    private fun applyWebsiteDarkMode(settings: WebSettings) {
        val followsAppTheme = prefs.getBoolean(PREF_SITE_THEME_FOLLOWS_APP, true)
        val forceDarkWebsites = prefs.getBoolean(PREF_FORCE_DARK, false)
        val shouldDarken = incognito || forceDarkWebsites || (dark && followsAppTheme)

        try {
            if (WebViewFeature.isFeatureSupported(
                    WebViewFeature.ALGORITHMIC_DARKENING
                )
            ) {
                WebSettingsCompat.setAlgorithmicDarkeningAllowed(
                    settings,
                    shouldDarken
                )
                return
            }

            // Compatibilidade para WebViews antigos. Em apps com target SDK 33+
            // a API FORCE_DARK é ignorada, por isso não é usada nesse cenário.
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU &&
                WebViewFeature.isFeatureSupported(WebViewFeature.FORCE_DARK)
            ) {
                @Suppress("DEPRECATION")
                WebSettingsCompat.setForceDark(
                    settings,
                    if (shouldDarken) {
                        WebSettingsCompat.FORCE_DARK_ON
                    } else {
                        WebSettingsCompat.FORCE_DARK_OFF
                    }
                )

                if (WebViewFeature.isFeatureSupported(
                        WebViewFeature.FORCE_DARK_STRATEGY
                    )
                ) {
                    @Suppress("DEPRECATION")
                    WebSettingsCompat.setForceDarkStrategy(
                        settings,
                        WebSettingsCompat.DARK_STRATEGY_PREFER_WEB_THEME_OVER_USER_AGENT_DARKENING
                    )
                }
            }
        } catch (_: UnsupportedOperationException) {
            // O WebView instalado pode não disponibilizar o recurso.
        } catch (_: RuntimeException) {
            // Uma implementação OEM incompatível não deve interromper a navegação.
        }
    }

    private fun configureUserScripts() {
        extensionScriptHandlers.forEach { handler -> runCatching { handler.remove() } }
        extensionScriptHandlers.clear()
        fallbackExtensionInjections = emptyList()
        if (incognito || previewOnly) return

        val scripts = NativeBrowserExtensions.enabledInjections(this)
        if (scripts.isEmpty()) return

        if (WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) {
            val fallback = mutableListOf<String>()
            scripts.forEach { script ->
                val registered = runCatching {
                    WebViewCompat.addDocumentStartJavaScript(webView, script, setOf("*"))
                }.getOrNull()
                if (registered != null) extensionScriptHandlers += registered else fallback += script
            }
            fallbackExtensionInjections = fallback
        } else {
            fallbackExtensionInjections = scripts
        }
    }

    /**
     * Track the DOM element that owns the current pointer gesture.  This is
     * called from the single WebView touch listener (the previous version
     * installed a second listener earlier, which was later overwritten by
     * the pre-connect listener and silently disabled the protection).
     *
     * While the DOM probe is pending, SwipeRefreshLayout is told that the child
     * can scroll up.  That prevents its interception race on quick gestures.
     */
    private fun updatePullRefreshGuard(view: WebView, event: MotionEvent) {
        if (event.actionMasked == MotionEvent.ACTION_DOWN || event.actionMasked == MotionEvent.ACTION_MOVE) {
            lastTouchX = event.x
            lastTouchY = event.y
        }
        if (!prefs.getBoolean(PREF_BROWSER_PULL_TO_REFRESH, true)) {
            pullRefreshGestureActive = false
            pullRefreshProbePending = false
            pullRefreshProbeAllows = false
            pullRefreshCanStart = false
            pullRefreshBlockedByNestedScroll = true
            pullRefreshProbeTimeout?.let { pullRefreshGuardHandler.removeCallbacks(it) }
            pullRefreshProbeTimeout = null
            return
        }

        fun refreshEligibility(x: Float, y: Float) {
            if (!pullRefreshGestureActive || pullRefreshGestureHorizontal ||
                pullRefreshProbePending || !pullRefreshProbeAllows) {
                pullRefreshCanStart = false
                pullRefreshBlockedByNestedScroll = true
                return
            }
            val dx = abs(x - pullRefreshGestureStartX)
            val dy = y - pullRefreshGestureStartY
            val touchSlop = maxOf(dp(8).toFloat(), android.view.ViewConfiguration.get(this).scaledTouchSlop.toFloat())
            val deliberateDownwardPull = dy > touchSlop && dy > dx * 1.18f
            val pageIsAtTop = !view.canScrollVertically(-1) && view.scrollY <= dp(1)
            pullRefreshCanStart = deliberateDownwardPull && pageIsAtTop
            pullRefreshBlockedByNestedScroll = !pullRefreshCanStart
        }

        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                pullRefreshGestureId += 1
                val gestureId = pullRefreshGestureId
                pullRefreshGestureActive = true
                pullRefreshGestureHorizontal = false
                pullRefreshGestureStartX = event.x
                pullRefreshGestureStartY = event.y
                pullRefreshProbePending = true
                pullRefreshProbeAllows = false
                pullRefreshCanStart = false
                // Fail closed until the async DOM hit-test finishes. A fast
                // flick must never let SwipeRefreshLayout steal a carousel.
                pullRefreshBlockedByNestedScroll = true
                pullRefreshProbeTimeout?.let { pullRefreshGuardHandler.removeCallbacks(it) }
                val timeout = Runnable {
                    if (pullRefreshGestureId == gestureId && pullRefreshGestureActive && pullRefreshProbePending) {
                        pullRefreshProbePending = false
                        pullRefreshProbeAllows = false
                        pullRefreshCanStart = false
                        pullRefreshBlockedByNestedScroll = true
                    }
                }
                pullRefreshProbeTimeout = timeout
                pullRefreshGuardHandler.postDelayed(timeout, 360L)

                val density = resources.displayMetrics.density.coerceAtLeast(1f)
                val pageScale = view.scale.takeIf { it > 0f } ?: 1f
                val cssX = (event.x / density / pageScale).toInt().coerceAtLeast(0)
                val cssY = (event.y / density / pageScale).toInt().coerceAtLeast(0)
                val script = """(() => {
                  try {
                    let node = document.elementFromPoint($cssX, $cssY);
                    const nestedSurface = 'iframe,frame,input,textarea,select,button,[contenteditable="true"],[role="slider"],input[type="range"],[aria-roledescription="carousel"],[data-horizontal-scroll],[data-scroll-container],.swiper,.swiper-container,.slick-slider,.slick-list,.owl-carousel,.splide,.splide__track,.glide,.embla,.flickity-viewport,.carousel,.slider,.horizontal-scroll,.overflow-auto,.overflow-y-auto,.overflow-x-auto';
                    while (node && node !== document.documentElement) {
                      if (node.matches && node.matches(nestedSurface)) return true;
                      const style = getComputedStyle(node);
                      const overflowY = /(auto|scroll|overlay|hidden)/.test(style.overflowY);
                      const overflowX = /(auto|scroll|overlay|hidden)/.test(style.overflowX);
                      const verticalScroller = overflowY && node.scrollHeight > node.clientHeight + 2;
                      const horizontalScroller = overflowX && node.scrollWidth > node.clientWidth + 2;
                      const touchAction = style.touchAction || '';
                      const scrollSnap = style.scrollSnapType && style.scrollSnapType !== 'none';
                      const gestureSurface = /(^|\s)(pan-x|none)(\s|$)/.test(touchAction) || !!scrollSnap;
                      if (verticalScroller || horizontalScroller || gestureSurface) return true;
                      if (node.parentElement) node = node.parentElement;
                      else {
                        const tree = node.getRootNode && node.getRootNode();
                        node = tree && tree.host ? tree.host : null;
                      }
                    }
                    const root = document.scrollingElement || document.documentElement;
                    return !!((root && root.scrollTop > 1) || (document.body && document.body.scrollTop > 1));
                  } catch (_) { return true; }
                })()"""
                runCatching {
                    view.evaluateJavascript(script) { value ->
                        if (pullRefreshGestureId != gestureId || !pullRefreshGestureActive || !pullRefreshProbePending) return@evaluateJavascript
                        pullRefreshProbeTimeout?.let { pullRefreshGuardHandler.removeCallbacks(it) }
                        pullRefreshProbeTimeout = null
                        pullRefreshProbePending = false
                        pullRefreshProbeAllows = value == "false"
                        refreshEligibility(lastTouchX, lastTouchY)
                    }
                }.onFailure {
                    if (pullRefreshGestureId == gestureId) {
                        pullRefreshProbePending = false
                        pullRefreshProbeAllows = false
                        pullRefreshCanStart = false
                        pullRefreshBlockedByNestedScroll = true
                    }
                }
            }

            MotionEvent.ACTION_MOVE -> {
                if (pullRefreshGestureActive) {
                    val dx = abs(event.x - pullRefreshGestureStartX)
                    val dy = abs(event.y - pullRefreshGestureStartY)
                    val touchSlop = maxOf(dp(8).toFloat(), android.view.ViewConfiguration.get(this).scaledTouchSlop.toFloat())
                    if (!pullRefreshGestureHorizontal && dx > touchSlop && dx > dy * .82f) {
                        // Horizontal galleries, carousels and tab rails always
                        // keep their gesture; the parent may not intercept it.
                        pullRefreshGestureHorizontal = true
                        pullRefreshCanStart = false
                        pullRefreshBlockedByNestedScroll = true
                    } else {
                        refreshEligibility(event.x, event.y)
                    }
                }
            }

            MotionEvent.ACTION_POINTER_DOWN -> {
                // Multi-touch gestures (pinch/zoom) must never become a refresh.
                pullRefreshGestureHorizontal = true
                pullRefreshCanStart = false
                pullRefreshBlockedByNestedScroll = true
            }

            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                pullRefreshGestureActive = false
                pullRefreshProbePending = false
                pullRefreshProbeAllows = false
                pullRefreshCanStart = false
                pullRefreshBlockedByNestedScroll = false
                pullRefreshGestureHorizontal = false
                pullRefreshProbeTimeout?.let { pullRefreshGuardHandler.removeCallbacks(it) }
                pullRefreshProbeTimeout = null
            }
        }
    }

    private fun attachToolbarScrollHandling(view: WebView) {
        if (Build.VERSION.SDK_INT < 23) return
        view.setOnScrollChangeListener {
                    _, _, scrollY, _, oldScrollY ->
                if (!prefs.getBoolean(PREF_BROWSER_AUTO_HIDE_TOOLBAR, true)) {
                    if (toolbarHidden) hideToolbar(false)
                    lastScrollDirection = 0
                    accumulatedScrollDelta = 0
                    reverseScrollDelta = 0
                    return@setOnScrollChangeListener
                }
                val delta = scrollY - oldScrollY
                if (delta == 0) return@setOnScrollChangeListener

                // A alteração da altura da AppBar pode produzir callbacks de
                // compensação do WebView. Estes não são gestos do utilizador e
                // ficam fora da acumulação direcional até o layout estabilizar.
                if (SystemClock.uptimeMillis() < toolbarScrollFreezeUntilMs) {
                    lastScrollDirection = 0
                    accumulatedScrollDelta = 0
                    reverseScrollDelta = 0
                    return@setOnScrollChangeListener
                }
                if (abs(delta) < dp(2)) return@setOnScrollChangeListener

                // No topo, a barra fica sempre visível e a memória de direção
                // é reiniciada para não transportar oscilações entre páginas.
                if (scrollY <= dp(4)) {
                    lastScrollDirection = 0
                    accumulatedScrollDelta = 0
                    reverseScrollDelta = 0
                    hideToolbar(false)
                    return@setOnScrollChangeListener
                }

                val direction = if (delta > 0) 1 else -1
                val distance = abs(delta)

                if (lastScrollDirection == 0) {
                    lastScrollDirection = direction
                    accumulatedScrollDelta = distance
                    reverseScrollDelta = 0
                } else if (direction == lastScrollDirection) {
                    // Pequenas inversões em gestos lentos são descontadas,
                    // em vez de trocar imediatamente o estado da barra.
                    if (reverseScrollDelta > 0) {
                        accumulatedScrollDelta =
                            (accumulatedScrollDelta - reverseScrollDelta).coerceAtLeast(0)
                        reverseScrollDelta = 0
                    }
                    accumulatedScrollDelta += distance
                } else {
                    // Uma inversão só é aceite após uma distância consistente.
                    // O filtro evita alternância causada por sub-píxeis e por
                    // páginas que atualizam o scroll de forma incremental.
                    reverseScrollDelta += distance
                    val reversalThreshold = dp(22)
                    if (reverseScrollDelta < reversalThreshold) {
                        return@setOnScrollChangeListener
                    }

                    lastScrollDirection = direction
                    accumulatedScrollDelta =
                        (reverseScrollDelta - reversalThreshold).coerceAtLeast(0)
                    reverseScrollDelta = 0
                }

                val triggerDistance = if (direction > 0) dp(48) else dp(30)
                if (direction > 0 && scrollY > dp(112) &&
                    accumulatedScrollDelta >= triggerDistance
                ) {
                    hideToolbar(true)
                    accumulatedScrollDelta = 0
                } else if (direction < 0 &&
                    accumulatedScrollDelta >= triggerDistance
                ) {
                    hideToolbar(false)
                    accumulatedScrollDelta = 0
                }
        }
    }

    /** Route PWA ServiceWorker requests through the offline project's private HTTPS origin. */
    private fun configureOfflineServiceWorkerSupport() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return
        runCatching {
            ServiceWorkerController.getInstance().setServiceWorkerClient(
                object : ServiceWorkerClient() {
                    override fun shouldInterceptRequest(
                        request: WebResourceRequest,
                    ): WebResourceResponse? {
                        if (request.url.host?.equals("appassets.androidplatform.net", ignoreCase = true) != true) {
                            return null
                        }
                        return offlineAssetLoader.shouldInterceptRequest(request.url)
                    }
                }
            )
        }
    }

    private fun configureWebView() {
        adBlockRules.start()
        configureOfflineServiceWorkerSupport()
        val settings = webView.settings

        settings.javaScriptEnabled = true
        settings.domStorageEnabled = !incognito
        settings.databaseEnabled = !incognito
        settings.loadsImagesAutomatically = imagesEnabled
        settings.blockNetworkImage = false
        settings.loadWithOverviewMode = false
        settings.useWideViewPort = true
        settings.setSupportZoom(true)
        settings.builtInZoomControls = true
        settings.displayZoomControls = false
        settings.textZoom = textSizePercent

        settings.cacheMode = if (incognito) {
            WebSettings.LOAD_NO_CACHE
        } else {
            // LOAD_CACHE_ELSE_NETWORK can replay expired login/redirect pages.
            // Chromium's default mode still uses HTTP cache validation correctly.
            WebSettings.LOAD_DEFAULT
        }
        // Let the installed Chromium/WebView keep a previously visited page's
        // live renderer state for back/forward navigation when supported.
        // Private pages deliberately do not enter this shared history cache.
        OrbitWebViewCapabilities.configureFastHistory(
            settings,
            privateMode = incognito,
            acceleratorEnabled = navigationAcceleratorEnabled,
        )
        OrbitWebViewCapabilities.configureFavicons(settings)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            // Pré-renderização ajuda a reduzir o atraso visual ao voltar a uma
            // página; desligada em incógnito para reduzir retenção de memória.
            settings.offscreenPreRaster = allowOffscreenPreRaster
        }

        applyWebsiteDarkMode(settings)

        // Chrome-compatible mode lets publishers load HTTP images/resources inside HTTPS pages
        // while the WebView still upgrades/blocks content according to its mixed-content rules.
        settings.mixedContentMode = WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE
        settings.mediaPlaybackRequiresUserGesture = true
        settings.javaScriptCanOpenWindowsAutomatically = true
        settings.setSupportMultipleWindows(true)
        // Only grant file:// access when the user explicitly opened an HTML
        // document. File-to-file and file-to-network script access stay disabled.
        val openedLocalFile = localHtmlDocumentUri?.scheme.equals("file", ignoreCase = true)
        settings.allowFileAccess = openedLocalFile
        // The selected HTML can be opened from file://, but scripts are not
        // allowed to read other file:// URLs. This keeps local HTML rendering
        // available without granting cross-file JavaScript access.
        settings.allowFileAccessFromFileURLs = false
        settings.allowUniversalAccessFromFileURLs = false
        settings.allowContentAccess = true

        if (Build.VERSION.SDK_INT >= 26) {
            settings.safeBrowsingEnabled = true
        }

        originalUserAgent = settings.userAgentString
        applyPageModeForUrl(webView, currentUrl)
        configureUserScripts()

        CookieManager.getInstance().setAcceptCookie(!incognito)
        CookieManager.getInstance().setAcceptThirdPartyCookies(
            webView,
            !incognito
        )

        webView.webViewClient = object : WebViewClient() {

            override fun shouldOverrideUrlLoading(
                view: WebView,
                request: WebResourceRequest
            ): Boolean {
                val uri = request.url
                val scheme = uri.scheme?.lowercase(Locale.ROOT).orEmpty()

                if (scheme == "browseit" && uri.host == "retry") {
                    retryFailedNavigation()
                    return true
                }
                if (scheme == "browseit" && uri.host == "home") {
                    finishToFlutter("home")
                    return true
                }
                if (scheme == "http" || scheme == "https") {
                    applyPageModeForUrl(view, uri.toString())
                    return false
                }
                if (localHtmlDocumentUri != null && scheme in setOf("file", "content", "about", "data")) return false

                return openExternalUri(uri)
            }

            @Suppress("DEPRECATION")
            override fun shouldOverrideUrlLoading(
                view: WebView,
                url: String
            ): Boolean {
                val uri = Uri.parse(url)
                if (uri.scheme == "browseit" && uri.host == "retry") {
                    retryFailedNavigation()
                    return true
                }
                if (uri.scheme == "browseit" && uri.host == "home") {
                    finishToFlutter("home")
                    return true
                }
                if (uri.scheme == "http" || uri.scheme == "https") {
                    applyPageModeForUrl(view, uri.toString())
                    return false
                }
                if (localHtmlDocumentUri != null && uri.scheme in setOf("file", "content", "about", "data")) return false

                return openExternalUri(uri)
            }

            override fun shouldInterceptRequest(
                view: WebView,
                request: WebResourceRequest
            ): WebResourceResponse? {
                // Bundles HTML/CSS/JS/images are served from a private HTTPS-like
                // origin. This preserves same-origin rules and supports local ES
                // modules, fetch(), IndexedDB and service-worker registration.
                offlineAssetLoader.shouldInterceptRequest(request.url)?.let { return it }
                if (adBlockEnabled && isBlocked(request.url, request)) {
                    recordBlockedRequest()
                    return WebResourceResponse(
                        "text/plain",
                        "utf-8",
                        ByteArrayInputStream(ByteArray(0))
                    )
                }

                return super.shouldInterceptRequest(view, request)
            }

            override fun onPageStarted(
                view: WebView,
                url: String,
                favicon: Bitmap?
            ) {
                pullRefreshCanStart = false
                pullRefreshProbePending = false
                pullRefreshProbeAllows = false
                pullRefreshBlockedByNestedScroll = true
                applyPageModeForUrl(view, url)
                if (url.startsWith(INTERNAL_ERROR_BASE)) {
                    showingInternalErrorPage = true
                    if (::swipeRefreshLayout.isInitialized) swipeRefreshLayout.isRefreshing = false
                    hideToolbar(false)
                    setProgressSmooth(100, immediate = true)
                    progress.visibility = View.GONE
                    refreshTitle()
                    updateToolbarColors()
                    return
                }

                showingInternalErrorPage = false
                applyWebsiteDarkMode(view.settings)
                failedNavigationUrl = null
                errorPageBackTargetIndex = null
                currentUrl = url
                currentTitle = ""
                latestPageMetrics = null
                pageToolbarColor = null
                lastScrollDirection = 0
                accumulatedScrollDelta = 0
                reverseScrollDelta = 0
                pageZoomRequestId++
                appliedPageZoomPercent = 100
                hideToolbar(false)
                setProgressSmooth(0, immediate = true)
                progress.visibility = View.VISIBLE
                progress.alpha = 1f
                refreshTitle()
                updateToolbarColors()
            }

            override fun onPageFinished(view: WebView, url: String) {
                if (view === webView) rendererRecoveryAttempts = 0
                if (url.startsWith(INTERNAL_ERROR_BASE) || showingInternalErrorPage) {
                    if (::swipeRefreshLayout.isInitialized) swipeRefreshLayout.isRefreshing = false
                    setProgressSmooth(100, immediate = true)
                    progress.visibility = View.GONE
                    refreshTitle()
                    updateToolbarColors()
                    view.evaluateJavascript("(function(){var b=document.getElementById('reload');if(b&&!b.dataset.browseitBound){b.dataset.browseitBound='1';b.addEventListener('click',function(e){e.preventDefault();window.location.href='browseit://retry';});}})();", null)
                    return
                }

                if (view === webView) {
                    lastSuccessfulHistoryIndex = runCatching { view.copyBackForwardList().currentIndex }.getOrDefault(lastSuccessfulHistoryIndex)
                }
                currentUrl = url
                currentTitle = view.title?.takeIf { it.isNotBlank() } ?: hostOf(url)

                if (::swipeRefreshLayout.isInitialized) swipeRefreshLayout.isRefreshing = false
                setProgressSmooth(100)
                progress.postDelayed({ hideProgressIfComplete() }, 520L)

                refreshTitle()
                updateToolbarColors()
                view.evaluateJavascript(MEDIA_COMPATIBILITY_SCRIPT, null)
                applyViewportForUrl(view, url)

                // Collect navigation timing after paint work has settled. This
                // is deliberately asynchronous and never delays the page load.
                if (navigationAcceleratorEnabled && !incognito) {
                    val measuredUrl = url
                    view.postDelayed({
                        if (!isFinishing && view === webView && view.url == measuredUrl) {
                            OrbitPageMetricsCollector.collect(view) { metrics ->
                                if (!isFinishing && view === webView && view.url == measuredUrl) {
                                    latestPageMetrics = metrics
                                }
                            }
                        }
                    }, 220L)
                }
                if (adBlockEnabled) {
                    view.evaluateJavascript(AD_COSMETIC_FILTER_SCRIPT, null)
                }
                // Compatibilidade para versões do WebView que ainda não expõem
                // DOCUMENT_START_SCRIPT. Os scripts mantêm os próprios filtros
                // @match/@include/@exclude antes de executar.
                fallbackExtensionInjections.forEach { script ->
                    view.evaluateJavascript(script, null)
                }
                view.post {
                    val restoredX = pendingRestoredScrollX
                    val restoredY = pendingRestoredScrollY
                    if (restoredX != null || restoredY != null) {
                        view.scrollTo(restoredX ?: 0, restoredY ?: 0)
                        pendingRestoredScrollX = null
                        pendingRestoredScrollY = null
                    }
                    applyPageZoomToCurrentPage()
                    view.postDelayed({
                        if (!isFinishing && !incognito && view.url == currentUrl) {
                            persistTabState()
                        }
                    }, 350L)
                }
            }

            override fun onRenderProcessGone(view: WebView, detail: android.webkit.RenderProcessGoneDetail): Boolean {
                if (view !== webView) {
                    (view.parent as? ViewGroup)?.removeView(view)
                    runCatching { view.destroy() }
                    return true
                }

                val resumeUrl = currentUrl
                val recoveredHistory = runCatching {
                    Bundle().also { state -> view.saveState(state) }
                }.getOrNull()
                rendererRecoveryAttempts += 1
                (view.parent as? ViewGroup)?.removeView(view)
                runCatching { view.stopLoading() }
                runCatching { view.webChromeClient = null }
                runCatching { view.destroy() }

                // A replacement WebView is also needed for the terminal error
                // page; never call loadDataWithBaseURL on the renderer that died.
                webView = WebView(this@OrbitBrowserActivity).apply {
                    setBackgroundColor(pageBg)
                    overScrollMode = View.OVER_SCROLL_NEVER
                }
                swipeRefreshLayout.addView(webView, ViewGroup.LayoutParams(-1, -1))
                configureWebView()
                attachToolbarScrollHandling(webView)

                if (rendererRecoveryAttempts > 1) {
                    showInternalErrorPage(
                        resumeUrl,
                        localizedBrowserText(
                            "A página encerrou o processo de renderização duas vezes. Fecha a aba ou tenta novamente.",
                            "The page crashed the renderer twice. Close the tab or try again."
                        ),
                        -1,
                    )
                    return true
                }

                val restoredRendererState = recoveredHistory?.let { state ->
                    runCatching { webView.restoreState(state) != null }.getOrDefault(false)
                } == true
                webView.post {
                    if (isFinishing) return@post
                    if (restoredRendererState) {
                        currentUrl = webView.url?.takeIf { it.isNotBlank() } ?: resumeUrl
                        currentTitle = webView.title?.takeIf { it.isNotBlank() } ?: currentTitle
                        refreshTitle()
                        webView.reload()
                    } else if (resumeUrl.isNotBlank()) {
                        webView.loadUrl(resumeUrl)
                    }
                }

                showBrowserSnackbar(
                    localizedBrowserText(
                        "A página foi recuperada após uma falha do motor.",
                        "The page was recovered after a renderer failure."
                    )
                )
                return true
            }

            override fun onReceivedHttpAuthRequest(
                view: WebView,
                handler: HttpAuthHandler,
                host: String,
                realm: String?,
            ) {
                showHttpAuthenticationPrompt(handler, host, realm)
            }

            override fun onReceivedError(
                view: WebView,
                request: WebResourceRequest,
                error: WebResourceError
            ) {
                if (request.isForMainFrame && !showingInternalErrorPage &&
                    !request.url.toString().startsWith(INTERNAL_ERROR_BASE)) {
                    val description = error.description?.toString()
                        ?: menuText("loadingError", "Could not load this page.")
                    showInternalErrorPage(request.url.toString(), description, error.errorCode)
                }
            }

            // Keep HTTP 4xx/5xx response bodies inside the WebView. Many sites
            // deliberately serve branded 401/403/404/500 pages; replacing them
            // with BrowseIt's network-error page breaks normal web navigation.
            // Transport/DNS/TLS failures are still handled by onReceivedError
            // and onReceivedSslError below.

            override fun onReceivedSslError(
                view: WebView,
                handler: SslErrorHandler,
                error: android.net.http.SslError
            ) {
                handler.cancel()
                if (!showingInternalErrorPage) {
                    showInternalErrorPage(
                        error.url ?: currentUrl,
                        "SSL_CERTIFICATE_ERROR ${error.toString()}",
                        error.primaryError,
                    )
                }
            }

        }

        webView.webChromeClient = object : WebChromeClient() {

            override fun onPermissionRequest(request: PermissionRequest) {
                handleWebPermissionRequest(request)
            }

            override fun onPermissionRequestCanceled(request: PermissionRequest) {
                runOnUiThread {
                    val pending = pendingWebPermission
                    if (pending?.request === request) {
                        pendingWebPermission = null
                        webPermissionDialog?.setOnDismissListener(null)
                        webPermissionDialog?.dismiss()
                        webPermissionDialog = null
                    }
                }
            }

            override fun onGeolocationPermissionsShowPrompt(
                origin: String,
                callback: GeolocationPermissions.Callback,
            ) {
                handleGeolocationPermissionRequest(origin, callback)
            }

            override fun onProgressChanged(view: WebView, newProgress: Int) {
                setProgressSmooth(newProgress)
                progress.visibility = View.VISIBLE
                if (newProgress >= 100) {
                    swipeRefreshLayout.isRefreshing = false
                    progress.postDelayed({ hideProgressIfComplete() }, 460L)
                }
            }

            override fun onReceivedTitle(view: WebView, title: String?) {
                if (!title.isNullOrBlank()) currentTitle = title
                refreshTitle()
            }

            override fun onReceivedIcon(view: WebView, icon: Bitmap?) {
                if (icon != null) {
                    faviconView.setImageDrawable(BitmapDrawable(resources, icon))
                }
            }

            // Pop-ups disparados por uma acção do utilizador são convertidos
            // em novas abas Flutter; janelas silenciosas de anúncios são bloqueadas.
            override fun onCreateWindow(
                view: WebView?,
                isDialog: Boolean,
                isUserGesture: Boolean,
                resultMsg: android.os.Message,
            ): Boolean {
                if (!isUserGesture || isFinishing || isFinishingWithResult) return false
                val popupWebView = WebView(this@OrbitBrowserActivity)
                popupWebView.settings.apply {
                    javaScriptEnabled = true
                    domStorageEnabled = !incognito
                    databaseEnabled = !incognito
                    loadsImagesAutomatically = true
                    blockNetworkImage = false
                    cacheMode = if (incognito) WebSettings.LOAD_NO_CACHE else WebSettings.LOAD_DEFAULT
                    mixedContentMode = WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE
                    javaScriptCanOpenWindowsAutomatically = true
                    setSupportMultipleWindows(false)
                    allowFileAccess = false
                    allowFileAccessFromFileURLs = false
                    allowUniversalAccessFromFileURLs = false
                    allowContentAccess = true
                    userAgentString = webView.settings.userAgentString
                }
                CookieManager.getInstance().setAcceptThirdPartyCookies(popupWebView, !incognito)
                var forwarded = false
                popupWebView.webViewClient = object : WebViewClient() {
                    override fun onPageStarted(
                        popup: WebView,
                        url: String?,
                        favicon: Bitmap?,
                    ) {
                        super.onPageStarted(popup, url, favicon)
                        val target = url.orEmpty()
                        if (!forwarded && (target.startsWith("https://") || target.startsWith("http://"))) {
                            forwarded = true
                            popup.stopLoading()
                            runOnUiThread {
                                if (!isFinishing && !isFinishingWithResult) {
                                    if (isExternalEntry) {
                                        // External/default-browser mode is a single-page surface:
                                        // target=_blank navigates this WebView instead of leaving
                                        // the caller task or opening the full Flutter shell.
                                        applyPageModeForUrl(webView, target)
                                        webView.loadUrl(target)
                                    } else {
                                        finishToFlutter("newTab", target)
                                    }
                                }
                                popup.post { runCatching { popup.destroy() } }
                            }
                        }
                    }

                    override fun shouldOverrideUrlLoading(
                        popup: WebView,
                        request: WebResourceRequest,
                    ): Boolean {
                        val scheme = request.url.scheme?.lowercase(Locale.ROOT).orEmpty()
                        if (scheme == "http" || scheme == "https" || scheme == "about") return false
                        runOnUiThread { if (!isFinishing) openExternalUri(request.url) }
                        return true
                    }
                }
                val transport = resultMsg.obj as? WebView.WebViewTransport ?: run {
                    popupWebView.destroy()
                    return false
                }
                transport.webView = popupWebView
                resultMsg.sendToTarget()
                return true
            }

            override fun onJsAlert(
                view: WebView?,
                url: String?,
                message: String?,
                result: JsResult,
            ): Boolean {
                orbitDialogBuilder()
                    .setTitle(hostOf(url.orEmpty()))
                    .setMessage(message.orEmpty())
                    .setPositiveButton(android.R.string.ok) { _, _ -> result.confirm() }
                    .setOnCancelListener { result.cancel() }
                    .show()
                return true
            }

            override fun onJsConfirm(
                view: WebView?,
                url: String?,
                message: String?,
                result: JsResult,
            ): Boolean {
                orbitDialogBuilder()
                    .setTitle(hostOf(url.orEmpty()))
                    .setMessage(message.orEmpty())
                    .setNegativeButton(android.R.string.cancel) { _, _ -> result.cancel() }
                    .setPositiveButton(android.R.string.ok) { _, _ -> result.confirm() }
                    .setOnCancelListener { result.cancel() }
                    .show()
                return true
            }

            override fun onJsPrompt(
                view: WebView?,
                url: String?,
                message: String?,
                defaultValue: String?,
                result: JsPromptResult,
            ): Boolean {
                val input = EditText(this@OrbitBrowserActivity).apply {
                    setText(defaultValue.orEmpty())
                    setSelection(text.length)
                    setTextColor(primaryText)
                    setHintTextColor(secondaryText)
                }
                orbitDialogBuilder()
                    .setTitle(hostOf(url.orEmpty()))
                    .setMessage(message.orEmpty())
                    .setView(input)
                    .setNegativeButton(android.R.string.cancel) { _, _ -> result.cancel() }
                    .setPositiveButton(android.R.string.ok) { _, _ -> result.confirm(input.text?.toString().orEmpty()) }
                    .setOnCancelListener { result.cancel() }
                    .show()
                return true
            }

            override fun onShowFileChooser(
                view: WebView?,
                filePathCallback: android.webkit.ValueCallback<Array<Uri>>,
                fileChooserParams: FileChooserParams,
            ): Boolean {
                uploadFileCallback?.onReceiveValue(null)
                uploadFileCallback = filePathCallback
                return try {
                    startActivityForResult(fileChooserParams.createIntent(), uploadFileRequestCode)
                    true
                } catch (_: Exception) {
                    uploadFileCallback = null
                    filePathCallback.onReceiveValue(null)
                    false
                }
            }

            override fun onShowCustomView(
                view: View,
                callback: CustomViewCallback
            ) {
                if (customView != null) {
                    callback.onCustomViewHidden()
                    return
                }

                customView = view
                customViewCallback = callback

                swipeRefreshLayout.removeView(webView)
                root.removeView(swipeRefreshLayout)
                root.addView(view, LinearLayout.LayoutParams(-1, 0, 1f))

                appBarContainer.visibility = View.GONE
                progress.visibility = View.GONE

                window.decorView.systemUiVisibility =
                    View.SYSTEM_UI_FLAG_FULLSCREEN or
                    View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or
                    View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
            }

            override fun onHideCustomView() {
                hideCustomView()
            }
        }

        webView.setDownloadListener(
            DownloadListener { url, userAgent, disposition, mimeType, _ ->
                if (incognito) {
                    showBrowserSnackbar("Transferências desativadas no modo privado.")
                } else {
                    startDownload(url, userAgent, disposition, mimeType)
                }
            }
        )

        webView.setOnTouchListener { _, event ->
            // Pull-to-refresh is decided by SwipeRefreshLayout before interception;
            // this listener only updates touch coordinates and link preconnect.
            if (event.actionMasked == MotionEvent.ACTION_DOWN ||
                event.actionMasked == MotionEvent.ACTION_MOVE
            ) {
                lastTouchX = event.x
                lastTouchY = event.y
            }
            if (event.actionMasked == MotionEvent.ACTION_DOWN) {
                preconnectLinkAtTouch(event.x, event.y)
            }
            false
        }

        webView.setOnLongClickListener {
            inspectElementAtTouch(webView.hitTestResult)
            true
        }
    }

    /**
     * Browser-origin permissions are handled in two stages: the site must
     * explicitly receive consent, and Android must independently grant the
     * matching runtime permission. Non-secure origins and unsupported WebView
     * resources are denied instead of being silently forwarded to Android.
     */
    private fun isSecurePermissionOrigin(origin: Uri): Boolean {
        val scheme = origin.scheme?.lowercase(Locale.ROOT).orEmpty()
        if (scheme == "https") return true
        if (scheme != "http") return false
        val host = origin.host.orEmpty().lowercase(Locale.ROOT).removePrefix("[").removeSuffix("]")
        return host == "localhost" || host.endsWith(".localhost") ||
            host == "127.0.0.1" || host == "::1"
    }

    private fun originPermissionKey(prefix: String, origin: String): String {
        val encoded = Base64.encodeToString(origin.toByteArray(Charsets.UTF_8), Base64.NO_WRAP)
        return "${prefix}_${encoded}"
    }

    private fun androidPermissionGranted(permission: String): Boolean =
        ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED

    private fun handleWebPermissionRequest(request: PermissionRequest) {
        runOnUiThread {
            if (isFinishing || isDestroyed || previewOnly) {
                runCatching { request.deny() }
                return@runOnUiThread
            }
            val originUri = request.origin
            val origin = originUri.toString().trimEnd('/')
            if (!isSecurePermissionOrigin(originUri)) {
                runCatching { request.deny() }
                return@runOnUiThread
            }

            val requested = request.resources.toSet()
            val supportedResources = buildList {
                if (PermissionRequest.RESOURCE_AUDIO_CAPTURE in requested) {
                    add(PermissionRequest.RESOURCE_AUDIO_CAPTURE)
                }
                if (PermissionRequest.RESOURCE_VIDEO_CAPTURE in requested) {
                    add(PermissionRequest.RESOURCE_VIDEO_CAPTURE)
                }
            }.toTypedArray()
            if (supportedResources.isEmpty()) {
                runCatching { request.deny() }
                return@runOnUiThread
            }

            pendingWebPermission?.let { previous -> runCatching { previous.request.deny() } }
            webPermissionDialog?.dismiss()
            val androidPermissions = buildList {
                if (PermissionRequest.RESOURCE_AUDIO_CAPTURE in supportedResources) {
                    add(Manifest.permission.RECORD_AUDIO)
                }
                if (PermissionRequest.RESOURCE_VIDEO_CAPTURE in supportedResources) {
                    add(Manifest.permission.CAMERA)
                }
            }.distinct().toTypedArray()
            val pending = PendingWebPermission(
                request = request,
                origin = origin,
                resources = supportedResources,
                androidPermissions = androidPermissions,
            )
            pendingWebPermission = pending

            val saved = if (incognito) emptySet() else {
                sitePermissionPrefs.getStringSet(originPermissionKey("media", origin), emptySet())
                    ?.toSet() ?: emptySet()
            }
            if (supportedResources.all { it in saved }) {
                continueWebPermission(pending)
                return@runOnUiThread
            }

            val resourceNames = supportedResources.mapNotNull { resource ->
                when (resource) {
                    PermissionRequest.RESOURCE_AUDIO_CAPTURE -> localizedBrowserText("microfone", "microphone")
                    PermissionRequest.RESOURCE_VIDEO_CAPTURE -> localizedBrowserText("câmara", "camera")
                    else -> null
                }
            }
            val description = resourceNames.joinToString(
                separator = localizedBrowserText(" e ", " and "),
            )
            webPermissionDialog = orbitDialogBuilder()
                .setTitle(hostOf(origin))
                .setMessage(
                    localizedBrowserText(
                        "Este site pediu acesso ao $description. Só será concedido depois da tua autorização e da permissão do Android.",
                        "This site requested access to your $description. Access is granted only after your approval and Android's permission.",
                    ),
                )
                .setNegativeButton(localizedBrowserText("Bloquear", "Block")) { _, _ ->
                    finishWebPermission(pending, false)
                }
                .setPositiveButton(localizedBrowserText("Permitir", "Allow")) { _, _ ->
                    continueWebPermission(pending)
                }
                .setOnCancelListener { finishWebPermission(pending, false) }
                .show()
        }
    }

    private fun continueWebPermission(pending: PendingWebPermission) {
        if (isFinishing || isDestroyed || pendingWebPermission?.request !== pending.request) {
            finishWebPermission(pending, false)
            return
        }
        val missing = pending.androidPermissions.filterNot(::androidPermissionGranted)
        if (missing.isNotEmpty()) {
            requestPermissions(missing.toTypedArray(), WEB_PERMISSION_REQUEST_CODE)
        } else {
            finishWebPermission(pending, true)
        }
    }

    private fun finishWebPermission(pending: PendingWebPermission, granted: Boolean) {
        if (pendingWebPermission?.request !== pending.request) return
        pendingWebPermission = null
        webPermissionDialog?.setOnDismissListener(null)
        webPermissionDialog?.dismiss()
        webPermissionDialog = null
        if (granted && !incognito) {
            val key = originPermissionKey("media", pending.origin)
            val updated = (sitePermissionPrefs.getStringSet(key, emptySet())?.toSet() ?: emptySet())
                .toMutableSet()
                .apply { addAll(pending.resources.asList()) }
            sitePermissionPrefs.edit().putStringSet(key, updated).apply()
        }
        runCatching {
            if (granted) pending.request.grant(pending.resources.copyOf()) else pending.request.deny()
        }
    }

    private fun handleGeolocationPermissionRequest(
        origin: String,
        callback: GeolocationPermissions.Callback,
    ) {
        runOnUiThread {
            if (isFinishing || isDestroyed || previewOnly) {
                callback.invoke(origin, false, false)
                return@runOnUiThread
            }
            val originUri = runCatching { Uri.parse(origin) }.getOrNull()
            if (originUri == null || !isSecurePermissionOrigin(originUri)) {
                callback.invoke(origin, false, false)
                return@runOnUiThread
            }

            pendingGeolocationPermission?.let { previous ->
                finishGeolocationPermission(previous, false, persistDecision = null)
            }
            geolocationPermissionDialog?.dismiss()
            val pending = PendingGeolocationPermission(origin.trimEnd('/'), callback)
            pendingGeolocationPermission = pending
            val stored = if (incognito) null else {
                sitePermissionPrefs.getString(originPermissionKey("location", pending.origin), null)
            }
            if (stored == "deny") {
                finishGeolocationPermission(pending, false, persistDecision = null)
                return@runOnUiThread
            }
            if (stored == "allow") {
                requestAndroidGeolocationPermission(pending)
            } else {
                // Show the browser's site-consent sheet before Android's own
                // runtime-permission dialog, matching camera/microphone flow.
                showGeolocationConsent(pending)
            }
        }
    }

    private fun hasLocationRuntimePermission(): Boolean =
        androidPermissionGranted(Manifest.permission.ACCESS_COARSE_LOCATION) ||
            androidPermissionGranted(Manifest.permission.ACCESS_FINE_LOCATION)

    private fun showGeolocationConsent(pending: PendingGeolocationPermission) {
        if (pendingGeolocationPermission?.callback !== pending.callback || isFinishing || isDestroyed) {
            finishGeolocationPermission(pending, false)
            return
        }
        geolocationPermissionDialog = orbitDialogBuilder()
            .setTitle(hostOf(pending.origin))
            .setMessage(
                localizedBrowserText(
                    "Este site pediu acesso à localização do dispositivo. A localização só será partilhada com este site.",
                    "This site requested your device location. Your location will only be shared with this site.",
                ),
            )
            .setNegativeButton(localizedBrowserText("Bloquear", "Block")) { _, _ ->
                finishGeolocationPermission(pending, false)
            }
            .setPositiveButton(localizedBrowserText("Permitir", "Allow")) { _, _ ->
                if (!incognito) {
                    sitePermissionPrefs.edit()
                        .putString(originPermissionKey("location", pending.origin), "allow")
                        .apply()
                }
                requestAndroidGeolocationPermission(pending)
            }
            .setOnCancelListener { finishGeolocationPermission(pending, false) }
            .show()
    }

    private fun requestAndroidGeolocationPermission(pending: PendingGeolocationPermission) {
        if (pendingGeolocationPermission?.callback !== pending.callback || isFinishing || isDestroyed) {
            finishGeolocationPermission(pending, false, persistDecision = null)
            return
        }
        if (hasLocationRuntimePermission()) {
            finishGeolocationPermission(pending, true, persistDecision = "allow")
            return
        }
        val missing = listOf(
            Manifest.permission.ACCESS_COARSE_LOCATION,
            Manifest.permission.ACCESS_FINE_LOCATION,
        ).filterNot(::androidPermissionGranted)
        requestPermissions(missing.toTypedArray(), GEOLOCATION_PERMISSION_REQUEST_CODE)
    }

    private fun finishGeolocationPermission(
        pending: PendingGeolocationPermission,
        granted: Boolean,
        persistDecision: String? = if (granted) "allow" else "deny",
    ) {
        if (pendingGeolocationPermission?.callback !== pending.callback) return
        pendingGeolocationPermission = null
        geolocationPermissionDialog?.setOnDismissListener(null)
        geolocationPermissionDialog?.dismiss()
        geolocationPermissionDialog = null
        if (!incognito && persistDecision != null) {
            sitePermissionPrefs.edit()
                .putString(originPermissionKey("location", pending.origin), persistDecision)
                .apply()
        }
        runCatching { pending.callback.invoke(pending.origin, granted, granted && !incognito) }
    }

    private fun showHttpAuthenticationPrompt(handler: HttpAuthHandler, host: String, realm: String?) {
        runOnUiThread {
            if (isFinishing || isDestroyed) {
                handler.cancel()
                return@runOnUiThread
            }
            val username = EditText(this).apply {
                hint = localizedBrowserText("Nome de utilizador", "Username")
                inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS
                setTextColor(primaryText)
                setHintTextColor(secondaryText)
            }
            val password = EditText(this).apply {
                hint = localizedBrowserText("Palavra-passe", "Password")
                inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD
                setTextColor(primaryText)
                setHintTextColor(secondaryText)
            }
            val fields = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                setPadding(dp(8), dp(4), dp(8), dp(4))
                addView(username, LinearLayout.LayoutParams(-1, dp(52)))
                addView(password, LinearLayout.LayoutParams(-1, dp(52)))
            }
            orbitDialogBuilder()
                .setTitle(host)
                .setMessage(realm?.takeIf { it.isNotBlank() } ?: localizedBrowserText(
                    "Esta página requer autenticação.", "This page requires authentication.",
                ))
                .setView(fields)
                .setNegativeButton(localizedBrowserText("Cancelar", "Cancel")) { _, _ -> handler.cancel() }
                .setPositiveButton(localizedBrowserText("Entrar", "Sign in")) { _, _ ->
                    handler.proceed(username.text?.toString().orEmpty(), password.text?.toString().orEmpty())
                }
                .setOnCancelListener { handler.cancel() }
                .show()
        }
    }

    @Deprecated("Android runtime permission callback")
    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        when (requestCode) {
            WEB_PERMISSION_REQUEST_CODE -> {
                val pending = pendingWebPermission ?: return
                val granted = pending.androidPermissions.all(::androidPermissionGranted)
                finishWebPermission(pending, granted)
                return
            }
            GEOLOCATION_PERMISSION_REQUEST_CODE -> {
                val pending = pendingGeolocationPermission ?: return
                if (hasLocationRuntimePermission()) {
                    finishGeolocationPermission(pending, true, persistDecision = "allow")
                } else {
                    // Site consent remains granted; Android's OS permission is
                    // independently denied and can be enabled later in Settings.
                    finishGeolocationPermission(pending, false, persistDecision = "allow")
                }
                return
            }
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    /**
     * On a deliberate pointer-down, ask the page whether the touched element
     * is an HTTPS anchor on a different origin. Only that specific origin is
     * warmed; ordinary scrolling remains unaffected and probes are throttled.
     */
    private fun preconnectLinkAtTouch(x: Float, y: Float) {
        if (!navigationAcceleratorEnabled || incognito || activeOfflineProjectId != null) return
        val now = SystemClock.elapsedRealtime()
        if (now - lastLinkProbeAtMs < 420L) return
        lastLinkProbeAtMs = now

        val density = resources.displayMetrics.density.coerceAtLeast(1f)
        val cssX = (x / density).roundToInt().coerceAtLeast(0)
        val cssY = (y / density).roundToInt().coerceAtLeast(0)
        val script = """(() => {
            try {
              const element = document.elementFromPoint($cssX, $cssY);
              const anchor = element && element.closest ? element.closest('a[href]') : null;
              if (!anchor) return '';
              const target = new URL(anchor.href, location.href);
              if (target.protocol !== 'https:' || target.origin === location.origin) return '';
              return target.origin;
            } catch (_) { return ''; }
          })()"""

        runCatching {
            webView.evaluateJavascript(script) { encoded ->
                val origin = runCatching { JSONArray("[$encoded]").optString(0, "") }
                    .getOrDefault("")
                if (origin.startsWith("https://", ignoreCase = true)) {
                    OrbitNavigationPreconnector.preconnect(origin, incognito)
                }
            }
        }
    }

    private fun actionButton(
        symbol: String,
        description: String,
        onClick: () -> Unit
    ): android.widget.FrameLayout {
        return android.widget.FrameLayout(this).apply {
            contentDescription = description
            isClickable = true
            isFocusable = true
            background = selectableBackground()
            addView(
                MaterialSymbolsRounded.textView(
                    this@OrbitBrowserActivity,
                    symbol,
                    toolbarText(),
                    24f,
                ),
                android.widget.FrameLayout.LayoutParams(dp(30), dp(30), Gravity.CENTER),
            )
            setOnClickListener { onClick() }
        }
    }

    private fun tabCountButton(count: Int, onClick: () -> Unit): android.widget.FrameLayout {
        return android.widget.FrameLayout(this).apply {
            contentDescription = "Separadores: $count"
            isClickable = true
            isFocusable = true
            background = selectableBackground()
            val icon = ImageView(this@OrbitBrowserActivity).apply {
                setImageDrawable(
                    MaterialSymbolsRounded.tabsCounterDrawable(
                        this@OrbitBrowserActivity,
                        count,
                        toolbarText(),
                        dp(27),
                    )
                )
            }
            addView(icon, android.widget.FrameLayout.LayoutParams(dp(27), dp(27), Gravity.CENTER))
            setOnClickListener { onClick() }
        }
    }

    private fun tintTabCountButton(color: Int) {
        if (!::tabsButton.isInitialized) return
        (tabsButton.getChildAt(0) as? ImageView)?.setImageDrawable(
            MaterialSymbolsRounded.tabsCounterDrawable(this, tabCount, color, dp(27))
        )
    }

    private fun tintNewTabButton(color: Int) {
        if (!::newTabButton.isInitialized) return
        val icon = (newTabButton as? ViewGroup)?.getChildAt(0) as? TextView ?: return
        icon.compoundDrawables.filterNotNull().forEach { drawable ->
            drawable.setColorFilter(color, PorterDuff.Mode.SRC_IN)
        }
    }

    private fun tintMenuOptionsButton(color: Int) {
        if (!::moreButton.isInitialized) return
        val icon = (moreButton as? ViewGroup)?.getChildAt(0) as? TextView ?: return
        icon.compoundDrawables.filterNotNull().forEach { drawable ->
            drawable.setColorFilter(color, PorterDuff.Mode.SRC_IN)
        }
    }

    /**
     * Shared native Paper-Sheet surface used by every OrbitBrowser modal.
     * Keeping the handle, top-corner shape, clipping and elevation here avoids
     * subtle visual differences between address, context, reader and preview sheets.
     */
    private fun createOrbitPaperSheet(
        surfaceColor: Int,
        horizontalPadding: Int,
        topPadding: Int,
        bottomPadding: Int,
        handleTopMargin: Int,
        handleBottomMargin: Int,
    ): LinearLayout {
        return LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(horizontalPadding, topPadding, horizontalPadding, bottomPadding)
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                val radius = dp(13).toFloat()
                setCornerRadii(floatArrayOf(radius, radius, radius, radius, 0f, 0f, 0f, 0f))
                setColor(surfaceColor)
            }
            elevation = dp(16).toFloat()
            clipToOutline = true
            val dragHandle = FrameLayout(this@OrbitBrowserActivity).apply {
                isClickable = true
                isFocusable = true
                contentDescription = localizedBrowserText("Desliza para fechar", "Swipe down to dismiss")
                addView(View(this@OrbitBrowserActivity).apply {
                    background = rounded(
                        if (dark) Color.rgb(112, 115, 120) else Color.rgb(186, 189, 194),
                        99,
                    )
                }, FrameLayout.LayoutParams(dp(36), dp(4), Gravity.CENTER))
            }
            addView(dragHandle, LinearLayout.LayoutParams(-1, dp(30)).apply {
                topMargin = handleTopMargin
                bottomMargin = handleBottomMargin
            })
        }
    }

    private fun attachPaperSheetDragToDismiss(dialog: Dialog, sheet: View) {
        val handle = (sheet as? ViewGroup)?.getChildAt(0) ?: return
        var startY = 0f
        var dragDistance = 0f
        handle.setOnTouchListener { view, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    startY = event.rawY
                    dragDistance = 0f
                    sheet.animate().cancel()
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    dragDistance = (event.rawY - startY).coerceAtLeast(0f)
                    sheet.translationY = dragDistance
                    true
                }
                MotionEvent.ACTION_UP -> {
                    view.performClick()
                    if (dragDistance > dp(84)) {
                        sheet.animate()
                            .translationY((resources.displayMetrics.heightPixels * .65f).coerceAtLeast(dp(220).toFloat()))
                            .alpha(.96f)
                            .setDuration(170)
                            .withEndAction { if (dialog.isShowing) dialog.dismiss() }
                            .start()
                    } else {
                        sheet.animate().translationY(0f).setDuration(190)
                            .setInterpolator(DecelerateInterpolator()).start()
                    }
                    true
                }
                MotionEvent.ACTION_CANCEL -> {
                    sheet.animate().translationY(0f).setDuration(170)
                        .setInterpolator(DecelerateInterpolator()).start()
                    true
                }
                else -> true
            }
        }
    }

    /**
     * Native dialog surface drawn with BrowseIt's own spacing, typography,
     * rounded fields and pill actions. It intentionally avoids MaterialAlertDialog.
     */
    private inner class OrbitDialogBuilder {
        private var dialogTitle: CharSequence? = null
        private var dialogMessage: CharSequence? = null
        private var customContent: View? = null
        private var positiveText: CharSequence? = null
        private var negativeText: CharSequence? = null
        private var positiveAction: ((DialogInterface, Int) -> Unit)? = null
        private var negativeAction: ((DialogInterface, Int) -> Unit)? = null
        private var cancelAction: (() -> Unit)? = null

        fun setTitle(value: CharSequence?): OrbitDialogBuilder = apply { dialogTitle = value }
        fun setTitle(value: Int): OrbitDialogBuilder = setTitle(getString(value))
        fun setMessage(value: CharSequence?): OrbitDialogBuilder = apply { dialogMessage = value }
        fun setMessage(value: Int): OrbitDialogBuilder = setMessage(getString(value))
        fun setView(value: View?): OrbitDialogBuilder = apply { customContent = value }
        fun setPositiveButton(
            text: CharSequence,
            action: ((DialogInterface, Int) -> Unit)?,
        ): OrbitDialogBuilder = apply { positiveText = text; positiveAction = action }
        fun setPositiveButton(
            text: Int,
            action: ((DialogInterface, Int) -> Unit)?,
        ): OrbitDialogBuilder = setPositiveButton(getString(text), action)
        fun setNegativeButton(
            text: CharSequence,
            action: ((DialogInterface, Int) -> Unit)?,
        ): OrbitDialogBuilder = apply { negativeText = text; negativeAction = action }
        fun setNegativeButton(
            text: Int,
            action: ((DialogInterface, Int) -> Unit)?,
        ): OrbitDialogBuilder = setNegativeButton(getString(text), action)
        fun setOnCancelListener(action: (() -> Unit)?): OrbitDialogBuilder = apply { cancelAction = action }

        fun create(): Dialog {
            val dialog = Dialog(this@OrbitBrowserActivity)
            val surface = browserModalSurface()
            val card = createOrbitPaperSheet(
                surfaceColor = surface,
                horizontalPadding = dp(22),
                topPadding = dp(20),
                bottomPadding = dp(18),
                handleTopMargin = 0,
                handleBottomMargin = dp(18),
            )

            dialogTitle?.takeIf { it.isNotBlank() }?.let { heading ->
                card.addView(TextView(this@OrbitBrowserActivity).apply {
                    text = heading
                    setTextColor(primaryText)
                    textSize = 18f
                    typeface = android.graphics.Typeface.create("sans-serif-medium", android.graphics.Typeface.NORMAL)
                    includeFontPadding = false
                    maxLines = 2
                }, LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(10) })
            }
            dialogMessage?.takeIf { it.isNotBlank() }?.let { message ->
                card.addView(TextView(this@OrbitBrowserActivity).apply {
                    text = message
                    setTextColor(secondaryText)
                    textSize = 14f
                    includeFontPadding = false
                    setLineSpacing(dp(3).toFloat(), 1f)
                }, LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(12) })
            }
            customContent?.let { view ->
                (view.parent as? ViewGroup)?.removeView(view)
                if (view is ScrollView) {
                    view.isFillViewport = false
                    view.overScrollMode = View.OVER_SCROLL_NEVER
                    view.layoutParams = LinearLayout.LayoutParams(
                        -1,
                        (resources.displayMetrics.heightPixels * .62f).toInt().coerceAtMost(dp(540)),
                    )
                }
                card.addView(view, LinearLayout.LayoutParams(-1, if (view is ScrollView) view.layoutParams.height else -2).apply {
                    topMargin = if (dialogTitle == null && dialogMessage == null) 0 else dp(2)
                    bottomMargin = dp(14)
                })
            }

            if (positiveText != null || negativeText != null) {
                val actions = LinearLayout(this@OrbitBrowserActivity).apply {
                    orientation = LinearLayout.HORIZONTAL
                    gravity = Gravity.END or Gravity.CENTER_VERTICAL
                }
                fun addAction(text: CharSequence, primary: Boolean, which: Int, callback: ((DialogInterface, Int) -> Unit)?) {
                    val button = TextView(this@OrbitBrowserActivity).apply {
                        this.text = text
                        textSize = 14f
                        typeface = android.graphics.Typeface.create("sans-serif-medium", android.graphics.Typeface.NORMAL)
                        gravity = Gravity.CENTER
                        includeFontPadding = false
                        minWidth = dp(76)
                        setPadding(dp(16), 0, dp(16), 0)
                        setTextColor(if (primary) Color.WHITE else primaryText)
                        background = rounded(if (primary) accent else toolbarPillColor(), 99)
                        isClickable = true
                        isFocusable = true
                        setOnClickListener {
                            dialog.dismiss()
                            callback?.invoke(dialog, which)
                        }
                    }
                    actions.addView(button, LinearLayout.LayoutParams(-2, dp(42)).apply {
                        marginStart = dp(8)
                    })
                }
                negativeText?.let { addAction(it, false, android.app.AlertDialog.BUTTON_NEGATIVE, negativeAction) }
                positiveText?.let { addAction(it, true, android.app.AlertDialog.BUTTON_POSITIVE, positiveAction) }
                card.addView(actions, LinearLayout.LayoutParams(-1, dp(42)).apply { topMargin = dp(4) })
            }

            dialog.setContentView(card)
            attachPaperSheetDragToDismiss(dialog, card)
            dialog.setCanceledOnTouchOutside(true)
            dialog.setOnCancelListener { cancelAction?.invoke() }
            dialog.window?.apply {
                setBackgroundDrawable(ColorDrawable(Color.TRANSPARENT))
                addFlags(WindowManager.LayoutParams.FLAG_DIM_BEHIND)
                val attrs = attributes
                attrs.dimAmount = .34f
                attributes = attrs
                setLayout(
                    resources.displayMetrics.widthPixels.coerceAtMost(dp(560)),
                    WindowManager.LayoutParams.WRAP_CONTENT,
                )
                setGravity(Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL)
                attributes = attributes.apply { y = 0 }
                setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
                setWindowAnimations(R.style.LooplyPaperSheetWindowAnimation)
            }
            return dialog
        }

        fun show(): Dialog = create().also { dialog ->
            dialog.show()
            // Android may recalculate decor/window size when the dialog is attached.
            // Re-apply the shared Paper-Sheet geometry after show() so the sheet
            // stays bottom-anchored and full-width on every display density.
            dialog.window?.apply {
                setBackgroundDrawable(ColorDrawable(Color.TRANSPARENT))
                setLayout(
                    resources.displayMetrics.widthPixels.coerceAtMost(dp(560)),
                    WindowManager.LayoutParams.WRAP_CONTENT,
                )
                setGravity(Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL)
                attributes = attributes.apply { y = 0 }
                setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
            }
            applyModalNavigationBar(dialog, browserModalSurface())
            applyLooplyDialogDim(dialog)
        }
    }

    private fun browserModalSurface(): Int = when {
        !dark -> Color.WHITE
        pureBlack -> Color.rgb(18, 18, 18)
        else -> Color.rgb(28, 29, 30)
    }

    /** Keep Android's gesture/three-button navigation area visually joined to the active modal. */
    private fun applyModalNavigationBar(dialog: Dialog, surfaceColor: Int) {
        val dialogWindow = dialog.window ?: return
        dialogWindow.addFlags(WindowManager.LayoutParams.FLAG_DRAWS_SYSTEM_BAR_BACKGROUNDS)
        dialogWindow.navigationBarColor = surfaceColor
        if (Build.VERSION.SDK_INT >= 28) dialogWindow.navigationBarDividerColor = surfaceColor
        if (Build.VERSION.SDK_INT >= 29) dialogWindow.isNavigationBarContrastEnforced = false
        WindowInsetsControllerCompat(dialogWindow, dialogWindow.decorView)
            .isAppearanceLightNavigationBars = isLight(surfaceColor)
    }

    private fun orbitDialogBuilder(): OrbitDialogBuilder = OrbitDialogBuilder()

    private fun showOrbitBottomSheet(content: View): Dialog {
        val dialog = Dialog(this)
        val sheet = createOrbitPaperSheet(
            surfaceColor = pageBg,
            horizontalPadding = 0,
            topPadding = dp(12),
            bottomPadding = dp(12),
            handleTopMargin = 0,
            handleBottomMargin = dp(16),
        )
        (content.parent as? ViewGroup)?.removeView(content)
        if (content is LinearLayout) content.background = null
        sheet.addView(content, LinearLayout.LayoutParams(-1, -2))
        dialog.setContentView(sheet)
        attachPaperSheetDragToDismiss(dialog, sheet)
        dialog.setCanceledOnTouchOutside(true)
        dialog.window?.apply {
            setBackgroundDrawable(ColorDrawable(Color.TRANSPARENT))
            addFlags(WindowManager.LayoutParams.FLAG_DIM_BEHIND)
            val attrs = attributes
            attrs.dimAmount = .38f
            attributes = attrs
            setLayout(
                resources.displayMetrics.widthPixels.coerceAtMost(dp(560)),
                WindowManager.LayoutParams.WRAP_CONTENT,
            )
            setGravity(Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL)
            attributes = attributes.apply { y = 0 }
            setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
            setWindowAnimations(R.style.LooplyPaperSheetWindowAnimation)
        }
        dialog.show()
        dialog.window?.setLayout(
            resources.displayMetrics.widthPixels.coerceAtMost(dp(560)),
            WindowManager.LayoutParams.WRAP_CONTENT,
        )
        dialog.window?.apply {
            setBackgroundDrawable(ColorDrawable(Color.TRANSPARENT))
            setGravity(Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL)
            attributes = attributes.apply { y = 0 }
            setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
        }
        applyModalNavigationBar(dialog, pageBg)
        return dialog
    }

    private fun applyLooplyDialogDim(dialog: android.app.Dialog) {
        dialog.window?.let { dialogWindow ->
            dialogWindow.addFlags(WindowManager.LayoutParams.FLAG_DIM_BEHIND)
            val attributes = dialogWindow.attributes
            attributes.dimAmount = .34f
            dialogWindow.attributes = attributes
        }
    }

    private fun showAddressDialog() {
        val input = EditText(this).apply {
            setSingleLine(true)
            textSize = 15f
            setTextColor(primaryText)
            setHintTextColor(secondaryText)
            hint = menuText("searchHint", "Search or enter a URL")
            setText(currentUrl)
            setSelection(text.length)
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_URI
            imeOptions = EditorInfo.IME_ACTION_GO
            setPadding(dp(14), dp(12), dp(14), dp(12))
            background = rounded(toolbarPillColor(), 12)
        }
        val dialog = orbitDialogBuilder()
            .setTitle(menuText("searchHint", "Search or open address"))
            .setView(input)
            .setNegativeButton(menuText("cancel", "Cancel"), null)
            .setPositiveButton(menuText("newTabLabel", "Open")) { _, _ ->
                loadAddress(input.text?.toString().orEmpty())
            }
            .create()
        input.setOnEditorActionListener { _, actionId, event ->
            val enter = event?.keyCode == KeyEvent.KEYCODE_ENTER && event.action == KeyEvent.ACTION_UP
            if (actionId == EditorInfo.IME_ACTION_GO || enter) {
                dialog.dismiss()
                loadAddress(input.text?.toString().orEmpty())
                true
            } else false
        }
        dialog.setOnShowListener {
            input.requestFocus()
            input.post {
                (getSystemService(INPUT_METHOD_SERVICE) as InputMethodManager)
                    .showSoftInput(input, InputMethodManager.SHOW_IMPLICIT)
            }
        }
        dialog.show()
        applyModalNavigationBar(dialog, browserModalSurface())
        applyLooplyDialogDim(dialog)
    }

    private fun loadAddress(raw: String) {
        activeOfflineProjectId = null
        val value = raw.trim()
        if (value.isEmpty()) return

        val target = when {
            value.startsWith("https://", true) ||
                value.startsWith("http://", true) -> value

            value.contains(" ") || !value.contains(".") ->
                "https://www.google.com/search?q=" + Uri.encode(value)

            else -> "https://$value"
        }

        val uri = Uri.parse(target)

        if (uri.scheme !in listOf("http", "https") || uri.host.isNullOrBlank()) {
            showBrowserSnackbar(menuText("validAddress", "Enter a valid HTTP or HTTPS address."))
            return
        }

        applyPageModeForUrl(webView, uri.toString())
        webView.loadUrl(uri.toString())
    }

    private fun showBrowserSnackbar(message: String, long: Boolean = false) {
        if (!::root.isInitialized || isFinishing || message.isBlank()) return
        val backgroundColor = when {
            !dark -> Color.rgb(241, 243, 244)
            pureBlack -> Color.rgb(41, 41, 41)
            else -> Color.rgb(58, 60, 64)
        }
        val foregroundColor = if (dark) Color.WHITE else Color.rgb(32, 33, 36)
        val snackbar = Snackbar.make(
            root,
            message,
            if (long) Snackbar.LENGTH_LONG else Snackbar.LENGTH_SHORT,
        )
        snackbar.setTextColor(foregroundColor)
        snackbar.setBackgroundTint(backgroundColor)
        snackbar.setAnimationMode(Snackbar.ANIMATION_MODE_SLIDE)
        snackbar.view.apply {
            background = rounded(backgroundColor, 11)
            elevation = dp(6).toFloat()
            clipToOutline = true
        }
        snackbar.show()
    }

    private fun menuText(key: String, fallback: String): String {
        return menuLabels.optString(key).takeIf { it.isNotBlank() } ?: fallback
    }

    private fun continueInFullBrowseIt() {
        val openMain = Intent(this, MainActivity::class.java).apply {
            action = Intent.ACTION_MAIN
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            putExtra(MainActivity.EXTRA_CONTINUE_EXTERNAL_URL, currentUrl)
        }
        startActivity(openMain)
        finish()
        overridePendingTransition(0, 0)
    }

    private fun showBrowserPopupMenu(anchor: View) {
        if (previewOnly || isFinishing || !anchor.isAttachedToWindow) return
        popupWindowRef?.dismiss()

        val screenWidth = resources.displayMetrics.widthPixels
        val screenHeight = resources.displayMetrics.heightPixels
        // A small increase gives the four compact quick actions enough room
        // without making the browser menu visually oversized.
        val popupWidth = minOf(dp(196), screenWidth - dp(32)).coerceAtLeast(dp(166))
        val maxPopupHeight = (screenHeight * .76f).toInt().coerceAtLeast(dp(220))
        val surface = when {
            !dark -> Color.WHITE
            pureBlack -> Color.rgb(18, 18, 18)
            else -> Color.rgb(28, 29, 30)
        }
        val dividerColor = when {
            !dark -> Color.rgb(232, 234, 237)
            pureBlack -> Color.rgb(54, 54, 54)
            else -> Color.rgb(52, 53, 54)
        }

        val content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(0, 0, 0, 0)
            background = rounded(surface, 12)
            clipToOutline = true
            clipChildren = true
        }

        val animatedQuickActions = mutableListOf<View>()
        if (!isExternalEntry) {
            val quickActionsRow = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                clipChildren = false
                clipToPadding = false
            }
            val quickActionsScroll = HorizontalScrollView(this).apply {
                isHorizontalScrollBarEnabled = false
                overScrollMode = View.OVER_SCROLL_NEVER
                isFillViewport = false
                clipToPadding = false
                setPadding(dp(12), dp(7), dp(12), dp(7))
                addView(quickActionsRow, ViewGroup.LayoutParams(-2, -1))
            }

            fun quickAction(
                iconName: String,
                description: String,
                enabled: Boolean = true,
                action: () -> Unit,
            ) {
                val rippleColor = if (dark) Color.argb(42, 255, 255, 255) else Color.argb(28, 0, 0, 0)
                val button = FrameLayout(this).apply {
                    contentDescription = description
                    isFocusable = true
                    isClickable = true
                    isEnabled = enabled
                    alpha = if (enabled) 1f else .34f
                    background = android.graphics.drawable.RippleDrawable(
                        android.content.res.ColorStateList.valueOf(rippleColor),
                        null,
                        rounded(Color.WHITE, 99),
                    )
                    addView(
                        ImageView(this@OrbitBrowserActivity).apply {
                            scaleType = ImageView.ScaleType.CENTER_INSIDE
                            setImageDrawable(
                                MaterialSymbolsRounded.svgDrawable(
                                    this@OrbitBrowserActivity,
                                    iconName,
                                    primaryText,
                                    dp(25),
                                ),
                            )
                            contentDescription = null
                            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
                        },
                        FrameLayout.LayoutParams(dp(25), dp(25), Gravity.CENTER),
                    )
                    setOnClickListener {
                        if (!enabled) return@setOnClickListener
                        popupWindowRef?.dismiss()
                        action()
                    }
                }
                button.alpha = 0f
                button.scaleX = .94f
                button.scaleY = .94f
                button.translationX = -dp(7).toFloat()
                animatedQuickActions += button
                quickActionsRow.addView(
                    button,
                    LinearLayout.LayoutParams(dp(36), dp(36)).apply {
                        marginEnd = dp(5)
                    },
                )
            }

            // Quick navigation is kept in a dedicated horizontally scrollable
            // icon strip. No text labels are rendered beneath these circular actions.
            quickAction(
                "arrow_back",
                menuText("back", "Back"),
                enabled = showingInternalErrorPage || webView.canGoBack(),
            ) {
                if (showingInternalErrorPage) returnFromInternalErrorPage()
                else if (webView.canGoBack()) webView.goBack()
            }
            quickAction("arrow_forward", menuText("forward", "Forward"), webView.canGoForward()) {
                if (webView.canGoForward()) webView.goForward()
            }
            quickAction(
                "download",
                menuText("downloads", "Downloads"),
                enabled = !incognito && !isExternalEntry,
            ) { finishToFlutter("downloads") }
            quickAction(
                "history",
                menuText("history", "History"),
                enabled = !incognito && !isExternalEntry,
            ) { finishToFlutter("history") }

            content.addView(quickActionsScroll, LinearLayout.LayoutParams(-1, dp(48)))
            content.addView(
                View(this).apply { setBackgroundColor(dividerColor) },
                LinearLayout.LayoutParams(-1, dp(1)).apply {
                    marginStart = dp(12)
                    marginEnd = dp(12)
                },
            )

        }

        val menuScroll = ScrollView(this).apply {
            isFillViewport = false
            overScrollMode = View.OVER_SCROLL_NEVER
            clipToPadding = false
            setPadding(0, 0, 0, 0)
        }
        val menuItems = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }
        val animatedMenuRows = mutableListOf<View>()
        menuScroll.addView(menuItems, android.widget.FrameLayout.LayoutParams(-1, -2))

        // Keep the established compact rows and their Solar icons.
        fun menuRow(iconName: String, label: String, action: () -> Unit) {
            val row = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                setPadding(dp(16), 0, dp(16), 0)
                background = selectableBackground()
                isClickable = true
                isFocusable = true
                contentDescription = label
                addView(
                    ImageView(this@OrbitBrowserActivity).apply {
                        setImageDrawable(
                            MaterialSymbolsRounded.svgDrawable(
                                this@OrbitBrowserActivity,
                                iconName,
                                secondaryText,
                                dp(20),
                            ),
                        )
                        scaleType = ImageView.ScaleType.FIT_CENTER
                        contentDescription = null
                        importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
                    },
                    LinearLayout.LayoutParams(dp(20), dp(20)).apply {
                        marginEnd = dp(12)
                    },
                )
                addView(
                    TextView(this@OrbitBrowserActivity).apply {
                        text = label
                        setTextColor(primaryText)
                        textSize = 15f
                        maxLines = 1
                        ellipsize = android.text.TextUtils.TruncateAt.END
                        gravity = Gravity.CENTER_VERTICAL
                        includeFontPadding = false
                    },
                    LinearLayout.LayoutParams(0, -1, 1f),
                )
                setOnClickListener {
                    popupWindowRef?.dismiss()
                    action()
                }
            }
            row.alpha = 0f
            row.translationY = -dp(8).toFloat()
            animatedMenuRows += row
            menuItems.addView(row, LinearLayout.LayoutParams(-1, dp(44)))
        }

        fun menuDivider() {
            menuItems.addView(
                View(this).apply { setBackgroundColor(dividerColor) },
                LinearLayout.LayoutParams(-1, dp(1)).apply {
                    marginStart = dp(12)
                    marginEnd = dp(12)
                },
            )
        }

        if (isExternalEntry) {
            menuRow("open_in_new", localizedBrowserText("Continuar no BrowseIt", "Continue in BrowseIt")) {
                continueInFullBrowseIt()
            }
            menuRow("close", localizedBrowserText("Fechar WebView", "Close WebView")) {
                finish()
                overridePendingTransition(0, 0)
            }
            menuRow("zoom_in", menuText("pageZoom", "Page zoom")) {
                showScaleCard(pageScale = true)
            }
            menuRow("description", localizedBrowserText("Modo de leitura", "Reader mode")) {
                showReaderMode()
            }
        } else {
            menuRow("add", menuText("newTab", "New tab")) { finishToFlutter("newTab") }
            menuRow("tabs", menuText("tabs", "Manage tabs")) { finishToFlutter("tabs") }
            if (!incognito) {
                menuRow("bookmarks", menuText("bookmarks", "Bookmarks")) { finishToFlutter("bookmarks") }
                menuDivider()
            }
            if (!incognito) menuRow("extension", localizedBrowserText("Extensões", "Extensions")) { finishToFlutter("extensions") }
            menuRow("find", menuText("find", "Find in page")) { openFindBar() }
            menuRow(
                "desktop_windows",
                menuText(if (desktopMode) "desktopOff" else "desktop", if (desktopMode) "Turn off desktop site" else "Desktop site"),
            ) { toggleDesktopMode() }
            menuRow("translate", menuText("translate", "Translate")) { translatePage() }
            menuDivider()
            menuRow("text_fields", menuText("fontSize", "Font size")) { showScaleCard(pageScale = false) }
            menuRow("zoom_in", menuText("pageZoom", "Page zoom")) { showScaleCard(pageScale = true) }
            menuRow("print", menuText("print", "Print page")) { printPage() }
            menuRow("share", menuText("share", "Share page")) { shareAddress() }
            menuRow("link", localizedBrowserText("Copiar ligação limpa", "Copy clean link")) {
                copyCleanCurrentUrl()
            }
            menuRow("content_copy", localizedBrowserText("Copiar título e endereço", "Copy title and address")) {
                copyText("$currentTitle\n$currentUrl")
            }
            menuDivider()
            menuRow("description", localizedBrowserText("Modo de leitura", "Reader mode")) { showReaderMode() }
            menuRow("refresh", localizedBrowserText("Recarregar sem cache", "Hard reload")) {
                webView.clearCache(false)
                reloadCurrentPage()
            }
            menuRow("archive", localizedBrowserText("Abrir projeto offline (ZIP)", "Open offline project (ZIP)")) { openOfflineProjectPicker() }
            menuRow("archive", localizedBrowserText("Guardar página offline", "Save page offline")) { savePageOffline() }
            menuRow(
                "image",
                if (webView.settings.loadsImagesAutomatically)
                    localizedBrowserText("Desativar imagens", "Disable images")
                else localizedBrowserText("Ativar imagens", "Enable images"),
            ) { togglePageImages() }
            menuRow(
                "code",
                if (webView.settings.javaScriptEnabled)
                    localizedBrowserText("Desativar JavaScript", "Disable JavaScript")
                else localizedBrowserText("Ativar JavaScript", "Enable JavaScript"),
            ) { togglePageJavaScript() }
            menuRow("code", localizedBrowserText("Ver código-fonte", "View page source")) { showPageSource() }
            menuRow("settings", menuText("settings", "Browser settings")) { finishToFlutter("settings") }
        }

        // The complete popup grows by only 12 dp; the added shortcut strip
        // takes space from the scrollable options rather than stretching the menu.
        val desiredPopupHeight = if (isExternalEntry) dp(176) else dp(582)
        val minimumPopupHeight = if (isExternalEntry) dp(176) else dp(200)
        val popupHeight = minOf(desiredPopupHeight, maxPopupHeight).coerceAtLeast(minimumPopupHeight)
        val quickSectionAndDivider = if (isExternalEntry) 0 else dp(49)
        val optionsHeight = (popupHeight - quickSectionAndDivider).coerceAtLeast(dp(140))
        content.addView(menuScroll, LinearLayout.LayoutParams(-1, optionsHeight))

        val popup = PopupWindow(content, popupWidth, popupHeight, true).apply {
            setBackgroundDrawable(rounded(surface, 12))
            setElevation(dp(24).toFloat())
            // Per-item cascades below own the entrance animation. A second
            // PopupWindow animation would make the rows appear to move twice.
            setAnimationStyle(0)
            isOutsideTouchable = true
            isClippingEnabled = true
            inputMethodMode = PopupWindow.INPUT_METHOD_NOT_NEEDED
        }
        popupWindowRef = popup
        popup.setOnDismissListener {
            if (popupWindowRef === popup) popupWindowRef = null
        }

        // Attach first, then start the cascades after Android has laid out the
        // PopupWindow. The top strip enters left-to-right; options enter from
        // the first row to the last, with a short stagger and one smooth curve.
        popup.showAsDropDown(anchor, 0, -anchor.height, Gravity.END)
        content.post {
            animatedQuickActions.forEachIndexed { index, button ->
                button.animate()
                    .alpha(if (button.isEnabled) 1f else .34f)
                    .scaleX(1f)
                    .scaleY(1f)
                    .translationX(0f)
                    .setStartDelay(index * 25L)
                    .setDuration(185L)
                    .setInterpolator(android.view.animation.DecelerateInterpolator(2.2f))
                    .start()
            }
            animatedMenuRows.forEachIndexed { index, row ->
                row.animate()
                    .alpha(1f)
                    .translationY(0f)
                    .setStartDelay(index * 17L)
                    .setDuration(190L)
                    .setInterpolator(android.view.animation.DecelerateInterpolator(2.2f))
                    .start()
            }
        }
    }

    private var popupWindowRef: PopupWindow? = null

    private fun addSheetItem(
        parent: LinearLayout,
        icon: String,
        label: String,
        action: () -> Unit
    ) {
        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(12), 0, dp(12), 0)
            background = selectableBackground()
            isClickable = true
            isFocusable = true
            minimumHeight = dp(56)
            setOnClickListener { action() }
        }

        val iconCell = android.widget.FrameLayout(this).apply {
            addView(
                MaterialSymbolsRounded.textView(
                    this@OrbitBrowserActivity,
                    icon,
                    secondaryText,
                    24f,
                ),
                android.widget.FrameLayout.LayoutParams(dp(24), dp(24), Gravity.CENTER)
            )
        }
        row.addView(iconCell, LinearLayout.LayoutParams(dp(44), dp(56)))

        row.addView(
            TextView(this).apply {
                text = label
                textSize = 14f
                setTextColor(primaryText)
                gravity = Gravity.CENTER_VERTICAL
                includeFontPadding = false
                maxLines = 2
            },
            LinearLayout.LayoutParams(0, dp(56), 1f).apply {
                marginStart = dp(4)
            }
        )

        parent.addView(row, LinearLayout.LayoutParams(-1, dp(56)))
    }

    private fun inspectElementAtTouch(fallback: WebView.HitTestResult) {
        val density = resources.displayMetrics.density.coerceAtLeast(1f)
        val x = (lastTouchX / density).roundToInt().coerceAtLeast(0)
        val y = (lastTouchY / density).roundToInt().coerceAtLeast(0)
        val script = """
            (function(){
              try {
                let e = document.elementFromPoint($x, $y);
                if (!e) return null;
                const closest = (n, q) => n && n.closest ? n.closest(q) : null;
                const a = closest(e, 'a[href]');
                const img = closest(e, 'img');
                const video = closest(e, 'video') || (e.tagName === 'SOURCE' && closest(e, 'video'));
                const audio = closest(e, 'audio') || (e.tagName === 'SOURCE' && closest(e, 'audio'));
                const source = e.tagName === 'SOURCE' ? e : null;
                const mediaUrl = video ? (video.currentSrc || video.src || (video.querySelector('source') || {}).src || '')
                  : audio ? (audio.currentSrc || audio.src || (audio.querySelector('source') || {}).src || '')
                  : img ? (img.currentSrc || img.src || img.getAttribute('src') || '')
                  : source ? (source.src || '') : '';
                const kind = video ? 'video' : audio ? 'audio' : img ? 'image' : a ? 'link' : 'other';
                const thumbnail = video ? (video.poster || '') : img ? (img.currentSrc || img.src || '') : '';
                return JSON.stringify({
                  kind: kind,
                  link: a ? (a.href || '') : '',
                  media: mediaUrl,
                  thumbnail: thumbnail,
                  page: location.href,
                  title: document.title || '',
                  description: img ? (img.alt || '') : (e.getAttribute('aria-label') || e.textContent || '')
                });
              } catch (_) { return null; }
            })();
        """.trimIndent()
        webView.evaluateJavascript(script) { raw ->
            val encoded = runCatching {
                val parsed = org.json.JSONTokener(raw ?: "null").nextValue()
                parsed as? String
            }.getOrNull()
            val payload = encoded?.let { runCatching { JSONObject(it) }.getOrNull() }
            if (payload == null) {
                val legacy = fallback.extra?.takeIf { it.isNotBlank() }
                if (legacy != null) {
                    val kind = when (fallback.type) {
                        WebView.HitTestResult.IMAGE_TYPE,
                        WebView.HitTestResult.SRC_IMAGE_ANCHOR_TYPE -> "image"
                        WebView.HitTestResult.ANCHOR_TYPE,
                        WebView.HitTestResult.SRC_ANCHOR_TYPE -> "link"
                        else -> "other"
                    }
                    showElementSheet(BrowserElementHit(kind, linkUrl = if (kind == "link") legacy else "", mediaUrl = if (kind == "image") legacy else "", pageUrl = currentUrl))
                }
                return@evaluateJavascript
            }
            val hit = BrowserElementHit(
                kind = payload.optString("kind", "other"),
                linkUrl = payload.optString("link"),
                mediaUrl = payload.optString("media"),
                pageUrl = payload.optString("page", currentUrl),
                title = payload.optString("title"),
                description = payload.optString("description"),
                thumbnailUrl = payload.optString("thumbnail"),
            )
            if (hit.kind != "other" || hit.linkUrl.isNotBlank() || hit.mediaUrl.isNotBlank()) {
                showElementSheet(hit)
            } else {
                val legacy = fallback.extra?.takeIf { it.isNotBlank() }
                if (!legacy.isNullOrBlank()) showElementSheet(
                    BrowserElementHit("other", pageUrl = currentUrl, description = legacy)
                )
            }
        }
    }

    private fun showElementSheet(hit: BrowserElementHit) {
        val isImage = hit.kind == "image"
        val isVideo = hit.kind == "video"
        val isAudio = hit.kind == "audio"
        val isLink = hit.kind == "link" || hit.linkUrl.isNotBlank()
        val primaryTarget = when {
            isImage || isVideo || isAudio -> hit.mediaUrl
            hit.linkUrl.isNotBlank() -> hit.linkUrl
            else -> hit.pageUrl
        }.ifBlank { hit.pageUrl }
        if (!isSafeWebUrl(primaryTarget)) return

        val dialog = Dialog(this)
        val surface = if (!dark) Color.WHITE else if (pureBlack) Color.rgb(18, 18, 18) else Color.rgb(28, 29, 30)
        val divider = if (!dark) Color.rgb(232, 234, 237) else Color.rgb(52, 53, 54)
        val card = createOrbitPaperSheet(
            surfaceColor = surface,
            horizontalPadding = 0,
            topPadding = 0,
            bottomPadding = 0,
            handleTopMargin = dp(12),
            handleBottomMargin = dp(6),
        )

        val header = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(18), dp(16), dp(18), dp(16))
        }
        val thumb = ImageView(this).apply {
            scaleType = if (isImage || isVideo) ImageView.ScaleType.CENTER_CROP else ImageView.ScaleType.CENTER_INSIDE
            background = rounded(if (dark) Color.rgb(38, 39, 40) else Color.rgb(240, 241, 243), if (isImage || isVideo) 3 else 999)
            clipToOutline = true
        }
        val thumbnailUrl = when {
            hit.thumbnailUrl.isNotBlank() -> hit.thumbnailUrl
            isImage -> hit.mediaUrl
            isLink -> runCatching {
                val host = Uri.parse(primaryTarget).host.orEmpty()
                if (host.isBlank()) "" else "https://www.google.com/s2/favicons?domain=${Uri.encode(host)}&sz=128"
            }.getOrDefault("")
            else -> ""
        }
        if (isImage || isVideo) {
            header.addView(thumb, LinearLayout.LayoutParams(dp(100), dp(68)))
        } else {
            val hostInitial = Uri.parse(primaryTarget).host.orEmpty().removePrefix("www.").firstOrNull()?.uppercaseChar()?.toString() ?: "•"
            val fallback = TextView(this).apply {
                text = hostInitial
                textSize = 21f
                gravity = Gravity.CENTER
                setTextColor(if (dark) Color.rgb(245, 245, 245) else Color.rgb(32, 33, 36))
                background = rounded(if (dark) Color.rgb(52, 53, 54) else Color.rgb(240, 241, 243), 999)
            }
            val thumbFrame = android.widget.FrameLayout(this).apply {
                addView(fallback, android.widget.FrameLayout.LayoutParams(dp(54), dp(54), Gravity.CENTER))
                addView(thumb, android.widget.FrameLayout.LayoutParams(dp(54), dp(54), Gravity.CENTER))
                thumb.alpha = 0f
            }
            header.addView(thumbFrame, LinearLayout.LayoutParams(dp(58), dp(58)))
        }

        val headerText = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(16), 0, 0, 0)
        }
        val host = Uri.parse(primaryTarget).host.orEmpty().removePrefix("www.")
        val heading = when {
            hit.description.isNotBlank() -> hit.description.replace(Regex("\\s+"), " ").trim()
            hit.title.isNotBlank() && !isImage && !isVideo -> hit.title
            isImage -> localizedBrowserText("Imagem selecionada", "Selected image")
            isVideo -> localizedBrowserText("Vídeo selecionado", "Selected video")
            isAudio -> localizedBrowserText("Áudio selecionado", "Selected audio")
            else -> host.ifBlank { localizedBrowserText("Ligação", "Link") }
        }
        headerText.addView(TextView(this).apply {
            text = heading
            textSize = 15.5f
            setTextColor(primaryText)
            typeface = android.graphics.Typeface.create("sans-serif-medium", android.graphics.Typeface.NORMAL)
            maxLines = 2
            ellipsize = android.text.TextUtils.TruncateAt.END
        }, LinearLayout.LayoutParams(-1, -2))
        headerText.addView(TextView(this).apply {
            text = primaryTarget
            textSize = 12.5f
            setTextColor(secondaryText)
            maxLines = 2
            ellipsize = android.text.TextUtils.TruncateAt.MIDDLE
            setPadding(0, dp(5), 0, 0)
        }, LinearLayout.LayoutParams(-1, -2))
        header.addView(headerText, LinearLayout.LayoutParams(0, -2, 1f))
        card.addView(header, LinearLayout.LayoutParams(-1, -2))
        card.addView(View(this).apply { setBackgroundColor(divider) }, LinearLayout.LayoutParams(-1, dp(1)))

        val actionScroll = ScrollView(this).apply {
            isFillViewport = false
            overScrollMode = View.OVER_SCROLL_NEVER
            isVerticalScrollBarEnabled = false
        }
        val actions = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(0, dp(8), 0, dp(8))
        }
        fun action(label: String, callback: () -> Unit) {
            val row = TextView(this).apply {
                text = label
                textSize = 16f
                setTextColor(primaryText)
                gravity = Gravity.CENTER_VERTICAL
                includeFontPadding = false
                maxLines = 2
                setPadding(dp(22), dp(8), dp(18), dp(8))
                minHeight = dp(56)
                background = selectableBackground()
                isClickable = true
                isFocusable = true
                setOnClickListener {
                    dialog.dismiss()
                    callback()
                }
            }
            actions.addView(row, LinearLayout.LayoutParams(-1, -2))
        }

        if (isImage) {
            action(localizedBrowserText("Abrir imagem num novo separador", "Open image in new tab")) {
                finishToFlutter("newTab", hit.mediaUrl)
            }
            action(localizedBrowserText("Pré-visualizar imagem", "Preview image")) {
                showMediaPreviewDialog(hit.mediaUrl, "image")
            }
            action(localizedBrowserText("Copiar imagem", "Copy image")) { copyText(hit.mediaUrl) }
            action(localizedBrowserText("Transferir imagem", "Download image")) {
                startDownload(hit.mediaUrl, null, null, "image/*")
            }
            action(localizedBrowserText("Pesquisar a imagem no Google", "Search image with Google")) {
                finishToFlutter("newTab", "https://lens.google.com/uploadbyurl?url=${Uri.encode(hit.mediaUrl)}")
            }
            action(localizedBrowserText("Partilhar imagem", "Share image")) { shareRemoteImage(hit.mediaUrl) }
        } else if (isVideo || isAudio) {
            val mediaLabel = if (isVideo) "vídeo" else "áudio"
            val mediaLabelEn = if (isVideo) "video" else "audio"
            action(localizedBrowserText("Abrir $mediaLabel num novo separador", "Open $mediaLabelEn in new tab")) {
                finishToFlutter("newTab", hit.mediaUrl)
            }
            action(localizedBrowserText("Pré-visualizar $mediaLabel", "Preview $mediaLabelEn")) {
                showMediaPreviewDialog(hit.mediaUrl, hit.kind)
            }
            action(localizedBrowserText("Copiar ligação do $mediaLabel", "Copy $mediaLabelEn link")) { copyText(hit.mediaUrl) }
            if (isDirectMediaUrl(hit.mediaUrl)) {
                action(localizedBrowserText("Transferir $mediaLabel", "Download $mediaLabelEn")) {
                    startDownload(hit.mediaUrl, null, null, if (isVideo) "video/*" else "audio/*")
                }
            }
            action(localizedBrowserText("Partilhar ligação do $mediaLabel", "Share $mediaLabelEn link")) { shareText(hit.mediaUrl) }
        } else {
            val link = hit.linkUrl.ifBlank { primaryTarget }
            action(localizedBrowserText("Abrir num novo separador", "Open in new tab")) {
                finishToFlutter("newTab", link)
            }
            action(localizedBrowserText("Abrir no separador de navegação anónima", "Open in incognito tab")) {
                finishToFlutter("newIncognitoTab", link)
            }
            action(localizedBrowserText("Pré-visualizar página", "Preview page")) { showLinkPreviewDialog(link) }
            action(localizedBrowserText("Copiar endereço do link", "Copy link address")) { copyText(link) }
            action(localizedBrowserText("Copiar texto do link", "Copy link text")) {
                copyText(hit.description.ifBlank { hit.title.ifBlank { link } })
            }
            action(localizedBrowserText("Transferir link", "Download link")) {
                startDownload(link, null, null, null)
            }
            action(localizedBrowserText("Adicionar à Lista de leitura", "Add to reading list")) {
                if (!incognito) finishToFlutter("bookmarkUrl", link)
            }
            action(localizedBrowserText("Partilhar link", "Share link")) { shareText(link) }
        }

        actionScroll.addView(actions, android.widget.FrameLayout.LayoutParams(-1, -2))
        card.addView(actionScroll, LinearLayout.LayoutParams(-1, -2))
        dialog.setContentView(card, ViewGroup.LayoutParams(-1, -2))
        attachPaperSheetDragToDismiss(dialog, card)
        val dialogWidth = minOf(dp(560), resources.displayMetrics.widthPixels)
        val maxDialogHeight = (resources.displayMetrics.heightPixels * .82f).toInt()
        card.measure(
            View.MeasureSpec.makeMeasureSpec(dialogWidth, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(maxDialogHeight, View.MeasureSpec.AT_MOST),
        )
        val dialogHeight = card.measuredHeight.coerceAtLeast(dp(180)).coerceAtMost(maxDialogHeight)
        dialog.window?.apply {
            setBackgroundDrawable(ColorDrawable(Color.TRANSPARENT))
            setWindowAnimations(R.style.LooplyPaperSheetWindowAnimation)
            setLayout(dialogWidth, dialogHeight)
            setGravity(Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL)
            addFlags(WindowManager.LayoutParams.FLAG_DIM_BEHIND)
            setDimAmount(.46f)
            addFlags(WindowManager.LayoutParams.FLAG_DRAWS_SYSTEM_BAR_BACKGROUNDS)
            navigationBarColor = surface
            if (Build.VERSION.SDK_INT >= 29) isNavigationBarContrastEnforced = false
            if (Build.VERSION.SDK_INT >= 28) navigationBarDividerColor = surface
            setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
            attributes = attributes.apply { y = 0 }
        }
        dialog.show()
        dialog.window?.setLayout(dialogWidth, dialogHeight)
        applyModalNavigationBar(dialog, surface)
        loadContextThumbnail(thumbnailUrl, thumb, dialog, primaryTarget)
    }

    private fun loadContextThumbnail(url: String, target: ImageView, dialog: Dialog, referer: String) {
        if (!isSafeWebUrl(url)) return
        Thread {
            var connection: HttpURLConnection? = null
            try {
                connection = URL(url).openConnection() as HttpURLConnection
                connection.connectTimeout = 6_000
                connection.readTimeout = 8_000
                connection.instanceFollowRedirects = true
                connection.setRequestProperty("User-Agent", runCatching { webView.settings.userAgentString }.getOrDefault("BrowseIt"))
                connection.setRequestProperty("Referer", referer)
                connection.getInputStream().use { input ->
                    val bitmap = BitmapFactory.decodeStream(input)
                    if (bitmap != null) runOnUiThread {
                        if (!isFinishing && dialog.isShowing) {
                            target.setImageBitmap(bitmap)
                            target.alpha = 1f
                        }
                    }
                }
            } catch (_: Exception) {
            } finally {
                connection?.disconnect()
            }
        }.start()
    }

    private fun reloadCurrentPage() {
        if (showingInternalErrorPage) retryFailedNavigation() else webView.reload()
    }

    private fun retryFailedNavigation() {
        val retryUrl = failedNavigationUrl?.takeIf(::isSafeWebUrl) ?: return
        showingInternalErrorPage = false
        failedNavigationUrl = null
        errorPageBackTargetIndex = null
        currentUrl = retryUrl
        applyPageModeForUrl(webView, retryUrl)
        webView.loadUrl(retryUrl)
    }

    private fun isInternetValidated(): Boolean {
        return runCatching {
            val manager = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            val network = manager.activeNetwork ?: return false
            val capabilities = manager.getNetworkCapabilities(network) ?: return false
            capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
                (Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
                    capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED))
        }.getOrDefault(false)
    }

    private fun showInternalErrorPage(url: String, detail: String, errorCode: Int) {
        if (!isSafeWebUrl(url)) return
        failedNavigationUrl = url
        errorPageBackTargetIndex = findPreviousSafeHistoryIndex()
        currentUrl = url
        showingInternalErrorPage = true
        currentTitle = localizedBrowserText("Falha ao carregar", "Page load failed")
        pageToolbarColor = null
        if (::swipeRefreshLayout.isInitialized) swipeRefreshLayout.isRefreshing = false
        setProgressSmooth(100, immediate = true)
        progress.visibility = View.GONE

        val raw = detail.lowercase(Locale.ROOT)
        val isCertificateFailure = raw.contains("err_cert_") || raw.contains("ssl") ||
            raw.contains("certificado") || errorCode == WebViewClient.ERROR_FAILED_SSL_HANDSHAKE
        val isBlockedFailure = raw.contains("err_blocked_by_client") ||
            raw.contains("err_blocked_by_response") || raw.contains("blocked by client")
        val isInvalidAddress = errorCode == WebViewClient.ERROR_UNSUPPORTED_SCHEME ||
            errorCode == WebViewClient.ERROR_BAD_URL
        val isDnsFailure = raw.contains("err_name_not_resolved") || errorCode == WebViewClient.ERROR_HOST_LOOKUP
        val isRefusedFailure = raw.contains("err_connection_refused") || errorCode == WebViewClient.ERROR_CONNECT
        val isTimeoutFailure = raw.contains("err_connection_timed_out") || errorCode == WebViewClient.ERROR_TIMEOUT
        val isResetFailure = raw.contains("err_connection_reset") || errorCode == WebViewClient.ERROR_IO
        val hasExplicitOfflineError = raw.contains("err_internet_disconnected") ||
            raw.contains("internet disconnected")
        // Some WebView builds report DNS/timeout errors instead of
        // ERR_INTERNET_DISCONNECTED when the device has lost connectivity.
        // Prefer the supplied offline HTML whenever Android has no validated
        // Internet connection, while keeping site-specific failures online.
        val offline = hasExplicitOfflineError || !isInternetValidated()
        val failure = when {
            isCertificateFailure -> "certificate"
            isBlockedFailure -> "blocked"
            isInvalidAddress -> "badurl"
            offline -> "offline"
            isDnsFailure -> "dns"
            isRefusedFailure -> "refused"
            isTimeoutFailure -> "timeout"
            isResetFailure -> "reset"
            detail.startsWith("HTTP 4") -> "http4"
            detail.startsWith("HTTP 5") -> "http5"
            else -> "generic"
        }

        val (headingText, explanationText, errorLabel) = when (failure) {
            "offline" -> Triple(
                localizedBrowserText("Sem ligação à Internet", "No internet connection"),
                localizedBrowserText("Não foi possível ligar à Internet. Verifica a rede e tenta novamente.", "You are offline. Check your internet connection and try again."),
                "ERR_INTERNET_DISCONNECTED",
            )
            "dns" -> Triple(
                localizedBrowserText("Este site não pode ser alcançado", "This site can’t be reached"),
                localizedBrowserText("O endereço IP do servidor não foi encontrado. Verifica o endereço ou tenta novamente mais tarde.", "The server IP address could not be found. Check the address or try again later."),
                "ERR_NAME_NOT_RESOLVED",
            )
            "refused" -> Triple(
                localizedBrowserText("A ligação foi recusada", "This site refused to connect"),
                localizedBrowserText("O servidor existe, mas recusou a ligação. Tenta novamente mais tarde.", "The server is reachable, but it refused the connection. Try again later."),
                "ERR_CONNECTION_REFUSED",
            )
            "timeout" -> Triple(
                localizedBrowserText("A ligação demorou demasiado", "Connection timed out"),
                localizedBrowserText("O servidor demorou demasiado tempo a responder. Verifica a rede e tenta novamente.", "The server took too long to respond. Check your connection and try again."),
                "ERR_CONNECTION_TIMED_OUT",
            )
            "reset" -> Triple(
                localizedBrowserText("A ligação foi interrompida", "Connection was interrupted"),
                localizedBrowserText("A ligação ao servidor foi interrompida antes de a página terminar de carregar.", "The connection was interrupted before the page finished loading."),
                "ERR_CONNECTION_RESET",
            )
            "blocked" -> Triple(
                localizedBrowserText("Acesso bloqueado", "Access blocked"),
                localizedBrowserText("A ligação foi bloqueada por uma extensão, pelo browser ou pela rede utilizada.", "The request was blocked by a browser extension, the browser, or the network."),
                "ERR_BLOCKED_BY_CLIENT",
            )
            "certificate" -> Triple(
                localizedBrowserText("A ligação não é privada", "Your connection is not private"),
                localizedBrowserText("O certificado de segurança deste site não pôde ser validado. O BrowseIt bloqueou a ligação para proteger os teus dados.", "The website’s security certificate could not be validated. BrowseIt blocked the connection to protect your data."),
                detail.takeIf { it.contains("ERR_CERT", true) }?.substringAfterLast("net::")?.take(64) ?: "NET::ERR_CERT_INVALID",
            )
            "http4" -> Triple(
                localizedBrowserText("Página indisponível", "Page unavailable"),
                localizedBrowserText("O servidor respondeu com um erro HTTP $errorCode. A página pertence ao site, mas não está disponível neste momento.", "The server returned HTTP $errorCode. The page is unavailable at the moment."),
                "HTTP $errorCode",
            )
            "http5" -> Triple(
                localizedBrowserText("Servidor indisponível", "Server unavailable"),
                localizedBrowserText("O servidor encontrou um problema. Tenta novamente mais tarde.", "The server encountered a problem. Try again later."),
                "HTTP $errorCode",
            )
            "badurl" -> Triple(
                localizedBrowserText("Endereço inválido", "Invalid address"),
                localizedBrowserText("Este endereço não pode ser aberto pelo browser.", "This address cannot be opened by the browser."),
                "ERR_INVALID_URL",
            )
            else -> Triple(
                localizedBrowserText("Não foi possível abrir esta página", "This site can’t be reached"),
                localizedBrowserText("Verifica a ligação e tenta novamente. O servidor pode estar temporariamente indisponível.", "Check your connection and try again. The server may be temporarily unavailable."),
                "ERR_FAILED",
            )
        }

        if (failure == "offline") {
            loadOfflineGameErrorPage()
            return
        }

        val background = cssColor(pageBg)
        val surface = cssColor(toolbarBg)
        val foreground = cssColor(primaryText)
        val muted = cssColor(secondaryText)
        val button = cssColor(accent)
        val safeDetail = android.text.TextUtils.htmlEncode(detail.take(180))
        val safeUrl = android.text.TextUtils.htmlEncode(url.take(180))
        val heading = android.text.TextUtils.htmlEncode(headingText)
        val explanation = android.text.TextUtils.htmlEncode(explanationText)
        val safeErrorLabel = android.text.TextUtils.htmlEncode(errorLabel)
        val retryLabel = android.text.TextUtils.htmlEncode(localizedBrowserText("Recarregar", "Reload"))
        val homeLabel = android.text.TextUtils.htmlEncode(localizedBrowserText("Voltar ao início", "Back to home"))
        val offlineGame = if (failure == "offline") """
          <section class="game-card" aria-label="Jogo do dinossauro">
            <div class="game-top"><span>BrowseIt Dino</span><span id="score">00000</span></div>
            <canvas id="dino" width="600" height="150"></canvas>
            <div class="game-hint" id="hint">${android.text.TextUtils.htmlEncode(localizedBrowserText("Toca no ecrã ou prime Espaço para jogar", "Tap or press Space to play"))}</div>
          </section>
          <script>
          (() => {
            const c=document.getElementById('dino'),x=c.getContext('2d'),score=document.getElementById('score'),hint=document.getElementById('hint');
            let player={x:38,y:105,vy:0},obstacles=[],points=0,frame=0,playing=false,dead=false;
            function rect(a,b,w,h,col){x.fillStyle=col;x.fillRect(a,b,w,h)}
            function drawDino(){const y=player.y;rect(player.x,y,23,25,'#62666b');rect(player.x+14,y-9,19,17,'#62666b');rect(player.x+28,y-4,7,7,'#62666b');rect(player.x+23,y-6,3,3,'#fff');rect(player.x+6,y+20,5,8,'#62666b');rect(player.x+18,y+20,5,8,'#62666b')}
            function reset(){player.y=105;player.vy=0;obstacles=[];points=0;frame=0;dead=false;playing=true;hint.style.display='none';loop()}
            function jump(){if(!playing){reset();return}if(dead){reset();return}if(player.y>=104)player.vy=-10.5}
            function loop(){if(!playing)return;frame++;rect(0,0,c.width,c.height,'$surface');rect(0,134,c.width,2,'$muted');player.vy+=.55;player.y=Math.min(105,player.y+player.vy);if(player.y>=105)player.vy=0;if(frame%76===0)obstacles.push({x:c.width,y:105});obstacles.forEach(o=>{o.x-=5;rect(o.x,o.y-20,8,20,'#777b80');rect(o.x-5,o.y-12,5,5,'#777b80');if(o.x<player.x+28&&o.x+8>player.x&&player.y>o.y-24){playing=false;dead=true;hint.textContent='${android.text.TextUtils.htmlEncode(localizedBrowserText("Fim de jogo — toca para tentar novamente", "Game over — tap to try again"))}';hint.style.display='block'}});obstacles=obstacles.filter(o=>o.x>-12);drawDino();points++;score.textContent=String(Math.floor(points/4)).padStart(5,'0');if(playing)requestAnimationFrame(loop)}
            c.addEventListener('pointerdown',jump);window.addEventListener('keydown',e=>{if(e.code==='Space'||e.code==='ArrowUp'){e.preventDefault();jump()}});rect(0,0,c.width,c.height,'$surface');rect(0,134,c.width,2,'$muted');drawDino();
          })();
          </script>
        """ else ""
        val icon = when (failure) {
            "offline" -> "<div class=\"offline-mark\"><span></span><i></i></div>"
            "certificate" -> "<div class=\"security-mark\">!</div>"
            else -> "<div class=\"broken-mark\">:(</div>"
        }
        val html = """
            <!doctype html><html lang="${if (menuLabels.optString("appLocale", "pt").startsWith("pt")) "pt" else "en"}">
            <head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,viewport-fit=cover">
            <meta name="color-scheme" content="${if (dark) "dark" else "light"}">
            <style>
              *{box-sizing:border-box}html,body{margin:0;min-height:100%;background:$background;color:$foreground;font-family:Roboto,Arial,sans-serif}
              body{min-height:100vh;display:flex;align-items:center;justify-content:center;padding:28px 22px}
              main{width:100%;max-width:430px;margin:auto;text-align:left}
              .mark{height:42px;margin-bottom:24px;display:flex;align-items:center}
              .offline-mark{position:relative;width:46px;height:30px;border-bottom:2px dashed $muted}
              .offline-mark span{position:absolute;left:3px;bottom:0;width:26px;height:16px;border-radius:7px 7px 3px 3px;background:$muted}
              .offline-mark span:before{content:'';position:absolute;left:16px;top:-9px;width:15px;height:12px;border-radius:5px 6px 2px 2px;background:$muted}
              .offline-mark i{position:absolute;left:19px;top:1px;width:3px;height:3px;background:$background;border-radius:50%;z-index:2}
              .security-mark{width:34px;height:40px;border:3px solid #d93025;border-radius:8px 8px 12px 12px;color:#d93025;font-size:24px;font-weight:800;display:grid;place-items:center}
              .broken-mark{font-size:31px;letter-spacing:-2px;color:$muted;font-weight:700}
              h1{font-size:22px;line-height:1.3;margin:0 0 12px;font-weight:600;color:$foreground;letter-spacing:-.25px}
              p{font-size:14px;line-height:1.55;margin:0 0 10px;color:$muted}
              .code{font-size:12px;letter-spacing:.1px;margin-top:14px;color:$muted;opacity:.9;word-break:break-word}
              .site{font-size:12px;opacity:.78;margin-top:4px;word-break:break-word}
              .actions{display:flex;gap:10px;margin-top:23px;flex-wrap:wrap}
              a{display:inline-flex;align-items:center;justify-content:center;text-decoration:none;border-radius:999px;padding:11px 19px;font-size:14px;font-weight:600;min-height:42px}
              .primary{background:$button;color:#fff}.secondary{background:transparent;color:$foreground;border:1px solid $muted}
              .game-card{margin:24px 0 4px;padding:12px 12px 9px;border-radius:12px;border:1px solid $muted;background:$surface;overflow:hidden}
              .game-top{display:flex;justify-content:space-between;font-size:10px;color:$muted;letter-spacing:1px;text-transform:uppercase;padding:0 2px 5px}
              canvas{display:block;width:100%;height:auto;touch-action:pan-y;background:$surface}
              .game-hint{text-align:center;color:$muted;font-size:11px;padding-top:5px}
              @media(min-height:720px){main{transform:translateY(-18px)}}
            </style></head><body><main>
              <div class="mark">$icon</div>
              <h1>$heading</h1><p>$explanation</p>
              $offlineGame
              <div class="code">$safeErrorLabel</div>
              <div class="site">$safeUrl</div>
              <div class="actions"><a class="primary" href="browseit://retry">$retryLabel</a><a class="secondary" href="browseit://home">$homeLabel</a></div>
            </main></body></html>
        """.trimIndent()
        refreshTitle()
        webView.stopLoading()
        webView.loadDataWithBaseURL(INTERNAL_ERROR_BASE, html, "text/html", "UTF-8", null)
    }

    /**
     * Finds the last real page before the failed navigation. WebView may report
     * an error before it commits the failing URL, so in that case the current
     * history entry is itself the previous successful page and must be kept.
     * A failed reload has the failing URL as the current entry and must instead
     * move one entry further back.
     */
    private fun findPreviousSafeHistoryIndex(): Int? {
        if (!::webView.isInitialized) return null
        val history = runCatching { webView.copyBackForwardList() }.getOrNull() ?: return null
        val currentIndex = history.currentIndex
        if (currentIndex < 0 || currentIndex >= history.size) return null

        val failedUrl = failedNavigationUrl.orEmpty()
        val currentUrlInHistory = runCatching {
            history.getItemAtIndex(currentIndex)?.url.orEmpty()
        }.getOrDefault("")
        val failedUrlAlreadyCommitted = failedUrl.isNotBlank() &&
            currentUrlInHistory.equals(failedUrl, ignoreCase = true)

        val upperBound = if (failedUrlAlreadyCommitted) currentIndex - 1 else currentIndex
        if (upperBound < 0) return null

        for (index in upperBound downTo 0) {
            val candidate = runCatching { history.getItemAtIndex(index)?.url.orEmpty() }.getOrDefault("")
            if (isSafeWebUrl(candidate) && !candidate.startsWith(INTERNAL_ERROR_BASE)) return index
        }
        return null
    }

    private fun loadOfflineGameErrorPage() {
        val assetName = if (dark) "browser_errors/offline_dark.html" else "browser_errors/offline_light.html"
        val html = assets.open(assetName).bufferedReader(Charsets.UTF_8).use { it.readText() }
        currentTitle = "ERR_INTERNET_DISCONNECTED"
        refreshTitle()
        webView.stopLoading()
        webView.loadDataWithBaseURL(INTERNAL_ERROR_BASE, html, "text/html", "UTF-8", null)
    }

    private fun returnFromInternalErrorPage() {
        if (!::webView.isInitialized) {
            finishToFlutter("home")
            return
        }
        val history = runCatching { webView.copyBackForwardList() }.getOrNull()
        val target = errorPageBackTargetIndex
        showingInternalErrorPage = false
        failedNavigationUrl = null
        errorPageBackTargetIndex = null
        if (history != null && target != null && target >= 0 && target < history.size) {
            val previousUrl = history.getItemAtIndex(target)?.url.orEmpty()
            if (!isSafeWebUrl(previousUrl) || previousUrl.startsWith(INTERNAL_ERROR_BASE)) {
                closeBrowserAfterEmptyErrorHistory()
                return
            }
            val delta = target - history.currentIndex
            if (delta == 0) {
                applyPageModeForUrl(webView, previousUrl)
                webView.loadUrl(previousUrl)
            }
            else webView.goBackOrForward(delta)
        } else {
            closeBrowserAfterEmptyErrorHistory()
        }
    }

    /**
     * No successful page exists behind the error document. Discard the native
     * WebView snapshot so a later tab open cannot restore the internal error
     * HTML, then return to Home using the existing Container Transform result.
     */
    private fun closeBrowserAfterEmptyErrorHistory() {
        if (isExternalEntry) {
            finish()
            overridePendingTransition(0, 0)
            return
        }
        if (isFinishingWithResult) return
        discardCurrentNativeTabState = true
        tabStateKey()?.let { key -> tabStatePrefs.edit().remove(key).apply() }
        releaseRetainedActivity(this)
        retainedForFlutter = false
        suspendingToFlutter = false
        runCatching { webView.stopLoading() }
        isFinishingWithResult = true
        captureCurrentScreen { _, transitionScreenshot ->
            if (isFinishing) return@captureCurrentScreen
            completeFinishToFlutter("home", null, null, transitionScreenshot)
        }
    }

    private fun cssColor(color: Int): String = String.format(Locale.ROOT, "#%06X", 0xFFFFFF and color)

    private fun localizedBrowserText(portuguese: String, english: String): String {
        val language = menuLabels.optString("appLocale", "pt").lowercase(Locale.ROOT)
        return if (language.startsWith("pt")) portuguese else english
    }

    private fun isSafeWebUrl(value: String): Boolean {
        val uri = runCatching { Uri.parse(value) }.getOrNull() ?: return false
        return uri.scheme?.lowercase(Locale.ROOT) in listOf("http", "https") && !uri.host.isNullOrBlank()
    }

    private fun isDirectMediaUrl(value: String): Boolean {
        if (!isSafeWebUrl(value)) return false
        val path = Uri.parse(value).path.orEmpty().lowercase(Locale.ROOT)
        return listOf(".mp4", ".webm", ".mov", ".m4v", ".mp3", ".m4a", ".ogg", ".wav", ".aac")
            .any(path::endsWith)
    }

    private fun showLinkPreviewDialog(target: String) {
        if (!isSafeWebUrl(target)) return
        showWebContentDialog(target, "page")
    }

    private fun showMediaPreviewDialog(target: String, kind: String) {
        if (!isSafeWebUrl(target)) return
        showWebContentDialog(target, kind)
    }

    private fun showWebContentDialog(target: String, kind: String) {
        val dialog = Dialog(this)
        val container = createOrbitPaperSheet(
            surfaceColor = pageBg,
            horizontalPadding = 0,
            topPadding = 0,
            bottomPadding = 0,
            handleTopMargin = dp(12),
            handleBottomMargin = dp(8),
        )
        val top = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(16), dp(8), dp(8), dp(8))
            setBackgroundColor(toolbarBg)
        }
        val label = TextView(this).apply {
            text = when (kind) {
                "image" -> localizedBrowserText("Pré-visualização da imagem", "Image preview")
                "video" -> localizedBrowserText("Pré-visualização do vídeo", "Video preview")
                "audio" -> localizedBrowserText("Pré-visualização do áudio", "Audio preview")
                else -> localizedBrowserText("Pré-visualização da página", "Page preview")
            }
            setTextColor(primaryText)
            textSize = 15f
            typeface = android.graphics.Typeface.DEFAULT_BOLD
            maxLines = 1
        }
        top.addView(label, LinearLayout.LayoutParams(0, dp(44), 1f))
        fun topAction(icon: String, description: String, action: () -> Unit) {
            val button = android.widget.FrameLayout(this).apply {
                contentDescription = description
                background = selectableBackground()
                isClickable = true
                isFocusable = true
                addView(
                    MaterialSymbolsRounded.textView(this@OrbitBrowserActivity, icon, secondaryText, 22f),
                    android.widget.FrameLayout.LayoutParams(dp(32), dp(32), Gravity.CENTER)
                )
                setOnClickListener { action() }
            }
            top.addView(button, LinearLayout.LayoutParams(dp(42), dp(44)))
        }
        var previewWebView: WebView? = null
        topAction("arrow_forward", localizedBrowserText("Abrir nesta aba", "Open in this tab")) {
            dialog.dismiss()
            loadAddress(target)
        }
        topAction("open_in_new", localizedBrowserText("Abrir em nova aba", "Open in new tab")) {
            dialog.dismiss()
            finishToFlutter("newTab", target)
        }
        topAction("content_copy", localizedBrowserText("Copiar endereço", "Copy address")) {
            copyText(target)
        }
        topAction("share", localizedBrowserText("Partilhar", "Share")) { shareText(target) }
        topAction("close", localizedBrowserText("Fechar", "Close")) { dialog.dismiss() }

        val preview = WebView(this).apply {
            setBackgroundColor(pageBg)
            isVerticalScrollBarEnabled = true
            settings.javaScriptEnabled = kind == "page"
            settings.domStorageEnabled = kind == "page"
            settings.loadsImagesAutomatically = true
            settings.mediaPlaybackRequiresUserGesture = true
            settings.javaScriptCanOpenWindowsAutomatically = false
            settings.setSupportMultipleWindows(false)
            settings.allowFileAccess = false
            settings.allowContentAccess = false
            // Chrome-compatible mode lets publishers load HTTP images/resources inside HTTPS pages
        // while the WebView still upgrades/blocks content according to its mixed-content rules.
        settings.mixedContentMode = WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE
            settings.cacheMode = if (incognito) WebSettings.LOAD_NO_CACHE else WebSettings.LOAD_DEFAULT
            if (Build.VERSION.SDK_INT >= 26) settings.safeBrowsingEnabled = true
            webViewClient = object : WebViewClient() {
                override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                    return request.url.scheme !in listOf("http", "https")
                }
                override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? {
                    if (adBlockEnabled && isBlocked(request.url, request)) {
                        return WebResourceResponse("text/plain", "utf-8", ByteArrayInputStream(ByteArray(0)))
                    }
                    return super.shouldInterceptRequest(view, request)
                }
            }
        }
        previewWebView = preview
        container.addView(top, LinearLayout.LayoutParams(-1, dp(56)))
        val previewHeight = minOf(
            dp(480),
            (resources.displayMetrics.heightPixels * .58f).toInt().coerceAtLeast(dp(240)),
        )
        container.addView(preview, LinearLayout.LayoutParams(-1, previewHeight))
        dialog.setContentView(container)
        attachPaperSheetDragToDismiss(dialog, container)
        dialog.setOnDismissListener {
            previewWebView?.let { view ->
                runCatching {
                    view.stopLoading()
                    view.webChromeClient = null
                    view.webViewClient = object : WebViewClient() {}
                    (view.parent as? ViewGroup)?.removeView(view)
                    view.destroy()
                }
            }
            previewWebView = null
        }
        dialog.window?.apply {
            setBackgroundDrawable(ColorDrawable(Color.TRANSPARENT))
            setWindowAnimations(R.style.LooplyPaperSheetWindowAnimation)
            setLayout(resources.displayMetrics.widthPixels.coerceAtMost(dp(560)), WindowManager.LayoutParams.WRAP_CONTENT)
            setGravity(Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL)
            addFlags(WindowManager.LayoutParams.FLAG_DIM_BEHIND)
            setDimAmount(.42f)
            addFlags(WindowManager.LayoutParams.FLAG_DRAWS_SYSTEM_BAR_BACKGROUNDS)
            navigationBarColor = pageBg
            if (Build.VERSION.SDK_INT >= 29) isNavigationBarContrastEnforced = false
            if (Build.VERSION.SDK_INT >= 28) navigationBarDividerColor = pageBg
            setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
            attributes = attributes.apply { y = 0 }
        }
        dialog.show()
        dialog.window?.setLayout(resources.displayMetrics.widthPixels.coerceAtMost(dp(560)), WindowManager.LayoutParams.WRAP_CONTENT)
        applyModalNavigationBar(dialog, pageBg)

        val previewBackground = cssColor(pageBg)
        val previewForeground = cssColor(primaryText)
        when (kind) {
            "image" -> preview.loadDataWithBaseURL(
                currentUrl,
                "<html><meta name='viewport' content='width=device-width,initial-scale=1'><body style='margin:0;background:$previewBackground;display:flex;align-items:center;justify-content:center;min-height:100vh'><img src='${android.text.TextUtils.htmlEncode(target)}' style='max-width:100%;max-height:100vh;object-fit:contain'></body></html>",
                "text/html", "UTF-8", null
            )
            "video" -> preview.loadDataWithBaseURL(
                currentUrl,
                "<html><meta name='viewport' content='width=device-width,initial-scale=1'><body style='margin:0;background:$previewBackground;display:flex;align-items:center;justify-content:center;min-height:100vh'><video src='${android.text.TextUtils.htmlEncode(target)}' controls playsinline style='max-width:100%;max-height:100vh'></video></body></html>",
                "text/html", "UTF-8", null
            )
            "audio" -> preview.loadDataWithBaseURL(
                currentUrl,
                "<html><meta name='viewport' content='width=device-width,initial-scale=1'><body style='margin:0;background:$previewBackground;color:$previewForeground;display:flex;align-items:center;justify-content:center;min-height:100vh'><audio src='${android.text.TextUtils.htmlEncode(target)}' controls></audio></body></html>",
                "text/html", "UTF-8", null
            )
            else -> preview.loadUrl(target)
        }
    }

    private fun shareRemoteImage(imageUrl: String) {
        if (!isSafeWebUrl(imageUrl)) return
        showBrowserSnackbar(localizedBrowserText("A preparar imagem para partilhar…", "Preparing image to share…"))
        val userAgent = runCatching { webView.settings.userAgentString }.getOrDefault("BrowseIt Android")
        val referringPageUrl = currentUrl
        Thread {
            var tempFile: File? = null
            var mimeType = "image/*"
            var connection: HttpURLConnection? = null
            try {
                val activeConnection = URL(imageUrl).openConnection() as HttpURLConnection
                connection = activeConnection
                activeConnection.connectTimeout = 8_000
                activeConnection.readTimeout = 12_000
                activeConnection.instanceFollowRedirects = true
                activeConnection.setRequestProperty("User-Agent", userAgent)
                activeConnection.setRequestProperty("Referer", referringPageUrl)
                CookieManager.getInstance().getCookie(imageUrl)?.takeIf { it.isNotBlank() }?.let {
                    activeConnection.setRequestProperty("Cookie", it)
                }
                activeConnection.connect()
                if (activeConnection.responseCode !in 200..299) {
                    throw IllegalStateException("Image response ${activeConnection.responseCode}")
                }
                mimeType = activeConnection.contentType?.substringBefore(';')
                    ?.takeIf { it.startsWith("image/") }
                    ?: throw IllegalStateException("Not an image")
                val directory = File(cacheDir, "shared_media").apply { mkdirs() }
                val extension = MimeTypeMap.getSingleton().getExtensionFromMimeType(mimeType)
                    ?.take(8) ?: "img"
                val outputFile = File(directory, "browseit_${System.currentTimeMillis()}.$extension")
                tempFile = outputFile
                activeConnection.inputStream.use { input ->
                    outputFile.outputStream().use { output ->
                        val buffer = ByteArray(16 * 1024)
                        var total = 0L
                        while (true) {
                            val count = input.read(buffer)
                            if (count < 0) break
                            total += count
                            if (total > 20L * 1024L * 1024L) {
                                throw IllegalStateException("Image exceeds share limit")
                            }
                            output.write(buffer, 0, count)
                        }
                    }
                }
            } catch (_: Exception) {
                tempFile?.delete()
                runOnUiThread {
                    showBrowserSnackbar(localizedBrowserText(
                        "Não foi possível preparar a imagem.",
                        "Could not prepare the image."
                    ))
                }
                return@Thread
            } finally {
                connection?.disconnect()
            }

            val completedFile = tempFile ?: return@Thread
            runOnUiThread {
                try {
                    val contentUri = FileProvider.getUriForFile(this, "$packageName.fileprovider", completedFile)
                    val send = Intent(Intent.ACTION_SEND).apply {
                        type = mimeType
                        putExtra(Intent.EXTRA_STREAM, contentUri)
                        clipData = ClipData.newUri(contentResolver, "BrowseIt image", contentUri)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    startActivity(Intent.createChooser(send, localizedBrowserText("Partilhar imagem", "Share image")))
                } catch (_: Exception) {
                    showBrowserSnackbar(localizedBrowserText("Não foi possível partilhar a imagem.", "Could not share the image."))
                }
            }
        }.start()
    }

    private fun shareRemoteMedia(mediaUrl: String, fallbackMime: String) {
        if (!isSafeWebUrl(mediaUrl)) return
        showBrowserSnackbar(localizedBrowserText("A preparar conteúdo para partilhar…", "Preparing media to share…"))
        val userAgent = runCatching { webView.settings.userAgentString }.getOrDefault("BrowseIt Android")
        val referringPageUrl = currentUrl
        Thread {
            var tempFile: File? = null
            var mimeType = fallbackMime
            var connection: HttpURLConnection? = null
            try {
                val activeConnection = URL(mediaUrl).openConnection() as HttpURLConnection
                connection = activeConnection
                activeConnection.connectTimeout = 8_000
                activeConnection.readTimeout = 15_000
                activeConnection.instanceFollowRedirects = true
                activeConnection.setRequestProperty("User-Agent", userAgent)
                activeConnection.setRequestProperty("Referer", referringPageUrl)
                CookieManager.getInstance().getCookie(mediaUrl)?.takeIf { it.isNotBlank() }?.let {
                    activeConnection.setRequestProperty("Cookie", it)
                }
                activeConnection.connect()
                if (activeConnection.responseCode !in 200..299) {
                    throw IllegalStateException("Media response ${activeConnection.responseCode}")
                }
                val responseMime = activeConnection.contentType?.substringBefore(';')?.trim().orEmpty()
                if (responseMime.startsWith("video/") || responseMime.startsWith("audio/")) {
                    mimeType = responseMime
                }
                val directory = File(cacheDir, "shared_media").apply { mkdirs() }
                val extension = MimeTypeMap.getSingleton().getExtensionFromMimeType(mimeType)
                    ?.take(8) ?: if (fallbackMime.startsWith("video")) "mp4" else "audio"
                val outputFile = File(directory, "browseit_media_${System.currentTimeMillis()}.$extension")
                tempFile = outputFile
                activeConnection.inputStream.use { input ->
                    outputFile.outputStream().use { output ->
                        val buffer = ByteArray(16 * 1024)
                        var total = 0L
                        while (true) {
                            val count = input.read(buffer)
                            if (count < 0) break
                            total += count
                            // Share actions are intentionally bounded. Larger
                            // streams can still be shared safely as a URL.
                            if (total > 50L * 1024L * 1024L) {
                                throw IllegalStateException("Media exceeds share limit")
                            }
                            output.write(buffer, 0, count)
                        }
                    }
                }
            } catch (_: Exception) {
                tempFile?.delete()
                runOnUiThread {
                    showBrowserSnackbar(localizedBrowserText(
                        "Não foi possível preparar o ficheiro. Partilha a ligação do conteúdo.",
                        "Could not prepare the file. Share the media link instead."
                    ))
                }
                return@Thread
            } finally {
                connection?.disconnect()
            }

            val completedFile = tempFile ?: return@Thread
            runOnUiThread {
                try {
                    val contentUri = FileProvider.getUriForFile(this, "$packageName.fileprovider", completedFile)
                    val send = Intent(Intent.ACTION_SEND).apply {
                        type = mimeType
                        putExtra(Intent.EXTRA_STREAM, contentUri)
                        clipData = ClipData.newUri(contentResolver, "BrowseIt media", contentUri)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    startActivity(Intent.createChooser(
                        send,
                        localizedBrowserText("Partilhar conteúdo", "Share media")
                    ))
                } catch (_: Exception) {
                    completedFile.delete()
                    showBrowserSnackbar(localizedBrowserText("Não foi possível partilhar o conteúdo.", "Could not share the media."))
                }
            }
        }.start()
    }

    private fun openOfflineProjectPicker() {
        if (isFinishing || incognito) return
        val picker = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(Intent.EXTRA_MIME_TYPES, arrayOf(
                "application/zip",
                "application/x-zip-compressed",
                "application/octet-stream",
            ))
            putExtra(Intent.EXTRA_TITLE, localizedBrowserText("Escolher projeto HTML ZIP", "Choose HTML ZIP project"))
        }
        try {
            startActivityForResult(picker, OFFLINE_PROJECT_REQUEST_CODE)
        } catch (_: Exception) {
            showBrowserSnackbar(localizedBrowserText("Não foi possível abrir o seletor de projetos.", "Could not open the project picker."))
        }
    }

    private fun importOfflineProject(uri: Uri) {
        if (incognito || isFinishing) return
        showBrowserSnackbar(localizedBrowserText("A importar projeto offline…", "Importing offline project…"), long = true)
        Thread {
            var importedDirectory: File? = null
            try {
                val id = "project_${System.currentTimeMillis()}"
                val target = File(offlineProjectsDirectory, id)
                if (!target.mkdirs()) throw IllegalStateException("Não foi possível criar a pasta do projeto.")
                importedDirectory = target
                val canonicalRoot = target.canonicalFile
                var totalBytes = 0L
                var entries = 0
                val stream = contentResolver.openInputStream(uri)
                    ?: throw IllegalStateException("Não foi possível ler o ZIP selecionado.")
                stream.use { raw ->
                    ZipInputStream(raw).use { zip ->
                        var entry = zip.nextEntry
                        val buffer = ByteArray(32 * 1024)
                        while (entry != null) {
                            entries++
                            if (entries > MAX_OFFLINE_PROJECT_ENTRIES) {
                                throw IllegalArgumentException("O projeto contém demasiados ficheiros.")
                            }
                            val normalized = entry.name.replace('\\', '/')
                            val segments = normalized.split('/').filter { it.isNotBlank() }
                            if (normalized.startsWith('/') || segments.any { it == "." || it == ".." }) {
                                throw IllegalArgumentException("O ZIP contém um caminho de ficheiro inseguro.")
                            }
                            val output = File(target, normalized).canonicalFile
                            if (output.path != canonicalRoot.path && !output.path.startsWith(canonicalRoot.path + File.separator)) {
                                throw IllegalArgumentException("O ZIP tentou escrever fora da pasta do projeto.")
                            }
                            if (entry.isDirectory) {
                                output.mkdirs()
                            } else {
                                output.parentFile?.mkdirs()
                                output.outputStream().buffered().use { destination ->
                                    while (true) {
                                        val read = zip.read(buffer)
                                        if (read <= 0) break
                                        totalBytes += read
                                        if (totalBytes > MAX_OFFLINE_PROJECT_BYTES) {
                                            throw IllegalArgumentException("O projeto excede 160 MB descompactados.")
                                        }
                                        destination.write(buffer, 0, read)
                                    }
                                }
                            }
                            zip.closeEntry()
                            entry = zip.nextEntry
                        }
                    }
                }
                val indexFile = target.walkTopDown()
                    .maxDepth(5)
                    .firstOrNull { it.isFile && it.name.equals("index.html", ignoreCase = true) }
                    ?: target.walkTopDown().maxDepth(5)
                        .firstOrNull { it.isFile && it.extension.lowercase(Locale.ROOT) in setOf("html", "htm", "xhtml") }
                    ?: throw IllegalArgumentException("O ZIP não contém um ficheiro index.html ou HTML inicial.")
                val relative = indexFile.relativeTo(target).invariantSeparatorsPath
                val safePath = relative.split('/').joinToString("/") { Uri.encode(it) }
                val startUrl = "https://appassets.androidplatform.net/offline/$id/$safePath"
                runOnUiThread {
                    if (!isFinishing && ::webView.isInitialized) {
                        activeOfflineProjectId = id
                        currentTitle = indexFile.nameWithoutExtension.ifBlank { "Projeto offline" }
                        currentUrl = startUrl
                        applyPageModeForUrl(webView, startUrl)
                        webView.loadUrl(startUrl)
                        showBrowserSnackbar(localizedBrowserText("Projeto offline aberto.", "Offline project opened."))
                    }
                }
            } catch (error: Exception) {
                importedDirectory?.deleteRecursively()
                runOnUiThread {
                    if (!isFinishing) showNativeInformationDialog(
                        localizedBrowserText("Não foi possível abrir o projeto", "Could not open project"),
                        error.message ?: localizedBrowserText("O ficheiro ZIP é inválido.", "The ZIP file is invalid."),
                    )
                }
            }
        }.start()
    }

    private fun savePageOffline() {
        val directory = File(filesDir, "offline_pages").apply { mkdirs() }
        val safeName = (hostOf(currentUrl).replace(Regex("[^A-Za-z0-9._-]"), "_") + "_" + System.currentTimeMillis())
        val path = File(directory, "$safeName.mht").absolutePath
        webView.saveWebArchive(path, true) { saved ->
            runOnUiThread {
                showBrowserSnackbar(
                    if (saved.isNullOrBlank()) localizedBrowserText("Não foi possível guardar a página.", "Could not save page.")
                    else localizedBrowserText("Página guardada para leitura offline.", "Page saved for offline reading.")
                )
            }
        }
    }

    private fun togglePageImages() {
        imagesEnabled = !webView.settings.loadsImagesAutomatically
        webView.settings.loadsImagesAutomatically = imagesEnabled
        webView.reload()
    }

    private fun togglePageJavaScript() {
        webView.settings.javaScriptEnabled = !webView.settings.javaScriptEnabled
        webView.reload()
        showBrowserSnackbar(
            if (webView.settings.javaScriptEnabled) localizedBrowserText("JavaScript ativado", "JavaScript enabled")
            else localizedBrowserText("JavaScript desativado", "JavaScript disabled")
        )
    }

    private fun showPageSource() {
        webView.evaluateJavascript("(function(){return document.documentElement ? document.documentElement.outerHTML : '';})();") { raw ->
            val source = runCatching {
                org.json.JSONTokener(raw ?: "\"\"").nextValue() as? String
            }.getOrNull().orEmpty()
            val display = source.take(80_000).ifBlank { "(empty document)" }
            val body = TextView(this).apply {
                text = display
                textSize = 11f
                typeface = android.graphics.Typeface.MONOSPACE
                setTextColor(primaryText)
                setPadding(dp(16), dp(16), dp(16), dp(16))
                setTextIsSelectable(true)
            }
            val scroll = ScrollView(this).apply { addView(body) }
            orbitDialogBuilder()
                .setTitle(localizedBrowserText("Código-fonte da página", "Page source"))
                .setView(scroll)
                .setPositiveButton(menuText("close", "Close"), null)
                .show()
        }
    }

    private fun openFindBar() {
        findBar.visibility = View.VISIBLE
        findField.requestFocus()
        findField.post {
            (getSystemService(INPUT_METHOD_SERVICE) as InputMethodManager)
                .showSoftInput(findField, InputMethodManager.SHOW_IMPLICIT)
        }
    }

    private fun closeFindBar() {
        webView.clearMatches()
        findField.setText("")
        findBar.visibility = View.GONE
        (getSystemService(INPUT_METHOD_SERVICE) as InputMethodManager)
            .hideSoftInputFromWindow(findField.windowToken, 0)
    }

    private fun isLocalOrInternalPage(value: String): Boolean {
        if (value.isBlank() || value.startsWith(INTERNAL_ERROR_BASE, ignoreCase = true)) return true
        val uri = runCatching { Uri.parse(value) }.getOrNull() ?: return true
        val scheme = uri.scheme?.lowercase(Locale.ROOT).orEmpty()
        if (scheme !in setOf("http", "https")) return true
        val host = uri.host?.lowercase(Locale.ROOT)?.trimEnd('.')?.removePrefix("[")?.removeSuffix("]")
            ?: return true
        if (host == "localhost" || host == "localhost.localdomain" ||
            host.endsWith(".localhost") || host.endsWith(".local") ||
            host.endsWith(".test") || host.endsWith(".lan") ||
            host.endsWith(".home") || host.endsWith(".home.arpa") ||
            host.endsWith(".internal") || host == "appassets.androidplatform.net" ||
            host == "games.local") return true
        // IPv6 loopback, link-local and unique-local addresses are local too.
        if (host == "::1" || host == "0:0:0:0:0:0:0:1" || host == "0.0.0.0" ||
            host.startsWith("fe80:") || host.startsWith("fc") || host.startsWith("fd")) return true

        val octets = host.split('.').mapNotNull { it.toIntOrNull() }
        if (octets.size == 4 && octets.all { it in 0..255 }) {
            val a = octets[0]
            val b = octets[1]
            if (a == 0 || a == 10 || a == 127 || a == 169 && b == 254 ||
                a == 172 && b in 16..31 || a == 192 && b == 168) return true
        }
        return false
    }

    private fun applyPageModeForUrl(view: WebView, url: String): Boolean {
        val useDesktop = desktopMode && !isLocalOrInternalPage(url)
        val wantedAgent = if (useDesktop) buildDesktopUserAgent()
            else originalUserAgent ?: WebSettings.getDefaultUserAgent(this)
        if (view.settings.userAgentString != wantedAgent) view.settings.userAgentString = wantedAgent
        view.settings.useWideViewPort = true
        view.settings.loadWithOverviewMode = useDesktop
        return useDesktop
    }

    private fun applyViewportForUrl(view: WebView, url: String) {
        val useDesktop = applyPageModeForUrl(view, url)
        view.evaluateJavascript(if (useDesktop) DESKTOP_VIEWPORT_SCRIPT else MOBILE_VIEWPORT_SCRIPT, null)
    }

    private fun buildDesktopUserAgent(): String {
        val mobileAgent = originalUserAgent ?: WebSettings.getDefaultUserAgent(this)
        return mobileAgent
            .replace(Regex("\\(Linux; Android [^)]+\\)"), "(Windows NT 10.0; Win64; x64)")
            .replace(" Mobile", "")
    }

    private fun toggleDesktopMode() {
        desktopMode = !desktopMode
        val effectiveDesktop = applyPageModeForUrl(webView, currentUrl)
        webView.settings.setSupportZoom(true)
        webView.settings.builtInZoomControls = true
        webView.settings.displayZoomControls = false
        if (effectiveDesktop) webView.clearCache(false)
        webView.evaluateJavascript(
            if (effectiveDesktop) DESKTOP_VIEWPORT_SCRIPT else MOBILE_VIEWPORT_SCRIPT,
            null,
        )
        webView.reload()
        showBrowserSnackbar(
            when {
                desktopMode && !effectiveDesktop -> localizedBrowserText(
                    "O modo desktop não é aplicado a localhost, redes locais ou páginas internas.",
                    "Desktop mode is not applied to localhost, local networks or internal pages.",
                )
                effectiveDesktop -> menuText("desktopEnabled", "Desktop site enabled")
                else -> menuText("desktopDisabled", "Desktop site disabled")
            }
        )
    }

    private fun translatePage() {
        val targetLanguage = menuLabels.optString("targetLanguage", "en")
            .lowercase(Locale.ROOT)
            .takeIf { it.matches(Regex("^[a-z]{2,3}(?:-[a-z]{2})?$")) } ?: "en"
        showBrowserSnackbar(localizedBrowserText("A traduzir o texto da página…", "Translating page text…"))
        val collectScript = """
            (() => {
              const rejected = 'script,style,noscript,svg,canvas,iframe,textarea,input,select,option,code,pre,[contenteditable="true"]';
              const walker = document.createTreeWalker(document.body || document.documentElement, NodeFilter.SHOW_TEXT);
              const nodes = [];
              let node;
              while ((node = walker.nextNode()) && nodes.length < 2500) {
                const parent = node.parentElement;
                if (!parent || parent.closest(rejected)) continue;
                const style = getComputedStyle(parent);
                if (style.display === 'none' || style.visibility === 'hidden' || Number(style.opacity) === 0) continue;
                const value = node.nodeValue || '';
                const text = value.trim();
                if (text.length < 2 || !/[\p{L}]/u.test(text)) continue;
                const leading = (value.match(/^\s*/) || [''])[0];
                const trailing = (value.match(/\s*$/) || [''])[0];
                nodes.push({i: nodes.length, text: text, leading: leading, trailing: trailing});
              }
              window.__looplyTranslationNodes = [];
              const secondWalker = document.createTreeWalker(document.body || document.documentElement, NodeFilter.SHOW_TEXT);
              let index = 0, current;
              while ((current = secondWalker.nextNode()) && index < nodes.length) {
                const parent = current.parentElement;
                if (!parent || parent.closest(rejected)) continue;
                const value = current.nodeValue || '', text = value.trim();
                if (text.length < 2 || !/[\p{L}]/u.test(text)) continue;
                const style = getComputedStyle(parent);
                if (style.display === 'none' || style.visibility === 'hidden' || Number(style.opacity) === 0) continue;
                window.__looplyTranslationNodes[index++] = current;
              }
              return JSON.stringify(nodes);
            })();
        """.trimIndent()
        webView.evaluateJavascript(collectScript) { raw ->
            val encoded = runCatching { org.json.JSONTokener(raw ?: "null").nextValue() as? String }.getOrNull()
            val nodes = runCatching { org.json.JSONArray(encoded ?: "[]") }.getOrNull()
            if (nodes == null || nodes.length() == 0) {
                showBrowserSnackbar(localizedBrowserText("Não há texto para traduzir nesta página.", "No page text was found to translate."))
                return@evaluateJavascript
            }

            data class TranslationNode(
                val index: Int,
                val text: String,
                val leading: String,
                val trailing: String,
            )

            val pending = ArrayList<TranslationNode>(nodes.length())
            for (index in 0 until nodes.length()) {
                val item = nodes.optJSONObject(index) ?: continue
                val original = item.optString("text")
                if (original.isBlank()) continue
                pending.add(
                    TranslationNode(
                        index = index,
                        text = original,
                        leading = item.optString("leading"),
                        trailing = item.optString("trailing"),
                    )
                )
            }

            Thread {
                var translatedCount = 0
                var failedCount = 0
                var cursor = 0
                while (cursor < pending.size) {
                    val batch = ArrayList<TranslationNode>(8)
                    var characterCount = 0
                    while (cursor < pending.size && batch.size < 8) {
                        val candidate = pending[cursor]
                        val addedLength = candidate.text.length + 36
                        if (batch.isNotEmpty() && characterCount + addedLength > 3_200) break
                        batch.add(candidate)
                        characterCount += addedLength
                        cursor++
                    }

                    val translations = translateBatchWithFreeEndpoint(
                        batch.map { it.text },
                        targetLanguage,
                    ) ?: batch.map { translateTextWithFreeEndpoint(it.text, targetLanguage) }

                    val assignments = org.json.JSONArray()
                    for (batchIndex in batch.indices) {
                        val translated = translations.getOrNull(batchIndex)
                        if (translated.isNullOrBlank()) {
                            failedCount++
                            continue
                        }
                        val entry = batch[batchIndex]
                        assignments.put(
                            org.json.JSONObject()
                                .put("i", entry.index)
                                .put("v", entry.leading + translated + entry.trailing)
                        )
                        translatedCount++
                    }

                    if (assignments.length() > 0) {
                        val script = """
                            (function(items){
                              if (!window.__looplyTranslationNodes) return;
                              for (var i = 0; i < items.length; i++) {
                                var item = items[i];
                                var node = window.__looplyTranslationNodes[item.i];
                                if (node && node.isConnected) node.nodeValue = item.v;
                              }
                            })(${assignments.toString()});
                        """.trimIndent()
                        runOnUiThread {
                            if (!isFinishing && !isDestroyed) webView.evaluateJavascript(script, null)
                        }
                    }
                    Thread.sleep(100)
                }

                runOnUiThread {
                    if (!isFinishing && !isDestroyed) {
                        val message = when {
                            translatedCount == 0 -> localizedBrowserText(
                                "Não foi possível traduzir a página. Tente novamente.",
                                "The page could not be translated. Try again.",
                            )
                            failedCount > 0 -> localizedBrowserText(
                                "Tradução parcial: $translatedCount blocos traduzidos; $failedCount não foram traduzidos.",
                                "Partial translation: $translatedCount blocks translated; $failedCount failed.",
                            )
                            else -> localizedBrowserText(
                                "Tradução concluída ($translatedCount blocos).",
                                "Translation completed ($translatedCount text blocks).",
                            )
                        }
                        showBrowserSnackbar(message)
                    }
                }
            }.start()
        }
    }

    private fun translateBatchWithFreeEndpoint(texts: List<String>, targetLanguage: String): List<String>? {
        if (texts.isEmpty()) return emptyList()
        if (texts.size == 1) {
            val single = translateTextWithFreeEndpoint(texts.first(), targetLanguage) ?: return null
            return listOf(single)
        }

        val markers = (0 until texts.lastIndex).map { index -> "\uE000L${index}\uE001" }
        val query = buildString {
            texts.forEachIndexed { index, text ->
                append(text.take(4_500))
                if (index < markers.size) {
                    append(' ')
                    append(markers[index])
                    append(' ')
                }
            }
        }
        val translated = requestFreeTranslation(query, targetLanguage) ?: return null
        val pieces = translated.split(*markers.toTypedArray())
        if (pieces.size != texts.size) return null
        return pieces.map { it.trim() }
    }

    private fun translateTextWithFreeEndpoint(text: String, targetLanguage: String): String? =
        requestFreeTranslation(text.take(4_500), targetLanguage)

    /** Uses Google's public web translation endpoint; it is free to access but undocumented. */
    private fun requestFreeTranslation(text: String, targetLanguage: String): String? {
        var connection: HttpURLConnection? = null
        return try {
            val url = URL(
                "https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=" +
                    Uri.encode(targetLanguage) + "&dt=t&q=" + Uri.encode(text)
            )
            connection = url.openConnection() as HttpURLConnection
            connection.connectTimeout = 7_000
            connection.readTimeout = 9_000
            connection.requestMethod = "GET"
            connection.setRequestProperty("User-Agent", "Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/142.0.0.0 Mobile Safari/537.36")
            connection.instanceFollowRedirects = true
            if (connection.responseCode !in 200..299) return null
            val body = connection.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
            val root = org.json.JSONArray(body)
            val segments = root.optJSONArray(0) ?: return null
            buildString {
                for (i in 0 until segments.length()) {
                    append(segments.optJSONArray(i)?.optString(0).orEmpty())
                }
            }.takeIf { it.isNotBlank() }
        } catch (_: Exception) {
            null
        } finally {
            connection?.disconnect()
        }
    }

    private fun showScaleCard(pageScale: Boolean) {
        val title = if (pageScale) {
            menuText("pageZoom", "Page zoom")
        } else {
            menuText("fontSize", "Font size")
        }
        val initialValue = if (pageScale) pageZoomPercent else textSizePercent
        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(22), dp(18), dp(22), dp(18))
            background = rounded(pageBg, 32)
        }

        val heading = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        heading.addView(
            MaterialSymbolsRounded.textView(
                this,
                if (pageScale) "zoom_in" else "text_fields",
                primaryText,
                24f,
                title
            ),
            LinearLayout.LayoutParams(dp(24), dp(24)).apply {
                marginEnd = dp(12)
            }
        )
        heading.addView(
            TextView(this).apply {
                text = title
                textSize = 18f
                setTextColor(primaryText)
                typeface = android.graphics.Typeface.create(
                    "sans-serif-medium",
                    android.graphics.Typeface.NORMAL
                )
                includeFontPadding = false
            },
            LinearLayout.LayoutParams(0, dp(38), 1f)
        )
        val valueLabel = TextView(this).apply {
            text = "$initialValue%"
            textSize = 15f
            setTextColor(primaryText)
            gravity = Gravity.CENTER
            includeFontPadding = false
            background = rounded(toolbarPillColor(), 99)
            setPadding(dp(14), dp(8), dp(14), dp(8))
        }
        heading.addView(valueLabel, LinearLayout.LayoutParams(-2, dp(34)))
        card.addView(heading)

        var selectedZoom = initialValue.coerceIn(50, 200)
        val inactiveTrack = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = if (dark) Color.rgb(72, 74, 78) else Color.rgb(224, 226, 230)
            strokeWidth = dp(4).toFloat()
            strokeCap = Paint.Cap.ROUND
        }
        val activeTrack = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = accent
            strokeWidth = dp(4).toFloat()
            strokeCap = Paint.Cap.ROUND
        }
        val haloPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = (accent and 0x00FFFFFF) or 0x26000000 }
        val thumbPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = accent }
        val slider = object : View(this) {
            private fun xForValue(value: Int, left: Float, right: Float): Float =
                left + (value - 50) / 150f * (right - left)

            private fun updateFromX(x: Float) {
                val left = dp(14).toFloat()
                val right = (width - dp(14)).toFloat().coerceAtLeast(left + 1f)
                val ratio = ((x - left) / (right - left)).coerceIn(0f, 1f)
                val raw = 50 + ratio * 150f
                val next = (((raw / 5f).roundToInt()) * 5).coerceIn(50, 200)
                if (next != selectedZoom) {
                    selectedZoom = next
                    valueLabel.text = "$next%"
                    invalidate()
                    if (pageScale) {
                        pageZoomPercent = next
                        applyPageZoomToCurrentPage()
                    } else {
                        textSizePercent = next
                        webView.settings.textZoom = next
                    }
                }
            }

            override fun onDraw(canvas: Canvas) {
                super.onDraw(canvas)
                val left = dp(14).toFloat()
                val right = (width - dp(14)).toFloat().coerceAtLeast(left + 1f)
                val centerY = height / 2f
                val thumbX = xForValue(selectedZoom, left, right)
                canvas.drawLine(left, centerY, right, centerY, inactiveTrack)
                canvas.drawLine(left, centerY, thumbX, centerY, activeTrack)
                canvas.drawCircle(thumbX, centerY, dp(13).toFloat(), haloPaint)
                canvas.drawCircle(thumbX, centerY, dp(7).toFloat(), thumbPaint)
            }

            override fun onTouchEvent(event: MotionEvent): Boolean {
                when (event.actionMasked) {
                    MotionEvent.ACTION_DOWN -> {
                        parent?.requestDisallowInterceptTouchEvent(true)
                        updateFromX(event.x)
                        return true
                    }
                    MotionEvent.ACTION_MOVE -> {
                        updateFromX(event.x)
                        return true
                    }
                    MotionEvent.ACTION_UP -> {
                        updateFromX(event.x)
                        performClick()
                        parent?.requestDisallowInterceptTouchEvent(false)
                        return true
                    }
                    MotionEvent.ACTION_CANCEL -> {
                        parent?.requestDisallowInterceptTouchEvent(false)
                        return true
                    }
                }
                return true
            }

            override fun performClick(): Boolean {
                super.performClick()
                return true
            }
        }.apply {
            contentDescription = title
            isFocusable = true
            isClickable = true
        }
        card.addView(slider, LinearLayout.LayoutParams(-1, dp(54)).apply {
            topMargin = dp(10)
        })

        val rangeLabels = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        rangeLabels.addView(
            TextView(this).apply {
                text = "50%"
                textSize = 12f
                setTextColor(secondaryText)
                includeFontPadding = false
            },
            LinearLayout.LayoutParams(0, dp(22), 1f)
        )
        rangeLabels.addView(
            TextView(this).apply {
                text = "200%"
                textSize = 12f
                setTextColor(secondaryText)
                gravity = Gravity.END
                includeFontPadding = false
            },
            LinearLayout.LayoutParams(0, dp(22), 1f)
        )
        card.addView(rangeLabels)
        showOrbitBottomSheet(card)
    }

    private fun applyPageZoomToCurrentPage() {
        if (!::webView.isInitialized || webView.url.isNullOrBlank()) return

        val target = pageZoomPercent.coerceIn(50, 200)
        val previouslyApplied = appliedPageZoomPercent.coerceIn(50, 200)
        if (target == previouslyApplied) return

        val pageAtRequest = webView.url
        val requestId = ++pageZoomRequestId

        // Sites frequently lock their viewport to 1x. Remove only the zoom
        // restrictions (not width or initial-scale), then apply native WebView
        // zoom after the viewport has been updated and laid out.
        val enableViewportZoom = """(function(){
            try {
              var viewport = document.querySelector('meta[name="viewport"]');
              if (!viewport) {
                viewport = document.createElement('meta');
                viewport.name = 'viewport';
                viewport.content = 'width=device-width, initial-scale=1';
                (document.head || document.documentElement).appendChild(viewport);
              }
              var parts = String(viewport.content || 'width=device-width, initial-scale=1')
                .split(',').map(function(part){return part.trim();})
                .filter(function(part){return !/^(user-scalable|minimum-scale|maximum-scale)\s*=/i.test(part);});
              parts.push('user-scalable=yes', 'minimum-scale=0.5', 'maximum-scale=4');
              viewport.content = parts.join(', ');
              return true;
            } catch (_) { return false; }
        })();"""

        webView.evaluateJavascript(enableViewportZoom) {
            if (isFinishing || isDestroyed || !::webView.isInitialized) return@evaluateJavascript
            if (requestId != pageZoomRequestId || webView.url != pageAtRequest) return@evaluateJavascript

            val currentTarget = pageZoomPercent.coerceIn(50, 200)
            val currentApplied = appliedPageZoomPercent.coerceIn(50, 200)
            if (currentTarget == currentApplied) return@evaluateJavascript

            val factor = currentTarget.toFloat() / currentApplied.toFloat()
            runCatching {
                webView.zoomBy(factor.coerceIn(0.01f, 100f))
                appliedPageZoomPercent = currentTarget
            }
        }
    }

    private fun statusBarInsetPx(): Int {
        val insets = ViewCompat.getRootWindowInsets(root)
        return insets?.getInsets(WindowInsetsCompat.Type.statusBars())?.top ?: dp(24)
    }

    private fun navigationBarInsetPx(): Int {
        val insets = ViewCompat.getRootWindowInsets(root)
        return insets?.getInsets(WindowInsetsCompat.Type.navigationBars())?.bottom ?: 0
    }

    private fun printPage() {
        try {
            val manager = getSystemService(Context.PRINT_SERVICE) as PrintManager
            val adapter = webView.createPrintDocumentAdapter(
                "BrowseIt - ${hostOf(currentUrl)}"
            )
            manager.print("BrowseIt", adapter, PrintAttributes.Builder().build())
        } catch (_: Exception) {
            showBrowserSnackbar(menuText("printError", "Could not print this page."))
        }
    }

    private fun showSiteInfo() {
        val host = hostOf(currentUrl)
        val pageUri = runCatching { Uri.parse(currentUrl) }.getOrNull()
        val origin = pageUri?.let { uri ->
            val scheme = uri.scheme?.lowercase(Locale.ROOT)
            val authority = uri.encodedAuthority
            if (!scheme.isNullOrBlank() && !authority.isNullOrBlank()) "$scheme://$authority" else null
        }?.trimEnd('/')
        val performanceText = latestPageMetrics?.asReadableText()
            ?.let { "\n\nPerformance\n$it" }
            .orEmpty()
        val panel = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(0, 0, 0, dp(4))
        }
        panel.addView(TextView(this).apply {
            text = "${currentTitle.ifBlank { host }}\n\n$currentUrl$performanceText"
            setTextColor(secondaryText)
            textSize = 13f
            includeFontPadding = false
            setLineSpacing(dp(3).toFloat(), 1f)
        }, LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(12) })
        if (!incognito && origin != null && pageUri?.scheme in listOf("http", "https")) {
            val reset = TextView(this).apply {
                text = localizedBrowserText(
                    "Limpar permissões e armazenamento deste site",
                    "Clear this site's permissions and storage",
                )
                setTextColor(accent)
                textSize = 14f
                typeface = android.graphics.Typeface.create("sans-serif-medium", android.graphics.Typeface.NORMAL)
                gravity = Gravity.CENTER_VERTICAL
                minHeight = dp(46)
                setPadding(dp(4), dp(8), dp(4), dp(8))
                isClickable = true
                isFocusable = true
                setOnClickListener {
                    clearSitePermissionsAndStorage(origin)
                    text = localizedBrowserText(
                        "Permissões e armazenamento removidos",
                        "Permissions and storage cleared",
                    )
                    isEnabled = false
                    alpha = .65f
                    showBrowserSnackbar(localizedBrowserText(
                        "Dados locais e permissões deste site foram limpos.",
                        "This site's local data and permissions were cleared.",
                    ))
                }
            }
            panel.addView(reset, LinearLayout.LayoutParams(-1, -2))
        }
        val dialog = orbitDialogBuilder()
            .setTitle(menuText("siteInfo", "Site information"))
            .setView(panel)
            .setPositiveButton(menuText("close", "Close"), null)
            .create()
        dialog.show()
        applyModalNavigationBar(dialog, browserModalSurface())
        applyLooplyDialogDim(dialog)
    }

    private fun clearSitePermissionsAndStorage(origin: String) {
        if (incognito) return
        val keys = listOf(
            originPermissionKey("media", origin),
            originPermissionKey("location", origin),
        )
        sitePermissionPrefs.edit().also { editor ->
            keys.forEach(editor::remove)
        }.apply()
        runCatching { GeolocationPermissions.getInstance().clear(origin) }
        runCatching { WebStorage.getInstance().deleteOrigin(origin) }
    }

    private fun copyAddress() {
        copyText(currentUrl)
    }

    private fun copyText(value: String) {
        val clipboard = getSystemService(CLIPBOARD_SERVICE) as android.content.ClipboardManager
        clipboard.setPrimaryClip(
            android.content.ClipData.newPlainText("BrowseIt", value)
        )
        showBrowserSnackbar(menuText("copied", "Copied"))
    }

    private fun shareAddress() {
        shareText(currentUrl)
    }

    private fun shareText(value: String) {
        val send = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, value)
        }

        startActivity(Intent.createChooser(send, menuText("share", "Share link")))
    }

    private fun copyCleanCurrentUrl() {
        val uri = runCatching { Uri.parse(currentUrl) }.getOrNull() ?: return
        val trackingKeys = setOf("fbclid", "gclid", "dclid", "_ga", "_gl", "mc_cid", "mc_eid", "ref", "ref_src", "source")
        val builder = uri.buildUpon().clearQuery()
        uri.queryParameterNames.forEach { key ->
            val normalized = key.lowercase(Locale.ROOT)
            if (normalized.startsWith("utm_") || normalized in trackingKeys) return@forEach
            uri.getQueryParameters(key).forEach { value -> builder.appendQueryParameter(key, value) }
        }
        copyText(builder.build().toString())
    }

    private fun showReaderMode() {
        val extractor = """
            (() => {
              const candidates = Array.from(document.querySelectorAll('article,main,[role="main"]'));
              const root = candidates.sort((a,b) => (b.innerText || '').length - (a.innerText || '').length)[0] || document.body;
              if (!root) return JSON.stringify({title:document.title || '',text:''});
              const clone = root.cloneNode(true);
              clone.querySelectorAll('script,style,nav,header,footer,form,button,iframe,video,audio,[hidden],[aria-hidden="true"]').forEach(n => n.remove());
              const text = (clone.innerText || clone.textContent || '').replace(/\n{3,}/g,'\n\n').trim();
              return JSON.stringify({title:document.title || '',text:text.slice(0,60000)});
            })();
        """.trimIndent()
        webView.evaluateJavascript(extractor) { raw ->
            val payload = runCatching {
                val encoded = org.json.JSONTokener(raw ?: "null").nextValue() as? String
                encoded?.let(::JSONObject)
            }.getOrNull()
            val article = payload?.optString("text").orEmpty()
            if (article.isBlank()) {
                showBrowserSnackbar(localizedBrowserText("Não foi possível extrair o texto principal.", "Could not extract the main text."))
                return@evaluateJavascript
            }
            val title = payload?.optString("title")?.takeIf { it.isNotBlank() } ?: hostOf(currentUrl)
            val content = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                setPadding(dp(20), dp(18), dp(20), dp(20))
                background = rounded(pageBg, 24)
            }
            content.addView(TextView(this).apply {
                text = title
                textSize = 20f
                typeface = android.graphics.Typeface.DEFAULT_BOLD
                setTextColor(primaryText)
            }, LinearLayout.LayoutParams(-1, -2))
            content.addView(TextView(this).apply {
                text = hostOf(currentUrl)
                textSize = 12f
                setTextColor(secondaryText)
                setPadding(0, dp(4), 0, dp(14))
            }, LinearLayout.LayoutParams(-1, -2))
            val body = TextView(this).apply {
                text = article
                textSize = 16f
                setTextColor(primaryText)
                setLineSpacing(dp(4).toFloat(), 1f)
                setTextIsSelectable(true)
            }
            content.addView(ScrollView(this).apply {
                overScrollMode = View.OVER_SCROLL_NEVER
                addView(body, ViewGroup.LayoutParams(-1, -2))
            }, LinearLayout.LayoutParams(-1, dp(500)))
            showOrbitBottomSheet(content)
        }
    }

    private fun startDownload(
        url: String,
        userAgent: String?,
        contentDisposition: String?,
        mimeType: String?
    ) {
        try {
            val uri = Uri.parse(url)
            if (uri.scheme != "http" && uri.scheme != "https") {
                showBrowserSnackbar("Este tipo de transferência não pode ser enviado para a lista da aplicação.", long = true)
                return
            }
            val filename = android.webkit.URLUtil.guessFileName(url, contentDisposition, mimeType)
            val resolvedMime = mimeType ?: URLConnection.guessContentTypeFromName(filename)
            val headers = hashMapOf<String, String>()
            headers["User-Agent"] = userAgent ?: webView.settings.userAgentString
            headers["Referer"] = currentUrl
            CookieManager.getInstance().getCookie(url)?.takeIf { it.isNotBlank() }?.let {
                headers["Cookie"] = it
            }
            MainActivity.notifyNativeDownloadRequested(
                url = url,
                filename = filename,
                mimeType = resolvedMime,
                headers = headers,
            )
            showBrowserSnackbar(menuText("downloadReceived", "Download added to Downloads"))
        } catch (_: Exception) {
            showBrowserSnackbar(menuText("downloadFailed", "Download failed"))
        }
    }

    private fun openExternalUri(uri: Uri): Boolean {
        val scheme = uri.scheme?.lowercase(Locale.ROOT) ?: return true

        if (scheme == "http" || scheme == "https") return false

        return try {
            startActivity(Intent(Intent.ACTION_VIEW, uri))
            true
        } catch (_: Exception) {
            showBrowserSnackbar("Não existe uma aplicação compatível para abrir esta ligação.")
            true
        }
    }


    private fun showNativeInformationDialog(title: String, message: String) {
        OrbitDialogBuilder()
            .setTitle(title)
            .setMessage(message)
            .setPositiveButton(menuText("close", "Close"), null)
            .show()
    }

    private fun isPassiveMediaRequest(request: WebResourceRequest?): Boolean {
        if (request == null) return false
        val destination = request.requestHeaders.entries
            .firstOrNull { it.key.equals("Sec-Fetch-Dest", ignoreCase = true) }
            ?.value?.lowercase(Locale.ROOT).orEmpty()
        if (destination in setOf("image", "video", "audio", "track", "font")) return true
        val accept = request.requestHeaders.entries
            .firstOrNull { it.key.equals("Accept", ignoreCase = true) }
            ?.value?.lowercase(Locale.ROOT).orEmpty()
        return accept.startsWith("image/") || accept.startsWith("font/") ||
            accept.contains("video/") || accept.contains("audio/")
    }

    private fun isBlocked(uri: Uri, request: WebResourceRequest? = null): Boolean {
        val host = uri.host?.lowercase(Locale.ROOT)?.trimEnd('.') ?: return false

        // Explicit EasyList/EasyPrivacy rules remain authoritative for all
        // resource types. Heuristic host/path filters are not applied to
        // passive media: legitimate CDN images often contain ad-like labels.
        if (adBlockRules.shouldBlock(uri, currentUrl, request)) return true
        if (isPassiveMediaRequest(request)) return false

        if (blockedDomains.any { host == it || host.endsWith(".$it") }) return true
        val labels = host.split('.').flatMap { it.split('-') }
        if (labels.any { it in blockedHostLabels }) return true
        return adPathPattern.containsMatchIn(uri.encodedPath.orEmpty())
    }

    private fun recordBlockedRequest() {
        if (incognito) return

        try {
            val raw = prefs.getString(PREF_ADBLOCK_STATS, "{}") ?: "{}"
            val json = org.json.JSONObject(raw)

            val day = java.text.SimpleDateFormat(
                "yyyy-MM-dd",
                Locale.US
            ).format(java.util.Date())

            json.put(day, json.optInt(day, 0) + 1)

            prefs.edit()
                .putString(PREF_ADBLOCK_STATS, json.toString())
                .apply()
        } catch (_: Exception) {
        }
    }

    private fun refreshTitle() {
        if (!::titleView.isInitialized) return

        val fallback = runCatching {
            val uri = Uri.parse(currentUrl)
            uri.host?.removePrefix("www.")?.ifBlank { currentUrl } ?: currentUrl
        }.getOrDefault(currentUrl)

        titleView.text = currentTitle.trim().ifBlank { fallback.ifBlank { "BrowseIt" } }
    }

    private fun updateToolbarColors() {
        val adaptive =
            prefs.getBoolean(PREF_ADAPTIVE_TOOLBAR, false) && !incognito

        if (!adaptive) {
            pageToolbarColor = null
            if (::toolbar.isInitialized) toolbar.setBackgroundColor(toolbarBg)
            if (::appBarContainer.isInitialized) appBarContainer.setBackgroundColor(toolbarBg)
            if (::titlePill.isInitialized) titlePill.background = rounded(toolbarPillColor(), 10)
            if (::titleView.isInitialized) titleView.setTextColor(toolbarText())
            tintTabCountButton(toolbarText())
            tintNewTabButton(toolbarText())
            tintMenuOptionsButton(toolbarText())
            tintHomeButton(toolbarText())
            applySystemBars()
            return
        }

        tintHomeButton(toolbarText())
        webView.evaluateJavascript(
            """
            (() => {
                const meta = document.querySelector('meta[name="theme-color"]');
                if (meta && meta.content) return meta.content;

                const body = document.body
                    ? getComputedStyle(document.body).backgroundColor
                    : '';

                if (body && body !== 'transparent' &&
                    body !== 'rgba(0, 0, 0, 0)') {
                    return body;
                }

                return '';
            })();
            """.trimIndent()
        ) { value ->
            val parsed = parseCssColor(value?.trim('"'))

            if (parsed != null) {
                pageToolbarColor = parsed
                applySystemBars()
                toolbar.setBackgroundColor(toolbarBg)
                appBarContainer.setBackgroundColor(toolbarBg)
                titlePill.background = rounded(toolbarPillColor(), 10)

                titleView.setTextColor(toolbarText())
                tintTabCountButton(toolbarText())
                tintNewTabButton(toolbarText())
                tintMenuOptionsButton(toolbarText())
                tintHomeButton(toolbarText())
            }
        }
    }

    private fun tintHomeButton(color: Int) {
        if (!::homeButtonIcon.isInitialized) return
        val topDrawable = homeButtonIcon.compoundDrawables[1] ?: return
        val tinted = topDrawable.mutate().apply {
            // Use Drawable tint rather than TextView text tint: the Solar home
            // symbol is an SVG-backed Drawable attached as a compound drawable.
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                setTint(color)
            } else {
                setColorFilter(color, PorterDuff.Mode.SRC_IN)
            }
        }
        homeButtonIcon.setCompoundDrawables(null, tinted, null, null)
        homeButtonIcon.invalidate()
    }

    private fun parseCssColor(value: String?): Int? {
        if (value.isNullOrBlank() || value == "null") return null

        try {
            return Color.parseColor(value)
        } catch (_: Exception) {
        }

        val match = Regex(
            "rgba?\\(\\s*(\\d{1,3})\\s*,\\s*(\\d{1,3})\\s*,\\s*(\\d{1,3})"
        ).find(value) ?: return null

        val red = match.groupValues[1].toIntOrNull()?.coerceIn(0, 255) ?: return null
        val green = match.groupValues[2].toIntOrNull()?.coerceIn(0, 255) ?: return null
        val blue = match.groupValues[3].toIntOrNull()?.coerceIn(0, 255) ?: return null

        return Color.rgb(red, green, blue)
    }

    private fun toolbarText(): Int {
        val color = toolbarBg

        val luminance = (
            0.2126 * Color.red(color) +
                0.7152 * Color.green(color) +
                0.0722 * Color.blue(color)
            ) / 255.0

        return if (luminance > .55) {
            Color.rgb(32, 33, 36)
        } else {
            Color.rgb(245, 245, 245)
        }
    }

    private fun toolbarPillColor(): Int {
        // Mesmos tokens de pillColor() do Flutter: #F0F1F3 no claro,
        // #262728 no escuro e #262626 no AMOLED. Só o modo adaptativo
        // do navegador mistura a cor declarada pelo próprio site.
        val base = pageToolbarColor ?: return when {
            !dark -> Color.rgb(240, 241, 243)
            pureBlack -> Color.rgb(38, 38, 38)
            else -> Color.rgb(38, 39, 40)
        }
        val neutral = if (isLight(base)) Color.BLACK else Color.WHITE
        val fraction = if (isLight(base)) .055f else .12f
        return blendColor(base, neutral, fraction)
    }

    private fun blendColor(from: Int, to: Int, amount: Float): Int {
        val t = amount.coerceIn(0f, 1f)
        val inverse = 1f - t
        return Color.rgb(
            (Color.red(from) * inverse + Color.red(to) * t).roundToInt().coerceIn(0, 255),
            (Color.green(from) * inverse + Color.green(to) * t).roundToInt().coerceIn(0, 255),
            (Color.blue(from) * inverse + Color.blue(to) * t).roundToInt().coerceIn(0, 255),
        )
    }

    private fun applySystemBars() {
        val status = toolbarBg

        window.statusBarColor = status
        window.navigationBarColor = pageBg

        val controller = WindowInsetsControllerCompat(window, root)
        controller.isAppearanceLightStatusBars = isLight(status)
        controller.isAppearanceLightNavigationBars = !dark

        if (Build.VERSION.SDK_INT >= 28) window.navigationBarDividerColor = pageBg
        if (Build.VERSION.SDK_INT >= 29) {
            window.isNavigationBarContrastEnforced = false
            window.isStatusBarContrastEnforced = false
        }
    }

    private fun isLight(color: Int): Boolean {
        val luminance = (
            0.2126 * Color.red(color) +
                0.7152 * Color.green(color) +
                0.0722 * Color.blue(color)
            ) / 255.0

        return luminance > .55
    }

    private fun hideToolbar(hide: Boolean) {
        if (previewOnly || !::appBarContainer.isInitialized) return
        // Não cancelar/reiniciar a animação se a direção pedida já está ativa.
        if (toolbarHidden == hide) return

        toolbarHidden = hide
        toolbarScrollFreezeUntilMs = SystemClock.uptimeMillis() + 330L
        lastScrollDirection = 0
        accumulatedScrollDelta = 0
        reverseScrollDelta = 0
        appBarAnimator?.removeAllListeners()
        appBarAnimator?.cancel()
        appBarContainer.animate().cancel()

        val targetHeight = if (hide) 0 else dp(58)
        val currentHeight = appBarContainer.layoutParams.height
            .takeIf { it >= 0 } ?: appBarContainer.height

        if (hide && currentHeight <= 0) {
            appBarContainer.visibility = View.GONE
            return
        }

        if (!hide) {
            appBarContainer.visibility = View.VISIBLE
            if (currentHeight <= 0) {
                appBarContainer.layoutParams = appBarContainer.layoutParams.apply {
                    height = 0
                }
            }
        }

        val startHeight = appBarContainer.layoutParams.height
            .takeIf { it >= 0 } ?: appBarContainer.height
        appBarAnimator = ValueAnimator.ofInt(startHeight, targetHeight).apply {
            duration = 220L
            interpolator = DecelerateInterpolator()
            addUpdateListener { animator ->
                val params = appBarContainer.layoutParams
                params.height = animator.animatedValue as Int
                appBarContainer.layoutParams = params
            }
            addListener(object : android.animation.AnimatorListenerAdapter() {
                override fun onAnimationEnd(animation: android.animation.Animator) {
                    toolbarScrollFreezeUntilMs = SystemClock.uptimeMillis() + 110L
                    lastScrollDirection = 0
                    accumulatedScrollDelta = 0
                    reverseScrollDelta = 0
                    if (toolbarHidden) {
                        appBarContainer.visibility = View.GONE
                    } else {
                        appBarContainer.visibility = View.VISIBLE
                        appBarContainer.layoutParams = appBarContainer.layoutParams.apply {
                            height = dp(58)
                        }
                    }
                }
            })
            start()
        }
    }

    private fun hideCustomView() {
        val view = customView ?: return

        (view.parent as? ViewGroup)?.removeView(view)

        customView = null
        customViewCallback?.onCustomViewHidden()
        customViewCallback = null

        toolbar.visibility = View.VISIBLE
        toolbarHidden = false
        appBarAnimator?.removeAllListeners()
        appBarAnimator?.cancel()
        appBarContainer.visibility = View.VISIBLE
        appBarContainer.layoutParams = appBarContainer.layoutParams.apply {
            height = dp(58)
        }

        if (webView.parent == null) {
            swipeRefreshLayout.addView(webView, ViewGroup.LayoutParams(-1, -1))
        }
        if (swipeRefreshLayout.parent == null) {
            root.addView(swipeRefreshLayout, LinearLayout.LayoutParams(-1, 0, 1f))
        }

        window.decorView.systemUiVisibility = View.SYSTEM_UI_FLAG_VISIBLE
        applySystemBars()
    }

    private fun finishToFlutter(action: String, newUrl: String? = null) {
        if (showingInternalErrorPage) {
            if (action == "home") {
                closeBrowserAfterEmptyErrorHistory()
                return
            }
            // Never retain/persist an internal HTML error document as a tab.
            discardCurrentNativeTabState = true
            tabStateKey()?.let { key -> tabStatePrefs.edit().remove(key).apply() }
            releaseRetainedActivity(this)
            retainedForFlutter = false
            suspendingToFlutter = false
        }
        if (isExternalEntry) {
            finish()
            overridePendingTransition(0, 0)
            return
        }
        // Keep the native Activity/WebView alive while the tabs grid is shown.
        // Reopening an existing tab then brings this same Activity forward
        // instead of recreating the WebView and replaying the last URL.
        if ((action == "home" || action == "tabs" || action == "search" || action == "settings") && canRetainLiveSession()) {
            suspendLiveBrowserToFlutter(action)
            return
        }
        if (isFinishingWithResult) return
        isFinishingWithResult = true
        persistTabState()

        if (incognito || previewOnly || !::webView.isInitialized) {
            completeFinishToFlutter(action, newUrl, null, null)
            return
        }

        captureCurrentScreen { pageThumbnail, fullScreenshot ->
            if (isFinishing) return@captureCurrentScreen
            completeFinishToFlutter(
                action,
                newUrl,
                pageThumbnail,
                if (action == "tabs" || action == "home") fullScreenshot else null,
            )
        }
    }

    private fun canRetainLiveSession(): Boolean =
        !isExternalEntry && !incognito && !previewOnly &&
            tabId.isNotBlank() &&
            !isFinishing && !isFinishingWithResult && ::webView.isInitialized

    /**
     * Brings Flutter's existing MainActivity to the foreground without
     * finishing this Activity. The same WebView/DOM/JS state stays alive in
     * the task back stack and is resumed when the same tab is opened again.
     */
    private fun suspendLiveBrowserToFlutter(returnAction: String) {
        if (retainedForFlutter || suspendingToFlutter || isFinishing || isFinishingWithResult) return
        suspendingToFlutter = true
        persistTabState()

        fun continueToFlutter(thumbnail: ByteArray?, screenshot: ByteArray?) {
            if (isFinishing) return
            val payload = hashMapOf<String, Any?>(
                "url" to currentUrl,
                "title" to currentTitle,
                "tabId" to tabId,
                "instanceId" to browserInstanceId,
                "action" to returnAction,
                "thumbnail" to thumbnail,
                "transitionScreenshot" to screenshot,
            )
            setResult(Activity.RESULT_OK, Intent().putExtra(RESULT_INSTANCE_ID, browserInstanceId))
            retainedForFlutter = true
            retainLiveActivity(this)
            try {
                // Keep the exact Activity/WebView below the Flutter shell. The
                // DOM, history, scroll position and running page stay alive.
                startActivity(
                    Intent(this, MainActivity::class.java).apply {
                        addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                        putExtra(EXTRA_SETTINGS_RETURN_ANIMATION, returnAction == "settings")
                    }
                )
                if (returnAction == "settings") {
                    overridePendingTransition(R.anim.browser_settings_enter, R.anim.browser_settings_exit)
                } else {
                    // Search owns its original Flutter overlay animation. Avoid
                    // both a platform transition and a screenshot-capture pause.
                    overridePendingTransition(0, 0)
                }
                MainActivity.completeRetainedOrbitBrowser(payload)
            } catch (_: Exception) {
                retainedForFlutter = false
                suspendingToFlutter = false
                releaseRetainedActivity(this)
                completeFinishToFlutter("home", null, thumbnail, screenshot)
            }
        }

        if (returnAction == "search" || returnAction == "settings") {
            // Neither route displays a browser thumbnail. Deliver immediately
            // so the Flutter search/settings transition starts without waiting
            // for PixelCopy of the live WebView.
            continueToFlutter(null, null)
        } else {
            captureCurrentScreen { thumbnail, screenshot ->
                continueToFlutter(thumbnail, screenshot)
            }
        }
    }

    private fun completeFinishToFlutter(
        action: String,
        newUrl: String?,
        pageThumbnail: ByteArray?,
        fullScreenshot: ByteArray?,
    ) {
        val output = Intent().apply {
            putExtra(RESULT_URL, currentUrl)
            putExtra(RESULT_TITLE, currentTitle)
            putExtra(RESULT_TAB_ID, tabId)
            putExtra(RESULT_INSTANCE_ID, browserInstanceId)
            putExtra(RESULT_ACTION, action)
            if (newUrl != null) putExtra(RESULT_NEW_URL, newUrl)
            pageThumbnail?.let { putExtra(RESULT_THUMBNAIL, it) }
            fullScreenshot?.let { putExtra(RESULT_TRANSITION_SCREENSHOT, it) }
        }

        setResult(Activity.RESULT_OK, output)
        finish()
        // No platform slide/fade on browser close. The Flutter shell runs the
        // shared-element Container Transform after receiving this result.
        overridePendingTransition(0, 0)
    }

    /** Captura a janela já composta (incluindo WebView) e faz fallback para
     * View.draw caso PixelCopy não esteja disponível ou o fabricante falhe. */
    private fun captureCurrentScreen(onCaptured: (ByteArray?, ByteArray?) -> Unit) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            onCaptured(takeThumbnail(), takeBrowserTransitionScreenshot())
            return
        }

        val decor = window.decorView
        val width = decor.width.coerceAtLeast(1)
        val height = decor.height.coerceAtLeast(1)
        val bitmap = try {
            Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        } catch (_: Exception) {
            onCaptured(takeThumbnail(), takeBrowserTransitionScreenshot())
            return
        }
        val handler = Handler(Looper.getMainLooper())
        var completed = false

        fun fallback() {
            if (completed) return
            completed = true
            runCatching { bitmap.recycle() }
            onCaptured(takeThumbnail(), takeBrowserTransitionScreenshot())
        }

        val timeout = Runnable { fallback() }
        handler.postDelayed(timeout, 450L)
        try {
            PixelCopy.request(window, bitmap, { result ->
                if (completed) {
                    runCatching { bitmap.recycle() }
                    return@request
                }
                completed = true
                handler.removeCallbacks(timeout)

                if (result != PixelCopy.SUCCESS) {
                    runCatching { bitmap.recycle() }
                    onCaptured(takeThumbnail(), takeBrowserTransitionScreenshot())
                    return@request
                }

                val full = encodeScreenshot(bitmap, 72)
                val location = IntArray(2)
                webView.getLocationInWindow(location)
                val left = location[0].coerceIn(0, bitmap.width - 1)
                val top = location[1].coerceIn(0, bitmap.height - 1)
                val right = (left + webView.width).coerceIn(left + 1, bitmap.width)
                val bottom = (top + webView.height).coerceIn(top + 1, bitmap.height)
                val page = try {
                    Bitmap.createBitmap(bitmap, left, top, right - left, bottom - top)
                } catch (_: Exception) {
                    null
                }
                val pageBytes = page?.let { encodeScreenshot(it, 68) }
                page?.recycle()
                bitmap.recycle()
                onCaptured(pageBytes ?: takeThumbnail(), full ?: takeBrowserTransitionScreenshot())
            }, handler)
        } catch (_: Exception) {
            handler.removeCallbacks(timeout)
            fallback()
        }
    }

    private fun encodeScreenshot(bitmap: Bitmap, quality: Int): ByteArray? {
        return try {
            ByteArrayOutputStream().use { stream ->
                if (bitmap.compress(Bitmap.CompressFormat.JPEG, quality, stream)) {
                    stream.toByteArray()
                } else null
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun tabStateKey(): String? {
        if (tabId.isBlank() || incognito || previewOnly) return null

        val safeId = tabId
            .replace(Regex("[^A-Za-z0-9_-]"), "_")
            .take(100)

        return "tab_$safeId"
    }

    private fun restoreTabState(): Boolean {
        val key = tabStateKey() ?: return false
        val encoded = tabStatePrefs.getString(key, null) ?: return false

        if (encoded.isBlank() || encoded.length > MAX_TAB_STATE_CHARS) {
            return false
        }

        val bytes = try {
            Base64.decode(encoded, Base64.NO_WRAP)
        } catch (_: Exception) {
            return false
        }

        val parcel = Parcel.obtain()

        return try {
            parcel.unmarshall(bytes, 0, bytes.size)
            parcel.setDataPosition(0)

            val state = parcel.readBundle(javaClass.classLoader) ?: return false
            state.classLoader = javaClass.classLoader

            if (webView.restoreState(state) == null) return false
            pendingRestoredScrollX = state.getInt(STATE_SCROLL_X, 0)
            pendingRestoredScrollY = state.getInt(STATE_SCROLL_Y, 0)

            currentUrl = state.getString(STATE_URL) ?: webView.url ?: currentUrl
            currentTitle = state.getString(STATE_TITLE) ?: webView.title ?: currentTitle

            true
        } catch (_: Exception) {
            false
        } finally {
            parcel.recycle()
        }
    }

    private fun persistTabState() {
        val key = tabStateKey() ?: return
        if (discardCurrentNativeTabState || showingInternalErrorPage) {
            // An internal HTML error page is never a restorable browser tab.
            tabStatePrefs.edit().remove(key).apply()
            return
        }

        if (!::webView.isInitialized || webView.url.isNullOrBlank()) {
            return
        }

        val state = Bundle().apply {
            putString(STATE_URL, webView.url ?: currentUrl)
            putString(STATE_TITLE, webView.title ?: currentTitle)
            putInt(STATE_SCROLL_X, webView.scrollX)
            putInt(STATE_SCROLL_Y, webView.scrollY)
        }

        try {
            webView.saveState(state)

            val parcel = Parcel.obtain()

            try {
                parcel.writeBundle(state)

                val bytes = parcel.marshall()
                val encoded = Base64.encodeToString(bytes, Base64.NO_WRAP)

                if (encoded.length <= MAX_TAB_STATE_CHARS) {
                    tabStatePrefs.edit()
                        .putString(key, encoded)
                        .apply()
                }
            } finally {
                parcel.recycle()
            }
        } catch (_: Exception) {
            // A navegação continua mesmo se o WebView não conseguir
            // serializar a sessão.
        }
    }

    @Deprecated("Android WebView file picker callback")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == uploadFileRequestCode) {
            val callback = uploadFileCallback
            uploadFileCallback = null
            callback?.onReceiveValue(
                WebChromeClient.FileChooserParams.parseResult(resultCode, data),
            )
            return
        }
        if (requestCode == OFFLINE_PROJECT_REQUEST_CODE) {
            val uri = data?.data
            if (resultCode == Activity.RESULT_OK && uri != null) {
                runCatching {
                    val flags = data.flags and (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                    if (flags != 0) contentResolver.takePersistableUriPermission(uri, flags)
                }
                importOfflineProject(uri)
            }
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onPause() {
        persistTabState()
        // Keep the retained page running while Flutter Settings is layered over
        // this Activity. Pausing WebView at the start of the window transition
        // freezes its last frame and makes the slide look like a stopped tab.
        // Normal pauses (external apps, system dialogs) still pause the renderer.
        if (::webView.isInitialized && !retainedForFlutter && !suspendingToFlutter) {
            webView.onPause()
        }
        super.onPause()
    }

    override fun onDestroy() {
        pendingWebPermission?.let { runCatching { it.request.deny() } }
        pendingWebPermission = null
        pendingGeolocationPermission?.let {
            runCatching { it.callback.invoke(it.origin, false, false) }
        }
        pendingGeolocationPermission = null
        webPermissionDialog?.setOnDismissListener(null)
        webPermissionDialog?.dismiss()
        webPermissionDialog = null
        geolocationPermissionDialog?.setOnDismissListener(null)
        geolocationPermissionDialog?.dismiss()
        geolocationPermissionDialog = null
        pullRefreshProbeTimeout?.let { pullRefreshGuardHandler.removeCallbacks(it) }
        pullRefreshProbeTimeout = null
        pullRefreshProbePending = false
        pullRefreshGestureActive = false
        releaseRetainedActivity(this)
        retainedForFlutter = false
        suspendingToFlutter = false
        uploadFileCallback?.onReceiveValue(null)
        uploadFileCallback = null
        progressAnimator?.cancel()
        progressAnimator = null
        if (incognito) {
            CookieManager.getInstance().setAcceptCookie(true)
        }

        if (::webView.isInitialized) {
            (webView.parent as? ViewGroup)?.removeView(webView)
            webView.stopLoading()
            webView.webChromeClient = null
            // webViewClient não é nulável neste WebView; um client vazio
            // evita callbacks na view já destacada sem violar o tipo.
            webView.webViewClient = object : WebViewClient() {}
            webView.destroy()
        }

        super.onDestroy()
    }

    private fun takeBrowserTransitionScreenshot(): ByteArray? {
        return try {
            val target = root
            val width = target.width.coerceAtLeast(1)
            val height = target.height.coerceAtLeast(1)
            val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
            target.draw(Canvas(bitmap))

            ByteArrayOutputStream().use { stream ->
                bitmap.compress(Bitmap.CompressFormat.JPEG, 72, stream)
                bitmap.recycle()
                stream.toByteArray()
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun takeThumbnail(): ByteArray? {
        return try {
            val bitmap = Bitmap.createBitmap(
                webView.width.coerceAtLeast(1),
                webView.height.coerceAtLeast(1),
                Bitmap.Config.ARGB_8888
            )

            webView.draw(Canvas(bitmap))

            ByteArrayOutputStream().use { stream ->
                bitmap.compress(Bitmap.CompressFormat.JPEG, 68, stream)
                bitmap.recycle()
                stream.toByteArray()
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun hostOf(url: String): String {
        return Uri.parse(url).host ?: url
    }

    private fun rounded(color: Int, radiusDp: Int): GradientDrawable {
        return GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = dp(radiusDp).toFloat()
            setColor(color)
        }
    }

    private fun selectableBackground(): android.graphics.drawable.Drawable? {
        return android.util.TypedValue().let { value ->
            theme.resolveAttribute(
                android.R.attr.selectableItemBackground,
                value,
                true
            )

            if (value.resourceId != 0) {
                getDrawable(value.resourceId)
            } else {
                null
            }
        }
    }

    private fun dp(value: Int): Int {
        return (value * resources.displayMetrics.density).toInt()
    }
}
