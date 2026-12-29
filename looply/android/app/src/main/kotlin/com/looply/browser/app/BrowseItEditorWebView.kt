package com.looply.browser.app

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Color
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.View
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
import org.json.JSONTokener
import java.io.ByteArrayInputStream
import java.util.zip.GZIPInputStream

/** Native WebView host for the supplied BrowseIt document and spreadsheet editors. */
class BrowseItEditorWebViewFactory(
    private val messenger: BinaryMessenger,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        return BrowseItEditorWebView(context, messenger, viewId, args)
    }
}

@SuppressLint("SetJavaScriptEnabled")
private class BrowseItEditorWebView(
    context: Context,
    messenger: BinaryMessenger,
    viewId: Int,
    creationArgs: Any?,
) : PlatformView {

    private val params = creationArgs as? Map<*, *> ?: emptyMap<Any, Any>()
    private val kind = params["kind"]?.toString()?.lowercase() ?: "document"
    private val dark = params["isDark"] == true
    private val mainHandler = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(messenger, "browseit/editor_webview/$viewId")
    private var pageLoaded = false
    private var pageLoadFailed = false
    private var disposed = false

    private val webView = WebView(context).apply {
        setBackgroundColor(if (dark) Color.rgb(15, 15, 15) else Color.WHITE)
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
            allowFileAccess = true
            allowContentAccess = false
            allowFileAccessFromFileURLs = false
            allowUniversalAccessFromFileURLs = false
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                safeBrowsingEnabled = true
            }
        }

        addJavascriptInterface(EditorJavascriptBridge(), "BrowseItNative")
        webChromeClient = WebChromeClient()
        webViewClient = object : WebViewClient() {
            override fun onPageFinished(view: WebView?, url: String?) {
                super.onPageFinished(view, url)
                if (disposed) return
                pageLoaded = true
                pageLoadFailed = false
                installFlutterBridge()
                channel.invokeMethod(
                    "event",
                    JSONObject(mapOf("event" to "pageLoaded", "kind" to kind)).toString(),
                )
            }

            override fun onReceivedError(
                view: WebView?,
                request: WebResourceRequest?,
                error: android.webkit.WebResourceError?,
            ) {
                super.onReceivedError(view, request, error)
                if (request?.isForMainFrame == true && !pageLoaded && !disposed) {
                    pageLoadFailed = true
                    channel.invokeMethod(
                        "event",
                        JSONObject(mapOf("event" to "loadError", "kind" to kind)).toString(),
                    )
                }
            }

            override fun shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?): Boolean {
                if (request == null || !request.isForMainFrame) return false
                return routeExternalUrl(request.url?.toString())
            }

            @Suppress("DEPRECATION")
            override fun shouldOverrideUrlLoading(view: WebView?, url: String?): Boolean {
                return routeExternalUrl(url)
            }
        }
    }

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getLoadState" -> result.success(
                    mapOf("pageLoaded" to pageLoaded, "pageLoadFailed" to pageLoadFailed),
                )
                "setContent" -> {
                    val content = call.arguments?.toString() ?: ""
                    val quoted = JSONObject.quote(content)
                    evaluateEditor("window.editorApi&&window.editorApi.setContent($quoted);")
                    result.success(null)
                }
                "getContent" -> {
                    val getter = if (kind == "document") "getDocumentPayload" else "getContent"
                    webView.evaluateJavascript(
                        "(window.editorApi&&window.editorApi.$getter)?window.editorApi.$getter():'';",
                    ) { encoded ->
                        val decoded = runCatching { JSONTokener(encoded ?: "null").nextValue() as? String }
                            .getOrNull()
                        result.success(decoded)
                    }
                }
                "setTheme" -> {
                    val theme = if (call.arguments?.toString() == "dark") "dark" else "light"
                    val quoted = JSONObject.quote(theme)
                    evaluateEditor(
                        "try{localStorage.setItem('softwave-theme',$quoted);}catch(e){};" +
                            "document.documentElement.setAttribute('data-theme',$quoted);",
                    )
                    result.success(null)
                }
                "insertImage" -> {
                    val imageData = JSONObject.quote(call.arguments?.toString() ?: "")
                    val script = if (kind == "document") {
                        "window.editorApi&&window.editorApi.insertImageAtCursor($imageData);"
                    } else {
                        "window.editorApi&&window.editorApi.addFloatImageWithNaturalSize($imageData,40,40);"
                    }
                    evaluateEditor(script)
                    result.success(null)
                }
                "showSnackbar" -> {
                    val message = JSONObject.quote(call.arguments?.toString() ?: "")
                    evaluateEditor("window.editorApi&&window.editorApi.showSnackbar($message);")
                    result.success(null)
                }
                "prepareDisplay" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        webView.postVisualStateCallback(
                            android.os.SystemClock.uptimeMillis(),
                            object : WebView.VisualStateCallback() {
                                override fun onComplete(requestId: Long) {
                                    if (!disposed) result.success(null) else result.success(null)
                                }
                            },
                        )
                    } else {
                        webView.post { result.success(null) }
                    }
                }
                "reload" -> {
                    pageLoaded = false
                    pageLoadFailed = false
                    webView.reload()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        loadBundledEditor(context)
    }

    private fun loadBundledEditor(context: Context) {
        val assetName = if (kind == "spreadsheet") {
            "browseit_editors/spreadsheet.html.gz"
        } else {
            "browseit_editors/document.html.gz"
        }
        try {
            val compressed = context.assets.open(assetName).use { it.readBytes() }
            val htmlBytes = GZIPInputStream(ByteArrayInputStream(compressed)).use { it.readBytes() }
            val html = String(htmlBytes, Charsets.UTF_8)
            webView.loadDataWithBaseURL(
                "file:///android_asset/browseit_editors/",
                html,
                "text/html",
                "UTF-8",
                null,
            )
        } catch (error: Exception) {
            pageLoadFailed = true
            channel.invokeMethod(
                "event",
                JSONObject(mapOf("event" to "loadError", "message" to (error.message ?: "asset missing"))).toString(),
            )
        }
    }

    private fun installFlutterBridge() {
        val shim = """
            (function(){
              if(window.__browseItFlutterBridgeInstalled) return;
              window.__browseItFlutterBridgeInstalled = true;
              window.flutter_inappwebview = window.flutter_inappwebview || {};
              window.flutter_inappwebview.callHandler = function(name){
                var args = Array.prototype.slice.call(arguments, 1);
                try { BrowseItNative.postMessage(JSON.stringify({handler:String(name), args:args})); }
                catch(e) {}
                return Promise.resolve(true);
              };
            })();
        """.trimIndent()
        webView.evaluateJavascript(shim, null)
    }

    private fun evaluateEditor(script: String) {
        if (disposed || !pageLoaded) return
        webView.evaluateJavascript(script, null)
    }

    private fun routeExternalUrl(rawUrl: String?): Boolean {
        val value = rawUrl ?: return true
        if (value.startsWith("file:///android_asset/browseit_editors/")) return false
        val uri = runCatching { android.net.Uri.parse(value) }.getOrNull() ?: return true
        if (uri.scheme == "https" || uri.scheme == "http") {
            channel.invokeMethod(
                "event",
                JSONObject(
                    mapOf(
                        "event" to "openUrl",
                        "url" to value,
                        "title" to (uri.host ?: value),
                    ),
                ).toString(),
            )
        }
        return true
    }

    private inner class EditorJavascriptBridge {
        @android.webkit.JavascriptInterface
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
