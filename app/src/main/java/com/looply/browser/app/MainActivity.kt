package com.looply.browser.app

import android.app.DownloadManager
import android.app.Dialog
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.view.Window
import android.view.WindowManager
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.webkit.CookieManager
import android.webkit.DownloadListener
import android.webkit.SslErrorHandler
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.webkit.WebStorage
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.HorizontalScrollView
import android.widget.ImageButton
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import androidx.appcompat.app.AlertDialog
import androidx.appcompat.app.AppCompatActivity
import androidx.appcompat.app.AppCompatDelegate
import androidx.appcompat.widget.PopupMenu
import androidx.core.graphics.drawable.DrawableCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsControllerCompat
import java.io.ByteArrayInputStream
import java.net.URLConnection
import java.util.UUID

class MainActivity : AppCompatActivity() {
    private data class BrowserTab(
        val id: String = UUID.randomUUID().toString(),
        val webView: WebView,
        var url: String = "",
        var title: String = "Nova aba",
        val incognito: Boolean = false,
    )

    private val tabs = mutableListOf<BrowserTab>()
    private var currentIndex = -1
    private lateinit var root: LinearLayout
    private lateinit var topBar: LinearLayout
    private lateinit var addressField: EditText
    private lateinit var progressBar: ProgressBar
    private lateinit var webHost: FrameLayout
    private lateinit var bottomBar: LinearLayout
    private lateinit var tabsButton: ImageButton
    private var homeView: View? = null
    private lateinit var adBlockRules: NativeAdBlockRules
    private var pageProgress = 0
    private var isLoading = false

    private val darkMode: Boolean
        get() = BrowserStore.darkEnabled(this)
    private val pageBackground: Int
        get() = if (darkMode) Color.rgb(17, 18, 20) else Color.rgb(247, 248, 250)
    private val surfaceColor: Int
        get() = if (darkMode) Color.rgb(29, 31, 34) else Color.WHITE
    private val primaryText: Int
        get() = if (darkMode) Color.rgb(244, 245, 247) else Color.rgb(27, 29, 33)
    private val secondaryText: Int
        get() = if (darkMode) Color.rgb(159, 164, 172) else Color.rgb(103, 109, 119)
    private val accent: Int
        get() = Color.rgb(36, 107, 253)
    private val dividerColor: Int
        get() = if (darkMode) Color.rgb(55, 58, 63) else Color.rgb(230, 232, 236)

    override fun onCreate(savedInstanceState: Bundle?) {
        AppCompatDelegate.setDefaultNightMode(
            if (BrowserStore.darkEnabled(this)) AppCompatDelegate.MODE_NIGHT_YES
            else AppCompatDelegate.MODE_NIGHT_NO,
        )
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, true)
        configureSystemBars()
        adBlockRules = NativeAdBlockRules.get(applicationContext).also { it.start() }
        buildInterface()
        restoreTabs()

