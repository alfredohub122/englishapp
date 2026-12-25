package com.looply.browser.app

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Color
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.View
import android.webkit.JavascriptInterface
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import org.json.JSONObject

/**
 * Native Android WebView for BrowseIt AI.
 *
 * The HTML is local and trusted (android/app/src/main/assets/browseit_ai/index.html).
 * User prompts, AI calls, conversation persistence, and app navigation remain in Dart.
 */
class BrowseItAiWebViewFactory(
    private val messenger: BinaryMessenger
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {

    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        return BrowseItAiWebView(context, messenger, viewId, args)
    }
}

@SuppressLint("SetJavaScriptEnabled")
private class BrowseItAiWebView(
    context: Context,
    messenger: BinaryMessenger,
    viewId: Int,
    creationArgs: Any?
) : PlatformView {

    private val initialParams = creationArgs as? Map<*, *> ?: emptyMap<Any, Any>()
    private val initialDark = initialParams["isDark"] == true
    private val initialSafeTop = (initialParams["safeTop"] as? Number)?.toInt()?.coerceAtLeast(0) ?: 0
    private val initialSafeBottom = (initialParams["safeBottom"] as? Number)?.toInt()?.coerceAtLeast(0) ?: 0
    private val initialAccent = (initialParams["accent"] as? String)
        ?.takeIf { Regex("^#[0-9a-fA-F]{6}$").matches(it) } ?: if (initialDark) "#0095F6" else "#1A73E8"
    private val mainHandler = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(messenger, "browseit/ai_webview/$viewId")
    private var pageLoaded = false
    private var pageLoadFailed = false
    private var pendingState: String? = null
    private var disposed = false

    private val webView = WebView(context).apply {
        setBackgroundColor(if (initialDark) Color.rgb(15, 15, 15) else Color.WHITE)
        isFocusable = true
        isFocusableInTouchMode = true
        isVerticalScrollBarEnabled = false
        isHorizontalScrollBarEnabled = false
        overScrollMode = View.OVER_SCROLL_NEVER
        setLayerType(View.LAYER_TYPE_HARDWARE, null)

        settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            databaseEnabled = false
            cacheMode = WebSettings.LOAD_DEFAULT
            loadsImagesAutomatically = true
            blockNetworkImage = false
            useWideViewPort = true
            loadWithOverviewMode = true
            setSupportZoom(false)
            builtInZoomControls = false
            displayZoomControls = false
            javaScriptCanOpenWindowsAutomatically = false
            setSupportMultipleWindows(false)
            allowFileAccess = true // Needed only to load this app's own android_asset HTML.
            allowContentAccess = false
            allowFileAccessFromFileURLs = false
            allowUniversalAccessFromFileURLs = false
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                safeBrowsingEnabled = true
            }
        }

        addJavascriptInterface(AiJavascriptBridge(), "BrowseItNative")
        webChromeClient = WebChromeClient()
        webViewClient = object : WebViewClient() {
            override fun onPageFinished(view: WebView?, url: String?) {
                super.onPageFinished(view, url)
                if (url?.startsWith("file:///android_asset/browseit_ai/") == true) {
                    pageLoaded = true
                    pendingState?.let { renderJson -> evaluateRender(renderJson) }
                    pendingState = null
                    channel.invokeMethod(
                        "event",
                        JSONObject(mapOf("event" to "pageLoaded")).toString()
                    )
                }
            }

            override fun onReceivedError(
                view: WebView?,
                request: WebResourceRequest?,
                error: android.webkit.WebResourceError?
            ) {
                super.onReceivedError(view, request, error)
                if (request?.isForMainFrame == true && !pageLoaded) {
                    pageLoadFailed = true
                    channel.invokeMethod(
                        "event",
                        JSONObject(mapOf("event" to "loadError")).toString()
                    )
                }
            }

            @Suppress("DEPRECATION")
            override fun shouldOverrideUrlLoading(view: WebView?, url: String?): Boolean {
                return routeExternalUrl(url)
            }

            override fun shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?): Boolean {
                if (request == null || !request.isForMainFrame) return false
                return routeExternalUrl(request.url?.toString())
            }
        }
    }

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getLoadState" -> result.success(
                    mapOf("pageLoaded" to pageLoaded, "pageLoadFailed" to pageLoadFailed)
                )
                "render" -> {
                    val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                    val json = JSONObject(args).toString()
                    if (pageLoaded) {
                        evaluateRender(json) { result.success(null) }
                    } else {
                        pendingState = json
                        result.success(null)
                    }
                }
                "prepareDisplay" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        webView.postVisualStateCallback(
                            SystemClock.uptimeMillis(),
                            object : WebView.VisualStateCallback() {
                                override fun onComplete(requestId: Long) {
                                    if (!disposed) {
                                        channel.invokeMethod(
                                            "event",
                                            JSONObject(mapOf("event" to "ready")).toString()
                                        )
                                    }
                                    result.success(null)
                                }
                            }
                        )
                    } else {
                        webView.post {
                            if (!disposed) {
                                channel.invokeMethod(
                                    "event",
                                    JSONObject(mapOf("event" to "ready")).toString()
                                )
                            }
                            result.success(null)
                        }
                    }
                }
                "appendStreamChunk" -> {
                    val chunk = JSONObject.quote(call.arguments?.toString() ?: "")
                    mainHandler.post {
                        if (!disposed && pageLoaded) {
                            webView.evaluateJavascript("window.BrowseItAI&&window.BrowseItAI.appendStreamChunk($chunk);", null)
                        }
                    }
                    result.success(null)
                }
                "focus" -> {
                    webView.evaluateJavascript("window.BrowseItAI&&window.BrowseItAI.focus();", null)
                    result.success(null)
                }
                "setPrompt" -> {
                    val prompt = JSONObject.quote(call.arguments?.toString() ?: "")
                    webView.evaluateJavascript("window.BrowseItAI&&window.BrowseItAI.setPrompt($prompt);", null)
                    result.success(null)
                }
                "clearPrompt" -> {
                    webView.evaluateJavascript("window.BrowseItAI&&window.BrowseItAI.clearPrompt();", null)
                    result.success(null)
                }
                "openDrawer" -> {
                    webView.evaluateJavascript("window.BrowseItAI&&window.BrowseItAI.openDrawer();", null)
                    result.success(null)
                }
                "closeDrawer" -> {
                    webView.evaluateJavascript("window.BrowseItAI&&window.BrowseItAI.closeDrawer();", null)
                    result.success(null)
                }
                "toast" -> {
                    val message = JSONObject.quote(call.arguments?.toString() ?: "")
                    webView.evaluateJavascript("window.BrowseItAI&&window.BrowseItAI.toast($message);", null)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        val darkParam = if (initialDark) "1" else "0"
        webView.loadUrl(
            "file:///android_asset/browseit_ai/index.html?dark=$darkParam&top=$initialSafeTop&bottom=$initialSafeBottom&accent=${initialAccent.removePrefix("#")}"
        )
    }

    private fun evaluateRender(json: String, onComplete: (() -> Unit)? = null) {
        if (disposed) {
            onComplete?.invoke()
            return
        }
        webView.evaluateJavascript(
            "window.BrowseItAI&&window.BrowseItAI.render($json);"
        ) {
            onComplete?.invoke()
        }
    }

    private fun routeExternalUrl(rawUrl: String?): Boolean {
        val value = rawUrl ?: return true
        if (value.startsWith("file:///android_asset/browseit_ai/")) return false
        val uri = runCatching { android.net.Uri.parse(value) }.getOrNull() ?: return true
        if (uri.scheme == "https" || uri.scheme == "http") {
            channel.invokeMethod(
                "event",
                JSONObject(
                    mapOf(
                        "event" to "openUrl",
                        "url" to value,
                        "title" to (uri.host ?: value)
                    )
                ).toString()
            )
        }
        // Never allow javascript:, file:, intent:, or arbitrary schemes to navigate this WebView.
        return true
    }

    private inner class AiJavascriptBridge {
        @JavascriptInterface
        fun postMessage(message: String?) {
            val raw = message ?: return
            mainHandler.post {
                if (!disposed) channel.invokeMethod("event", raw)
            }
        }
    }

    override fun getView(): View = webView

    override fun dispose() {
        disposed = true
        channel.setMethodCallHandler(null)
        mainHandler.removeCallbacksAndMessages(null)
        runCatching {
            webView.removeJavascriptInterface("BrowseItNative")
            webView.stopLoading()
            webView.loadUrl("about:blank")
            webView.clearHistory()
            webView.removeAllViews()
            webView.destroy()
        }
    }
}