        val incoming = intent?.data?.toString().orEmpty()
        if (intent?.action == Intent.ACTION_VIEW && incoming.isNotBlank()) {
            openUrl(incoming)
        } else if (tabs.isEmpty()) {
            showHome()
        } else {
            showCurrentTab()
        }
    }

    private fun configureSystemBars() {
        window.statusBarColor = pageBackground
        window.navigationBarColor = pageBackground
        WindowInsetsControllerCompat(window, window.decorView).apply {
            isAppearanceLightStatusBars = !darkMode
            isAppearanceLightNavigationBars = !darkMode
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isNavigationBarContrastEnforced = false
            window.isStatusBarContrastEnforced = false
        }
    }

    private fun buildInterface() {
        root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(pageBackground)
            layoutParams = ViewGroup.LayoutParams(-1, -1)
        }

        topBar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(7), dp(5), dp(7), dp(5))
            setBackgroundColor(surfaceColor)
        }

        val homeButton = makeIconButton("home", "Página inicial", 42) {
            showHome()
        }
        topBar.addView(homeButton, LinearLayout.LayoutParams(dp(42), dp(44)))

        addressField = EditText(this).apply {
            setSingleLine(true)
            textSize = 14f
            setTextColor(primaryText)
            setHintTextColor(secondaryText)
            hint = "Pesquisar ou introduzir endereço"
            imeOptions = EditorInfo.IME_ACTION_GO
            inputType = android.text.InputType.TYPE_CLASS_TEXT or android.text.InputType.TYPE_TEXT_VARIATION_URI
            setPadding(dp(13), 0, dp(10), 0)
            background = rounded(surfaceColor, 13, dividerColor, 1)
            maxLines = 1
            setSelectAllOnFocus(true)
            setOnEditorActionListener { _, actionId, event ->
                val enter = event?.keyCode == KeyEvent.KEYCODE_ENTER && event?.action == KeyEvent.ACTION_DOWN
                if (actionId == EditorInfo.IME_ACTION_GO || enter) {
                    openUrl(text?.toString().orEmpty())
                    true
                } else false
            }
        }
        topBar.addView(addressField, LinearLayout.LayoutParams(0, dp(40), 1f).apply {
            marginStart = dp(2)
            marginEnd = dp(5)
        })

        val reloadButton = makeIconButton("refresh", "Atualizar", 40) {
            val web = activeWebView()
            if (web != null) web.reload() else showHome()
        }
        topBar.addView(reloadButton, LinearLayout.LayoutParams(dp(40), dp(44)))
        root.addView(topBar, LinearLayout.LayoutParams(-1, dp(54)))

        progressBar = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal).apply {
            max = 100
            progress = 0
            progressTintList = android.content.res.ColorStateList.valueOf(accent)
            progressBackgroundTintList = android.content.res.ColorStateList.valueOf(pageBackground)
            visibility = View.GONE
        }
        root.addView(progressBar, LinearLayout.LayoutParams(-1, dp(2)))

        webHost = FrameLayout(this).apply {
            setBackgroundColor(pageBackground)
        }
        root.addView(webHost, LinearLayout.LayoutParams(-1, 0, 1f))

        bottomBar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            setPadding(dp(5), dp(3), dp(5), dp(3))
            setBackgroundColor(surfaceColor)
        }
        bottomBar.addView(makeIconButton("back", "Voltar", 44) {
            activeWebView()?.let { if (it.canGoBack()) it.goBack() else showHome() } ?: showHome()
        }, LinearLayout.LayoutParams(0, dp(48), 1f))
        bottomBar.addView(makeIconButton("forward", "Avançar", 44) {
            activeWebView()?.let { if (it.canGoForward()) it.goForward() }
        }, LinearLayout.LayoutParams(0, dp(48), 1f))
        bottomBar.addView(makeIconButton("add", "Nova aba", 44) {
            createTab(incognito = false)
        }, LinearLayout.LayoutParams(0, dp(48), 1f))
        tabsButton = makeIconButton("tabs", "Abas", 44) { showTabsSheet() }
        bottomBar.addView(tabsButton, LinearLayout.LayoutParams(0, dp(48), 1f))
        bottomBar.addView(makeIconButton("more", "Menu", 44) { showMenu(it) }, LinearLayout.LayoutParams(0, dp(48), 1f))
        root.addView(bottomBar, LinearLayout.LayoutParams(-1, dp(54)))

        setContentView(root)
        updateToolbarState()
    }

    private fun makeIconButton(
        icon: String,
        description: String,
        size: Int,
        onClick: (View) -> Unit,
    ): ImageButton {
        return MaterialSymbolsRounded.button(this, icon, description, secondaryText).apply {
            setBackgroundResource(android.R.drawable.list_selector_background)
            setOnClickListener(onClick)
            layoutParams = LinearLayout.LayoutParams(dp(size), dp(size))
        }
    }

    private fun createTab(url: String = "", incognito: Boolean = false) {
        val webView = WebView(this)
        configureWebView(webView, incognito)
        val tab = BrowserTab(webView = webView, url = url, incognito = incognito)
        tabs.add(tab)
        currentIndex = tabs.lastIndex
        if (url.isBlank()) {
            showHome()
        } else {
            webView.loadUrl(normalizeUrl(url))
            showCurrentTab()
        }
        updateToolbarState()
        saveTabs()
    }

    private fun configureWebView(webView: WebView, incognito: Boolean) {
        webView.setBackgroundColor(pageBackground)
        webView.overScrollMode = View.OVER_SCROLL_NEVER
        webView.isVerticalScrollBarEnabled = false
        webView.isHorizontalScrollBarEnabled = false
        webView.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = !incognito
            databaseEnabled = !incognito
            loadsImagesAutomatically = true
            javaScriptCanOpenWindowsAutomatically = false
            setSupportMultipleWindows(false)
            useWideViewPort = true
            loadWithOverviewMode = true
            builtInZoomControls = false
            displayZoomControls = false
            mediaPlaybackRequiresUserGesture = true
            allowFileAccess = false
            allowContentAccess = false
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            cacheMode = if (incognito) WebSettings.LOAD_NO_CACHE else WebSettings.LOAD_DEFAULT
            userAgentString = browserUserAgent(BrowserStore.desktopEnabled(this@MainActivity))
        }
        if (incognito) {
            CookieManager.getInstance().setAcceptCookie(false)
            CookieManager.getInstance().setAcceptThirdPartyCookies(webView, false)
        } else {
            CookieManager.getInstance().setAcceptCookie(true)
            CookieManager.getInstance().setAcceptThirdPartyCookies(webView, true)
        }

        webView.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                val uri = request.url
                val scheme = uri.scheme?.lowercase().orEmpty()
                if (scheme == "http" || scheme == "https" || scheme in setOf("about", "data", "blob", "javascript")) return false
                return openExternalScheme(uri)
            }

            override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? {
                if (BrowserStore.adBlockEnabled(this@MainActivity) &&
                    adBlockRules.shouldBlock(request.url, view.url.orEmpty(), request)) {
                    return WebResourceResponse(
                        "text/plain",
                        "utf-8",
                        ByteArrayInputStream(ByteArray(0)),
                    )
                }
                return super.shouldInterceptRequest(view, request)
            }

            override fun onPageStarted(view: WebView, url: String, favicon: android.graphics.Bitmap?) {
                super.onPageStarted(view, url, favicon)
                updateTabFromWebView(view)
                isLoading = true
                progressBar.visibility = View.VISIBLE
                progressBar.progress = 4
                updateToolbarState()
            }

            override fun onPageFinished(view: WebView, url: String) {
                super.onPageFinished(view, url)
                updateTabFromWebView(view)
                isLoading = false
                progressBar.progress = 100
                progressBar.postDelayed({
                    if (!isLoading) progressBar.visibility = View.GONE
                }, 180)
                val tab = tabs.firstOrNull { it.webView === view }
                if (tab != null && !tab.incognito) {
                    BrowserStore.addHistory(this@MainActivity, view.title.orEmpty(), url)
                    BrowserStore.setLastUrl(this@MainActivity, url)
                }
                if (!tab?.incognito.orFalse()) {
                    NativeBrowserExtensions.enabledInjections(this@MainActivity).forEach { script ->
                        runCatching { view.evaluateJavascript(script, null) }
                    }
                }
                if (view === activeWebView()) {
                    addressField.setText(url)
                    updateToolbarState()
                }
                saveTabs()
            }

            override fun onReceivedSslError(view: WebView, handler: SslErrorHandler, error: android.net.http.SslError) {
                handler.cancel()
                Toast.makeText(this@MainActivity, "Ligação não segura bloqueada", Toast.LENGTH_SHORT).show()
            }
        }

        webView.webChromeClient = object : WebChromeClient() {
            override fun onProgressChanged(view: WebView, newProgress: Int) {
                super.onProgressChanged(view, newProgress)
                if (view === activeWebView()) {
                    pageProgress = newProgress
                    progressBar.progress = newProgress
                    progressBar.visibility = if (newProgress in 1..99) View.VISIBLE else View.GONE
                }
            }

            override fun onReceivedTitle(view: WebView, title: String?) {
                super.onReceivedTitle(view, title)
                tabs.firstOrNull { it.webView === view }?.title = title?.take(160).orEmpty().ifBlank { "Página" }
                updateToolbarState()
            }
        }

        webView.setDownloadListener(DownloadListener { url, userAgent, contentDisposition, mimeType, _ ->
            enqueueDownload(url, userAgent, contentDisposition, mimeType)
        })
    }

    private fun Boolean?.orFalse(): Boolean = this ?: false

    private fun browserUserAgent(desktop: Boolean): String {
        val web = WebSettings.getDefaultUserAgent(this)
        if (!desktop) return web
        return web.replace(Regex("Android [^;]+;"), "X11; Linux x86_64;")
            .replace("Mobile Safari", "Safari")
    }

    private fun updateTabFromWebView(webView: WebView) {
        val tab = tabs.firstOrNull { it.webView === webView } ?: return
        tab.url = webView.url.orEmpty()
        tab.title = webView.title.orEmpty().ifBlank { tab.url }
    }

    private fun activeWebView(): WebView? = tabs.getOrNull(currentIndex)?.webView

    private fun showCurrentTab() {
        val tab = tabs.getOrNull(currentIndex)
        if (tab == null) {
            showHome()
            return
        }
        homeView?.let { webHost.removeView(it) }
        homeView = null
        (tab.webView.parent as? ViewGroup)?.removeView(tab.webView)
        webHost.removeAllViews()
        webHost.addView(tab.webView, FrameLayout.LayoutParams(-1, -1))
        addressField.setText(tab.webView.url.orEmpty().ifBlank { tab.url })
        addressField.setSelection(addressField.text.length)
        updateToolbarState()
    }

    private fun showHome() {
        activeWebView()?.let { (it.parent as? ViewGroup)?.removeView(it) }
        webHost.removeAllViews()
        homeView = createHomeView().also { webHost.addView(it, FrameLayout.LayoutParams(-1, -1)) }
        addressField.setText("")
        addressField.hint = "Pesquisar ou introduzir endereço"
        updateToolbarState()
    }

    private fun createHomeView(): View {
        val scroll = ScrollView(this).apply {
            isFillViewport = true
            setBackgroundColor(pageBackground)
            clipToPadding = false
        }
        val content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(22), dp(28), dp(22), dp(30))
        }
        val brand = TextView(this).apply {
            text = "BrowseIt"
            textSize = 30f
            setTextColor(primaryText)
            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
        }
        content.addView(brand, LinearLayout.LayoutParams(-1, -2))
        content.addView(TextView(this).apply {
            text = "Explore a internet. À tua maneira."
            textSize = 14f
            setTextColor(secondaryText)
            setPadding(0, dp(5), 0, dp(22))
        }, LinearLayout.LayoutParams(-1, -2))

        val searchCard = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(14), dp(5), dp(12), dp(5))
            background = rounded(surfaceColor, 16, dividerColor, 1)
            elevation = dp(1).toFloat()
            isClickable = true
            setOnClickListener {
                addressField.requestFocus()
                val manager = getSystemService(INPUT_METHOD_SERVICE) as InputMethodManager
                manager.showSoftInput(addressField, InputMethodManager.SHOW_IMPLICIT)
            }
        }
        searchCard.addView(TextView(this).apply {
            text = "Pesquisar no Google ou introduzir endereço"
            textSize = 13f
            setTextColor(secondaryText)
            setPadding(dp(4), dp(12), 0, dp(12))
        }, LinearLayout.LayoutParams(0, -2, 1f))
        val searchIcon = android.widget.ImageView(this).apply {
            setImageDrawable(MaterialSymbolsRounded.drawable(this@MainActivity, "search", accent))
        }
        searchCard.addView(searchIcon, LinearLayout.LayoutParams(dp(24), dp(24)))
        content.addView(searchCard, LinearLayout.LayoutParams(-1, dp(54)))

        content.addView(sectionTitle("Acesso rápido"), LinearLayout.LayoutParams(-1, -2).apply {
            topMargin = dp(27)
            bottomMargin = dp(12)
        })
        val quickLinks = listOf(
            Triple("Google", "https://www.google.com", "G"),
            Triple("YouTube", "https://www.youtube.com", "▶"),
            Triple("Wikipedia", "https://www.wikipedia.org", "W"),
            Triple("GitHub", "https://github.com", "⌘"),
            Triple("Reddit", "https://www.reddit.com", "r"),
            Triple("Bing", "https://www.bing.com", "b"),
        )
        val grid = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        quickLinks.chunked(3).forEach { group ->
            val row = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
            group.forEach { (name, url, symbol) ->
                val card = LinearLayout(this).apply {
                    orientation = LinearLayout.VERTICAL
                    gravity = Gravity.CENTER
                    setPadding(dp(5), dp(13), dp(5), dp(11))
                    background = rounded(surfaceColor, 14, dividerColor, 1)
                    isClickable = true
                    isFocusable = true
                    setOnClickListener { openUrl(url) }
                }
                val mark = TextView(this).apply {
                    text = symbol
                    textSize = 19f
                    gravity = Gravity.CENTER
                    setTextColor(accent)
                    typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
                    background = rounded(if (darkMode) Color.rgb(37, 44, 58) else Color.rgb(237, 243, 255), 12)
                }
                card.addView(mark, LinearLayout.LayoutParams(dp(42), dp(42)))
                card.addView(TextView(this).apply {
                    text = name
                    textSize = 12f
                    setTextColor(primaryText)
                    gravity = Gravity.CENTER
                    setPadding(0, dp(8), 0, 0)
                })
                row.addView(card, LinearLayout.LayoutParams(0, dp(96), 1f).apply {
                    marginEnd = dp(9)
                    if (name == group.last().first) marginEnd = 0
                })
            }
            repeat(3 - group.size) {
                row.addView(View(this), LinearLayout.LayoutParams(0, dp(96), 1f).apply { marginEnd = dp(9) })
            }
            grid.addView(row, LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(9) })
        }
        content.addView(grid)

        val recent = BrowserStore.history(this).take(4)
        if (recent.isNotEmpty()) {
            content.addView(sectionTitle("Visitados recentemente"), LinearLayout.LayoutParams(-1, -2).apply {
                topMargin = dp(21)
                bottomMargin = dp(8)
            })
            recent.forEach { item ->
                content.addView(entryRow(item.title, item.url, "history") { openUrl(item.url) },
                    LinearLayout.LayoutParams(-1, -2))
            }
        }
        scroll.addView(content)
        return scroll
    }

    private fun sectionTitle(label: String) = TextView(this).apply {
        text = label
        textSize = 15f
        setTextColor(primaryText)
        typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
    }

    private fun entryRow(title: String, subtitle: String, icon: String, onClick: () -> Unit): View {
        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(6), dp(10), dp(6), dp(10))
            background = selectableBackground()
            setOnClickListener { onClick() }
        }
        val iconView = android.widget.ImageView(this).apply {
            setImageDrawable(MaterialSymbolsRounded.drawable(this@MainActivity, icon, secondaryText))
        }
        row.addView(iconView, LinearLayout.LayoutParams(dp(28), dp(28)).apply { marginEnd = dp(12) })
        val labels = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        labels.addView(TextView(this).apply {
            text = title.ifBlank { subtitle }
            textSize = 13f
            setTextColor(primaryText)
            maxLines = 1
            ellipsize = android.text.TextUtils.TruncateAt.END
        })
        labels.addView(TextView(this).apply {
            text = subtitle
            textSize = 11f
            setTextColor(secondaryText)
            maxLines = 1
            ellipsize = android.text.TextUtils.TruncateAt.END
            setPadding(0, dp(3), 0, 0)
        })
        row.addView(labels, LinearLayout.LayoutParams(0, -2, 1f))
        return row
    }

    private fun openUrl(raw: String) {
        val value = raw.trim()
        if (value.isBlank()) return
        val target = normalizeUrl(value)
        if (!target.startsWith("http://") && !target.startsWith("https://")) {
            Toast.makeText(this, "Endereço inválido", Toast.LENGTH_SHORT).show()
            return
        }
        hideKeyboard()
        if (currentIndex !in tabs.indices) {
            createTab(target)
            return
        }
        val tab = tabs[currentIndex]
        tab.url = target
        tab.webView.loadUrl(target)
        showCurrentTab()
    }

    private fun normalizeUrl(raw: String): String {
        val value = raw.trim()
        if (value.startsWith("http://", true) || value.startsWith("https://", true)) return value
        if (value.contains(" ") || !value.contains(".")) {
            return "https://www.google.com/search?q=${Uri.encode(value)}"
        }
        return "https://$value"
    }

    private fun openExternalScheme(uri: Uri): Boolean {
        return try {
            startActivity(Intent(Intent.ACTION_VIEW, uri))
            true
        } catch (_: Exception) {
            Toast.makeText(this, "Não existe uma aplicação para abrir esta ligação", Toast.LENGTH_SHORT).show()
            true
        }
    }

    private fun enqueueDownload(url: String, userAgent: String?, contentDisposition: String?, mimeType: String?) {
        if (!url.startsWith("http://") && !url.startsWith("https://")) return
        runCatching {
            val filename = android.webkit.URLUtil.guessFileName(url, contentDisposition, mimeType)
            val request = DownloadManager.Request(Uri.parse(url)).apply {
                setTitle(filename)
                setDescription(Uri.parse(url).host.orEmpty())
                setMimeType(mimeType ?: URLConnection.guessContentTypeFromName(filename))
                setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
                setAllowedOverMetered(true)
                setAllowedOverRoaming(false)
                setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, filename)
                userAgent?.takeIf { it.isNotBlank() }?.let { addRequestHeader("User-Agent", it) }
                CookieManager.getInstance().getCookie(url)?.takeIf { it.isNotBlank() }
                    ?.let { addRequestHeader("Cookie", it) }
                activeWebView()?.url?.takeIf { it.isNotBlank() }?.let { addRequestHeader("Referer", it) }
            }
            val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
            manager.enqueue(request)
            Toast.makeText(this, "Transferência iniciada", Toast.LENGTH_SHORT).show()
        }.onFailure {
            Toast.makeText(this, "Não foi possível iniciar a transferência", Toast.LENGTH_SHORT).show()
        }
    }

    private fun showMenu(anchor: View) {
        val popup = PopupMenu(this, anchor)
        popup.menu.add(0, 1, 0, "Nova aba")
        popup.menu.add(0, 2, 1, "Nova aba privada")
        popup.menu.add(0, 3, 2, if (BrowserStore.isBookmarked(this, activeWebView()?.url.orEmpty())) "Remover favorito" else "Adicionar favorito")
        popup.menu.add(0, 4, 3, "Favoritos")
        popup.menu.add(0, 5, 4, "Histórico")
        popup.menu.add(0, 6, 5, "Transferências")
        popup.menu.add(0, 7, 6, "Scripts de utilizador")
        popup.menu.add(0, 8, 7, if (BrowserStore.desktopEnabled(this)) "Desativar versão desktop" else "Ativar versão desktop")
        popup.menu.add(0, 9, 8, if (BrowserStore.adBlockEnabled(this)) "Desativar bloqueio de anúncios" else "Ativar bloqueio de anúncios")
        popup.menu.add(0, 10, 9, if (darkMode) "Tema claro" else "Tema escuro")
        popup.menu.add(0, 11, 10, "Limpar dados de navegação")
        popup.menu.add(0, 12, 11, "Partilhar página")
        popup.menu.add(0, 13, 12, "Definições")
        popup.setOnMenuItemClickListener { item ->
            when (item.itemId) {
                1 -> createTab()
                2 -> createTab(incognito = true)
                3 -> toggleCurrentBookmark()
                4 -> showEntriesSheet("Favoritos", BrowserStore.bookmarks(this), "bookmark") { openUrl(it) }
                5 -> showEntriesSheet("Histórico", BrowserStore.history(this), "history") { openUrl(it) }
                6 -> openDownloads()
                7 -> showScripts()
                8 -> {
                    BrowserStore.setDesktopEnabled(this, !BrowserStore.desktopEnabled(this))
                    applyUserAgentToTabs()
                }
                9 -> {
                    BrowserStore.setAdBlockEnabled(this, !BrowserStore.adBlockEnabled(this))
                    Toast.makeText(this, if (BrowserStore.adBlockEnabled(this)) "Bloqueio ativado" else "Bloqueio desativado", Toast.LENGTH_SHORT).show()
                }
                10 -> {
                    BrowserStore.setDarkEnabled(this, !darkMode)
                    recreate()
                }
                11 -> confirmClearData()
                12 -> shareCurrentPage()
                13 -> showSettings()
            }
            true
        }
        popup.show()
    }

    private fun toggleCurrentBookmark() {
        val tab = tabs.getOrNull(currentIndex) ?: return
        val url = tab.webView.url.orEmpty().ifBlank { tab.url }
        if (!url.startsWith("http")) return
        val added = BrowserStore.toggleBookmark(this, tab.webView.title.orEmpty(), url)
        Toast.makeText(this, if (added) "Adicionado aos favoritos" else "Removido dos favoritos", Toast.LENGTH_SHORT).show()
    }

    private fun showEntriesSheet(
        title: String,
        entries: List<BrowserEntry>,
        icon: String,
        onSelect: (String) -> Unit,
    ) {
        val dialog = Dialog(this)
        val sheet = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(18), dp(20), dp(20))
            background = rounded(surfaceColor, 22)
        }
        val header = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL }
        header.addView(TextView(this).apply {
            text = title
            textSize = 18f
            setTextColor(primaryText)
            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
        }, LinearLayout.LayoutParams(0, -2, 1f))
        header.addView(makeIconButton("close", "Fechar", 36) { dialog.dismiss() }, LinearLayout.LayoutParams(dp(36), dp(36)))
        sheet.addView(header)
        val scroll = ScrollView(this)
        val list = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        if (entries.isEmpty()) {
            list.addView(TextView(this).apply {
                text = "Ainda não existem itens guardados."
                textSize = 13f
                setTextColor(secondaryText)
                gravity = Gravity.CENTER
                setPadding(dp(12), dp(30), dp(12), dp(30))
            })
        } else {
            entries.forEach { entry ->
                list.addView(entryRow(entry.title, entry.url, icon) {
                    dialog.dismiss()
                    onSelect(entry.url)
                })
                val line = View(this).apply { setBackgroundColor(dividerColor) }
                list.addView(line, LinearLayout.LayoutParams(-1, dp(1)))
            }
        }
        scroll.addView(list)
        sheet.addView(scroll, LinearLayout.LayoutParams(-1, dp(360)))
        if (title == "Histórico") {
            sheet.addView(TextView(this).apply {
                text = "Limpar histórico"
                textSize = 14f
                setTextColor(accent)
                gravity = Gravity.CENTER
                setPadding(0, dp(14), 0, dp(5))
                setOnClickListener {
                    BrowserStore.clearHistory(this@MainActivity)
                    dialog.dismiss()
                    Toast.makeText(this@MainActivity, "Histórico limpo", Toast.LENGTH_SHORT).show()
                }
            })
        }
        dialog.setContentView(sheet)
        dialog.window?.apply {
            setBackgroundDrawableResource(android.R.color.transparent)
            setLayout(WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.WRAP_CONTENT)
            setGravity(Gravity.BOTTOM)
        }
        dialog.show()
        dialog.window?.setLayout(WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.WRAP_CONTENT)
    }

    private fun showTabsSheet() {
        val dialog = Dialog(this)
        val panel = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(18), dp(20), dp(20))
            background = rounded(surfaceColor, 22)
        }
        val header = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL }
        header.addView(TextView(this).apply {
            text = "Abas abertas · ${tabs.size}"
            textSize = 18f
            setTextColor(primaryText)
            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
        }, LinearLayout.LayoutParams(0, -2, 1f))
        header.addView(makeIconButton("add", "Nova aba", 38) {
            dialog.dismiss()
            createTab()
        }, LinearLayout.LayoutParams(dp(38), dp(38)))
        header.addView(makeIconButton("close", "Fechar", 38) { dialog.dismiss() }, LinearLayout.LayoutParams(dp(38), dp(38)))
        panel.addView(header)
        val scroll = ScrollView(this)
        val rows = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        tabs.forEachIndexed { index, tab ->
            val row = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                setPadding(dp(9), dp(9), dp(4), dp(9))
                background = if (index == currentIndex) rounded(if (darkMode) Color.rgb(40, 49, 65) else Color.rgb(235, 242, 255), 12) else selectableBackground()
            }
            val labels = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
            labels.addView(TextView(this).apply {
                text = if (tab.incognito) "Privada · ${tab.title}" else tab.title
                textSize = 13f
                setTextColor(primaryText)
                maxLines = 1
                ellipsize = android.text.TextUtils.TruncateAt.END
            })
            labels.addView(TextView(this).apply {
                text = tab.url.ifBlank { "Nova aba" }
                textSize = 11f
                setTextColor(secondaryText)
                maxLines = 1
                ellipsize = android.text.TextUtils.TruncateAt.END
                setPadding(0, dp(3), 0, 0)
            })
            row.addView(labels, LinearLayout.LayoutParams(0, -2, 1f))
            row.addView(makeIconButton("close", "Fechar aba", 34) {
                closeTab(index)
                dialog.dismiss()
                if (tabs.isNotEmpty()) showTabsSheet()
            }, LinearLayout.LayoutParams(dp(34), dp(34)))
            row.setOnClickListener {
                dialog.dismiss()
                switchToTab(index)
            }
            rows.addView(row, LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(7) })
        }
        scroll.addView(rows)
        panel.addView(scroll, LinearLayout.LayoutParams(-1, dp(380)))
        dialog.setContentView(panel)
        dialog.window?.apply {
            setBackgroundDrawableResource(android.R.color.transparent)
            setLayout(WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.WRAP_CONTENT)
            setGravity(Gravity.BOTTOM)
        }
        dialog.show()
        dialog.window?.setLayout(WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.WRAP_CONTENT)
    }

    private fun switchToTab(index: Int) {
        if (index !in tabs.indices) return
        currentIndex = index
        if (tabs[index].incognito) CookieManager.getInstance().setAcceptCookie(false)
        else CookieManager.getInstance().setAcceptCookie(true)
        showCurrentTab()
        saveTabs()
    }

    private fun closeTab(index: Int) {
        if (index !in tabs.indices) return
        val tab = tabs.removeAt(index)
        (tab.webView.parent as? ViewGroup)?.removeView(tab.webView)
        runCatching {
            tab.webView.stopLoading()
            tab.webView.loadUrl("about:blank")
            tab.webView.clearHistory()
            tab.webView.removeAllViews()
            tab.webView.destroy()
        }
        if (tabs.isEmpty()) {
            currentIndex = -1
            showHome()
        } else {
            currentIndex = when {
                index < currentIndex -> currentIndex - 1
                index == currentIndex -> index.coerceAtMost(tabs.lastIndex)
                else -> currentIndex
            }
            showCurrentTab()
        }
        saveTabs()
        updateToolbarState()
    }

    private fun updateToolbarState() {
        if (!::tabsButton.isInitialized) return
        tabsButton.setImageDrawable(MaterialSymbolsRounded.drawable(this, "tabs", secondaryText))
        tabsButton.contentDescription = "${tabs.size} abas"
        tabsButton.setOnLongClickListener {
            Toast.makeText(this, "${tabs.size} abas abertas", Toast.LENGTH_SHORT).show()
            true
        }
    }

    private fun openDownloads() {
        try {
            startActivity(Intent(DownloadManager.ACTION_VIEW_DOWNLOADS))
        } catch (_: Exception) {
            Toast.makeText(this, "Abra a pasta Transferências do dispositivo", Toast.LENGTH_SHORT).show()
        }
    }

    private fun shareCurrentPage() {
        val tab = tabs.getOrNull(currentIndex) ?: return
        val url = tab.webView.url.orEmpty()
        if (url.isBlank()) return
        startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, "$url\n${tab.title}")
        }, "Partilhar página"))
    }

    private fun confirmClearData() {
        AlertDialog.Builder(this)
            .setTitle("Limpar dados de navegação")
            .setMessage("Isto remove histórico, cookies, cache e dados dos sites deste dispositivo.")
            .setNegativeButton("Cancelar", null)
            .setPositiveButton("Limpar") { _, _ ->
                BrowserStore.clearHistory(this)
                CookieManager.getInstance().removeAllCookies(null)
                CookieManager.getInstance().flush()
                WebStorage.getInstance().deleteAllData()
                tabs.forEach { it.webView.clearCache(true); it.webView.clearFormData() }
                Toast.makeText(this, "Dados de navegação removidos", Toast.LENGTH_SHORT).show()
            }
            .show()
    }

    private fun applyUserAgentToTabs() {
        val desktop = BrowserStore.desktopEnabled(this)
        tabs.forEach { tab ->
            tab.webView.settings.userAgentString = browserUserAgent(desktop)
            tab.webView.settings.useWideViewPort = true
            tab.webView.settings.loadWithOverviewMode = true
        }
        activeWebView()?.reload()
    }

    private fun showScripts() {
        val scripts = NativeBrowserExtensions.list(this)
        val names = scripts.map { "${it["name"]} · ${if (it["enabled"] == true) "Ativo" else "Desativado"}" }.toMutableList()
        names.add("+ Instalar UserScript")
        AlertDialog.Builder(this)
            .setTitle("Scripts de utilizador")
            .setItems(names.toTypedArray()) { _, which ->
                if (which == scripts.size) showInstallScriptDialog()
                else {
                    val selected = scripts[which]
                    val id = selected["id"].toString()
                    val enabled = selected["enabled"] == true
                    AlertDialog.Builder(this)
                        .setTitle(selected["name"].toString())
                        .setItems(arrayOf(if (enabled) "Desativar" else "Ativar", "Remover")) { _, action ->
                            if (action == 0) NativeBrowserExtensions.setEnabled(this, id, !enabled)
                            else NativeBrowserExtensions.remove(this, id)
                            showScripts()
                        }
                        .show()
                }
            }
            .setNegativeButton("Fechar", null)
            .show()
    }

    private fun showInstallScriptDialog() {
        val form = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(22), dp(12), dp(22), dp(4))
        }
        val sourceUrl = EditText(this).apply {
            hint = "URL de origem HTTPS"
            setSingleLine(true)
            textSize = 14f
        }
        val sourceCode = EditText(this).apply {
            hint = "Código completo com cabeçalho UserScript"
            textSize = 13f
            minLines = 6
            gravity = Gravity.TOP
            setPadding(dp(10), dp(10), dp(10), dp(10))
            background = rounded(surfaceColor, 12, dividerColor, 1)
        }
        form.addView(sourceUrl, LinearLayout.LayoutParams(-1, dp(52)))
        form.addView(sourceCode, LinearLayout.LayoutParams(-1, dp(170)))
        AlertDialog.Builder(this)
            .setTitle("Instalar UserScript")
            .setView(form)
            .setNegativeButton("Cancelar", null)
            .setPositiveButton("Instalar") { _, _ ->
                runCatching {
                    NativeBrowserExtensions.install(
                        context = this,
                        id = "script-${System.currentTimeMillis()}",
                        requestedName = "",
                        requestedDescription = "",
                        sourceUrl = sourceUrl.text.toString().trim(),
                        sourceCode = sourceCode.text.toString(),
                    )
                }.onSuccess {
                    Toast.makeText(this, "Script instalado", Toast.LENGTH_SHORT).show()
                    activeWebView()?.reload()
                }.onFailure {
                    AlertDialog.Builder(this).setMessage(it.message ?: "Não foi possível instalar o script")
                        .setPositiveButton("OK", null).show()
                }
            }
            .show()
    }

    private fun showSettings() {
        val choices = arrayOf(
            "Bloqueio de anúncios",
            "Versão desktop",
            "Tema escuro",
        )
        val checked = booleanArrayOf(
            BrowserStore.adBlockEnabled(this),
            BrowserStore.desktopEnabled(this),
            darkMode,
        )
        AlertDialog.Builder(this)
            .setTitle("Definições do BrowseIt")
            .setMultiChoiceItems(choices, checked) { _, which, enabled ->
                when (which) {
                    0 -> BrowserStore.setAdBlockEnabled(this, enabled)
                    1 -> {
                        BrowserStore.setDesktopEnabled(this, enabled)
                        applyUserAgentToTabs()
                    }
                    2 -> {
                        BrowserStore.setDarkEnabled(this, enabled)
                        recreate()
                    }
                }
            }
            .setPositiveButton("Concluir", null)
            .setNeutralButton("Limpar dados") { _, _ -> confirmClearData() }
            .show()
    }

    private fun restoreTabs() {
        if (tabs.isNotEmpty()) return
        val (urls, active) = BrowserStore.loadTabs(this)
        if (urls.isEmpty()) return
        urls.take(12).forEach { url ->
            val webView = WebView(this)
            configureWebView(webView, false)
            tabs.add(BrowserTab(webView = webView, url = url))
        }
        currentIndex = active.coerceIn(0, tabs.lastIndex)
        tabs.forEachIndexed { index, tab ->
            if (tab.url.isNotBlank()) tab.webView.loadUrl(tab.url)
        }
    }

    private fun saveTabs() {
        val regular = tabs.filterNot { it.incognito }
        val urls = regular.mapNotNull { tab ->
            val url = tab.webView.url.orEmpty().ifBlank { tab.url }
            url.takeIf { it.startsWith("http://") || it.startsWith("https://") }
        }
        val activeTab = tabs.getOrNull(currentIndex)
        val activeUrl = activeTab?.takeUnless { it.incognito }?.let { it.webView.url.orEmpty().ifBlank { it.url } }
        val active = if (activeUrl.isNullOrBlank()) 0 else urls.indexOf(activeUrl).coerceAtLeast(0)
        BrowserStore.saveTabs(this, urls, active)
    }

    private fun hideKeyboard() {
        val manager = getSystemService(INPUT_METHOD_SERVICE) as InputMethodManager
        manager.hideSoftInputFromWindow(addressField.windowToken, 0)
        addressField.clearFocus()
    }

    private fun rounded(fill: Int, radius: Int, stroke: Int? = null, strokeWidth: Int = 0): GradientDrawable =
        GradientDrawable().apply {
            setColor(fill)
            cornerRadius = dp(radius).toFloat()
            if (stroke != null && strokeWidth > 0) setStroke(dp(strokeWidth), stroke)
        }

    private fun selectableBackground(): android.graphics.drawable.Drawable? {
        val drawable = getDrawable(android.R.drawable.list_selector_background)?.mutate() ?: return null
        DrawableCompat.setTint(drawable, if (darkMode) Color.rgb(52, 55, 60) else Color.rgb(238, 240, 244))
        return drawable
    }

    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val url = intent.data?.toString().orEmpty()
        if (intent.action == Intent.ACTION_VIEW && url.isNotBlank()) openUrl(url)
    }

    override fun onPause() {
        saveTabs()
        super.onPause()
    }

    override fun onBackPressed() {
        val web = activeWebView()
        when {
            web?.canGoBack() == true -> web.goBack()
            web != null && homeView == null -> showHome()
            tabs.size > 1 -> closeTab(currentIndex)
            else -> super.onBackPressed()
        }
    }
}
