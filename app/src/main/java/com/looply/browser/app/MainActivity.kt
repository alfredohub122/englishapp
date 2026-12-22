package com.looply.browser.app

import androidx.appcompat.app.AlertDialog
import android.app.DownloadManager
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.view.inputmethod.EditorInfo
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.ImageButton
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity
import com.google.android.material.dialog.MaterialAlertDialogBuilder
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsControllerCompat
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import java.util.UUID
import kotlin.math.roundToInt

/** Explore is the actual launch screen of the Kotlin-only BrowseIt browser. */
class MainActivity : AppCompatActivity() {
    companion object {
        const val EXTRA_CONTINUE_EXTERNAL_URL = "com.looply.browser.app.CONTINUE_EXTERNAL_URL"
    }

    private enum class ExploreTab { FILES, TOOLS }
    private var activeTab = ExploreTab.FILES
    private var playerPlaying = false
    private lateinit var contentPanel: LinearLayout
    private lateinit var tabPill: View
    private lateinit var filesTab: TextView
    private lateinit var toolsTab: TextView
    private lateinit var playerButton: ImageButton
    private val black = Color.BLACK
    private val surface = Color.rgb(36, 36, 36)
    private val textPrimary = Color.rgb(246, 246, 246)
    private val textSecondary = Color.rgb(170, 170, 170)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)
        window.statusBarColor = black
        window.navigationBarColor = black
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isStatusBarContrastEnforced = false
            window.isNavigationBarContrastEnforced = false
        }
        WindowInsetsControllerCompat(window, window.decorView).apply {
            isAppearanceLightStatusBars = false
            isAppearanceLightNavigationBars = false
        }
        window.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
        buildExploreScreen()

        val external = intent?.data?.toString().orEmpty()
        val continued = intent?.getStringExtra(EXTRA_CONTINUE_EXTERNAL_URL).orEmpty()
        val target = external.ifBlank { continued }
        if (target.startsWith("https://") || target.startsWith("http://")) {
            openBrowser(target)
            intent?.removeExtra(EXTRA_CONTINUE_EXTERNAL_URL)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val target = intent.data?.toString().orEmpty().ifBlank {
            intent.getStringExtra(EXTRA_CONTINUE_EXTERNAL_URL).orEmpty()
        }
        if (target.startsWith("https://") || target.startsWith("http://")) openBrowser(target)
    }

    private fun buildExploreScreen() {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(black)
            layoutParams = ViewGroup.LayoutParams(-1, -1)
        }
        val scroll = ScrollView(this).apply {
            isFillViewport = true
            clipToPadding = false
            overScrollMode = View.OVER_SCROLL_NEVER
            setBackgroundColor(black)
        }
        val page = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(18), dp(34), dp(18), dp(26))
            setBackgroundColor(black)
        }
        page.addView(buildHeader(), LinearLayout.LayoutParams(-1, dp(46)))
        page.addView(buildRecentAndPlayer(), LinearLayout.LayoutParams(-1, dp(158)).apply {
            topMargin = dp(18)
        })
        contentPanel = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        page.addView(contentPanel, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(16) })
        renderPanel()
        scroll.addView(page, ViewGroup.LayoutParams(-1, -2))
        root.addView(scroll, LinearLayout.LayoutParams(-1, 0, 1f))
        root.addView(buildBottomNavigation(), LinearLayout.LayoutParams(-1, dp(72)))
        setContentView(root)
        ViewCompat.setOnApplyWindowInsetsListener(root) { view, insets ->
            val bars = insets.getInsets(WindowInsetsCompat.Type.systemBars())
            view.setPadding(0, bars.top, 0, bars.bottom)
            insets
        }
        ViewCompat.requestApplyInsets(root)
    }

    private fun buildHeader(): View {
        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        row.addView(TextView(this).apply {
            text = "Explore"
            setTextColor(textPrimary)
            textSize = 28f
            typeface = Typeface.create("sans-serif", Typeface.BOLD)
            includeFontPadding = false
        }, LinearLayout.LayoutParams(-2, -2))
        row.addView(buildTabs(), LinearLayout.LayoutParams(dp(112), dp(32)).apply {
            marginStart = dp(9)
        })
        row.addView(View(this), LinearLayout.LayoutParams(0, 1, 1f))
        val search = iconButton("search", "Pesquisar", 42) { showSearchDialog() }
        row.addView(search, LinearLayout.LayoutParams(dp(42), dp(42)))
        return row
    }

    private fun buildTabs(): View {
        val shell = FrameLayout(this).apply {
            background = rounded(Color.rgb(35, 35, 35), 16)
            clipToOutline = true
        }
        tabPill = View(this).apply {
            background = rounded(Color.rgb(49, 49, 49), 14)
        }
        shell.addView(tabPill, FrameLayout.LayoutParams(dp(53), dp(26)).apply {
            leftMargin = dp(3)
            topMargin = dp(3)
        })
        val labels = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
        }
        filesTab = tabLabel("Files", ExploreTab.FILES)
        toolsTab = tabLabel("Tools", ExploreTab.TOOLS)
        labels.addView(filesTab, LinearLayout.LayoutParams(0, -1, 1f))
        labels.addView(toolsTab, LinearLayout.LayoutParams(0, -1, 1f))
        shell.addView(labels, FrameLayout.LayoutParams(-1, -1))
        updateTabColors()
        return shell
    }

    private fun tabLabel(label: String, tab: ExploreTab) = TextView(this).apply {
        text = label
        gravity = Gravity.CENTER
        textSize = 14f
        typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
        setOnClickListener { selectTab(tab) }
    }

    private fun selectTab(tab: ExploreTab) {
        if (activeTab == tab) return
        activeTab = tab
        val target = if (tab == ExploreTab.FILES) 0f else dp(53).toFloat()
        tabPill.animate().translationX(target).setDuration(190L).start()
        updateTabColors()
        renderPanel()
    }

    private fun updateTabColors() {
        filesTab.setTextColor(if (activeTab == ExploreTab.FILES) textPrimary else textSecondary)
        toolsTab.setTextColor(if (activeTab == ExploreTab.TOOLS) textPrimary else textSecondary)
    }

    private fun buildRecentAndPlayer(): View {
        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val recent = ImageView(this).apply {
            setImageResource(R.drawable.explore_recent_preview)
            scaleType = ImageView.ScaleType.CENTER_CROP
            background = rounded(surface, 27)
            clipToOutline = true
            contentDescription = "Pré-visualização de notícias recentes"
            isClickable = true
            isFocusable = true
            setOnClickListener { openBrowser("https://news.google.com/") }
        }
        row.addView(recent, LinearLayout.LayoutParams(0, dp(158), 1f))
        row.addView(View(this), LinearLayout.LayoutParams(dp(10), 1))
        row.addView(buildMusicCard(), LinearLayout.LayoutParams(0, dp(158), 1f))
        return row
    }

    private fun buildMusicCard(): View {
        val card = FrameLayout(this).apply {
            background = rounded(Color.rgb(40, 40, 40), 27)
            clipToOutline = true
        }
        val musicArtwork = ImageView(this).apply {
            setImageResource(R.drawable.explore_music_blur)
            scaleType = ImageView.ScaleType.CENTER_CROP
        }
        card.addView(musicArtwork, FrameLayout.LayoutParams(-1, -1))
        card.addView(View(this).apply { setBackgroundColor(0x55000000) }, FrameLayout.LayoutParams(-1, -1))
        val content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(12), dp(12), dp(12), dp(9))
        }
        content.addView(TextView(this).apply {
            text = "Cinnamon Girl"
            setTextColor(Color.WHITE)
            textSize = 13f
            typeface = Typeface.create("sans-serif", Typeface.BOLD)
            maxLines = 1
        })
        content.addView(TextView(this).apply {
            text = "Lana Del Rey"
            setTextColor(Color.rgb(211, 211, 211))
            textSize = 11f
            maxLines = 1
            setPadding(0, dp(2), 0, 0)
        })
        val controls = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
        }
        controls.addView(iconButton("previous", "Anterior", 36) { }, LinearLayout.LayoutParams(0, dp(36), 1f))
        playerButton = iconButton("play", "Reproduzir", 44) {
            playerPlaying = !playerPlaying
            playerButton.setImageDrawable(NativeKotlinIcons.drawable(this, if (playerPlaying) "pause" else "play", Color.WHITE))
            playerButton.contentDescription = if (playerPlaying) "Pausar" else "Reproduzir"
        }
        controls.addView(playerButton, LinearLayout.LayoutParams(0, dp(44), 1f))
        controls.addView(iconButton("next", "Seguinte", 36) { }, LinearLayout.LayoutParams(0, dp(36), 1f))
        content.addView(controls, LinearLayout.LayoutParams(-1, 0, 1f).apply { topMargin = dp(10) })
        val progressRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val track = View(this).apply {
            background = rounded(Color.rgb(180, 180, 180), 3)
        }
        val thumb = View(this).apply {
            background = rounded(Color.WHITE, 8)
            elevation = dp(2).toFloat()
        }
        val seekFrame = FrameLayout(this)
        seekFrame.addView(track, FrameLayout.LayoutParams(-1, dp(3), Gravity.CENTER_VERTICAL))
        seekFrame.addView(thumb, FrameLayout.LayoutParams(dp(9), dp(9), Gravity.CENTER_VERTICAL).apply { leftMargin = 0 })
        progressRow.addView(seekFrame, LinearLayout.LayoutParams(-1, dp(12)))
        content.addView(progressRow, LinearLayout.LayoutParams(-1, dp(14)))
        card.addView(content, FrameLayout.LayoutParams(-1, -1))
        card.setOnClickListener { openMusicPicker() }
        return card
    }

    private fun renderPanel() {
        contentPanel.removeAllViews()
        val panel = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(15), dp(14), dp(15), dp(18))
            background = rounded(surface, 30)
        }
        panel.addView(TextView(this).apply {
            text = if (activeTab == ExploreTab.FILES) "Files" else "Tools"
            setTextColor(textPrimary)
            textSize = 18f
            typeface = Typeface.create("sans-serif", Typeface.BOLD)
            includeFontPadding = false
        }, LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(19) })
        val rows = if (activeTab == ExploreTab.FILES) {
            listOf(
                listOf(
                    Category("Downloads", "download", Color.rgb(79, 132, 180)) { openDownloads() },
                    Category("Documents", "document", Color.rgb(174, 148, 65)) { openDocumentPicker() },
                    Category("Gallery", "gallery", Color.rgb(61, 151, 130)) { openMediaPicker("image/*") },
                    Category("Music", "music", Color.rgb(180, 80, 111)) { openMusicPicker() },
                ),
                listOf(Category("Videos", "video", Color.rgb(126, 94, 154)) { openMediaPicker("video/*") }),
            )
        } else {
            listOf(
                listOf(
                    Category("History", "history", Color.rgb(79, 132, 180)) { openBrowserList(false) },
                    Category("Bookmarks", "bookmark", Color.rgb(174, 148, 65)) { openBrowserList(true) },
                    Category("Extensions", "extension", Color.rgb(61, 151, 130)) { openBrowserTools("extensions") },
                    Category("Settings", "settings", Color.rgb(180, 80, 111)) { openBrowserTools("settings") },
                ),
                listOf(Category("New tab", "add", Color.rgb(126, 94, 154)) { openBrowser("https://www.google.com/") }),
            )
        }
        rows.forEach { categories ->
            val line = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.TOP }
            categories.forEach { category ->
                line.addView(categoryCell(category), LinearLayout.LayoutParams(0, dp(86), 1f))
            }
            repeat((4 - categories.size).coerceAtLeast(0)) {
                line.addView(View(this), LinearLayout.LayoutParams(0, dp(86), 1f))
            }
            panel.addView(line, LinearLayout.LayoutParams(-1, dp(86)))
            if (categories !== rows.last()) panel.addView(View(this), LinearLayout.LayoutParams(1, dp(2)))
        }
        contentPanel.addView(panel, LinearLayout.LayoutParams(-1, -2))
    }

    private data class Category(val title: String, val icon: String, val color: Int, val action: () -> Unit)

    private fun categoryCell(item: Category): View {
        val column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL
            isClickable = true
            isFocusable = true
            setOnClickListener { item.action() }
        }
        val circle = FrameLayout(this).apply {
            background = rounded(item.color, 50)
            addView(ImageView(this@MainActivity).apply {
                setImageDrawable(NativeKotlinIcons.drawable(this@MainActivity, item.icon, Color.WHITE, dp(26)))
                scaleType = ImageView.ScaleType.FIT_CENTER
            }, FrameLayout.LayoutParams(dp(26), dp(26), Gravity.CENTER))
        }
        column.addView(circle, LinearLayout.LayoutParams(dp(48), dp(48)))
        column.addView(TextView(this).apply {
            text = item.title
            textSize = 11.5f
            setTextColor(textPrimary)
            gravity = Gravity.CENTER
            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
            maxLines = 1
            setPadding(0, dp(4), 0, 0)
        }, LinearLayout.LayoutParams(-1, -2))
        return column
    }

    private fun buildBottomNavigation(): View {
        val wrap = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(black)
        }
        wrap.addView(View(this).apply { setBackgroundColor(Color.rgb(28, 28, 28)) }, LinearLayout.LayoutParams(-1, dp(1)))
        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            setPadding(dp(28), dp(5), dp(28), dp(5))
        }
        val home = iconButton("home", "Browser", 44) {
            val last = NativeBrowserData.tabs(this).firstOrNull { !it.incognito }?.url
            openBrowser(last?.takeIf { it.startsWith("http") } ?: "https://www.google.com/")
        }
        row.addView(home, LinearLayout.LayoutParams(0, dp(48), 1f))
        val selected = FrameLayout(this).apply {
            background = rounded(Color.rgb(39, 39, 39), 30)
            addView(ImageView(this@MainActivity).apply {
                setImageDrawable(NativeKotlinIcons.drawable(this@MainActivity, "grid", Color.WHITE, dp(25)))
                scaleType = ImageView.ScaleType.CENTER_INSIDE
            }, FrameLayout.LayoutParams(dp(52), dp(40), Gravity.CENTER))
        }
        row.addView(selected, LinearLayout.LayoutParams(0, dp(48), 1f))
        val profile = iconButton("user", "Perfil e definições", 44) { showProfileMenu() }
        row.addView(profile, LinearLayout.LayoutParams(0, dp(48), 1f))
        wrap.addView(row, LinearLayout.LayoutParams(-1, dp(70)))
        return wrap
    }

    private fun iconButton(name: String, description: String, size: Int, action: () -> Unit): ImageButton =
        ImageButton(this).apply {
            setImageDrawable(NativeKotlinIcons.drawable(this@MainActivity, name, Color.WHITE, dp(24)))
            contentDescription = description
            scaleType = ImageView.ScaleType.CENTER
            background = android.graphics.drawable.RippleDrawable(
                android.content.res.ColorStateList.valueOf(0x22FFFFFF),
                rounded(Color.TRANSPARENT, 24), null,
            )
            setPadding(dp(7), dp(7), dp(7), dp(7))
            setOnClickListener { action() }
        }

    private fun showSearchDialog() {
        val field = EditText(this).apply {
            hint = "Pesquisar ou introduzir endereço"
            setSingleLine(true)
            imeOptions = EditorInfo.IME_ACTION_GO
            textSize = 16f
            setTextColor(Color.WHITE)
            setHintTextColor(textSecondary)
        }
        val dialog = materialAlertDialogBuilder()
            .setTitle("Pesquisar")
            .setView(field)
            .setNegativeButton("Cancelar", null)
            .setPositiveButton("Abrir", null)
            .create()
        dialog.setOnShowListener {
            dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener {
                val value = field.text?.toString().orEmpty().trim()
                if (value.isBlank()) return@setOnClickListener
                dialog.dismiss()
                openBrowser(normalizeAddress(value))
            }
            field.setOnEditorActionListener { _, actionId, _ ->
                if (actionId == EditorInfo.IME_ACTION_GO) {
                    dialog.getButton(AlertDialog.BUTTON_POSITIVE).performClick(); true
                } else false
            }
        }
        dialog.show()
        applyExploreModalColors(dialog)
    }

    private fun showProfileMenu() {
        showExploreMaterialAlert(
            materialAlertDialogBuilder()
            .setItems(arrayOf("Definições do browser", "Histórico", "Favoritos", "Extensões")) { _, which ->
                when (which) {
                    0 -> openBrowserTools("settings")
                    1 -> openBrowserList(false)
                    2 -> openBrowserList(true)
                    3 -> openBrowserTools("extensions")
                }
            },
        )
    }

    private fun materialAlertDialogBuilder(): MaterialAlertDialogBuilder =
        MaterialAlertDialogBuilder(this, R.style.ThemeOverlay_BrowseIt_MaterialAlertDialog_Black)

    private fun applyExploreModalColors(dialog: AlertDialog) {
        dialog.window?.let { window ->
            window.navigationBarColor = Color.rgb(18, 18, 18)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                window.isNavigationBarContrastEnforced = false
            }
            WindowInsetsControllerCompat(window, window.decorView).isAppearanceLightNavigationBars = false
        }
    }

    private fun showExploreMaterialAlert(builder: MaterialAlertDialogBuilder): AlertDialog {
        val dialog = builder.create()
        dialog.show()
        applyExploreModalColors(dialog)
        return dialog
    }

    private fun openBrowserTools(action: String) {
        val intent = Intent(this, OrbitBrowserActivity::class.java).apply {
            putExtra(OrbitBrowserActivity.EXTRA_URL, "https://www.google.com/")
            putExtra(OrbitBrowserActivity.EXTRA_TAB_ID, UUID.randomUUID().toString())
            putExtra(OrbitBrowserActivity.EXTRA_TAB_COUNT, 1)
            putExtra(OrbitBrowserActivity.EXTRA_NATIVE_ACTION, action)
        }
        startActivity(intent)
    }

    private fun openBrowserList(bookmarks: Boolean) {
        val intent = Intent(this, OrbitBrowserActivity::class.java).apply {
            putExtra(OrbitBrowserActivity.EXTRA_URL, "https://www.google.com/")
            putExtra(OrbitBrowserActivity.EXTRA_TAB_ID, UUID.randomUUID().toString())
            putExtra(OrbitBrowserActivity.EXTRA_TAB_COUNT, 1)
            putExtra(OrbitBrowserActivity.EXTRA_NATIVE_ACTION, if (bookmarks) "bookmarks" else "history")
        }
        startActivity(intent)
    }

    private fun openBrowser(url: String, incognito: Boolean = false) {
        val intent = Intent(this, OrbitBrowserActivity::class.java).apply {
            putExtra(OrbitBrowserActivity.EXTRA_URL, url)
            putExtra(OrbitBrowserActivity.EXTRA_TAB_ID, UUID.randomUUID().toString())
            putExtra(OrbitBrowserActivity.EXTRA_TAB_COUNT, 1)
            putExtra(OrbitBrowserActivity.EXTRA_INCOGNITO, incognito)
        }
        startActivity(intent)
    }

    private fun openDownloads() {
        runCatching { startActivity(Intent(DownloadManager.ACTION_VIEW_DOWNLOADS)) }
            .onFailure { Toast.makeText(this, "Não foi possível abrir Transferências", Toast.LENGTH_SHORT).show() }
    }

    private fun openDocumentPicker() = launchPicker("application/*")
    private fun openMediaPicker(type: String) = launchPicker(type)
    private fun openMusicPicker() = launchPicker("audio/*")

    private fun launchPicker(type: String) {
        runCatching {
            startActivity(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                this.type = type
            })
        }.onFailure { Toast.makeText(this, "Não foi possível abrir o seletor de ficheiros", Toast.LENGTH_SHORT).show() }
    }

    private fun normalizeAddress(value: String): String {
        val trimmed = value.trim()
        val looksLikeUrl = trimmed.contains('.') && !trimmed.contains(' ')
        return when {
            trimmed.startsWith("https://") || trimmed.startsWith("http://") -> trimmed
            looksLikeUrl -> "https://$trimmed"
            else -> "https://www.google.com/search?q=${Uri.encode(trimmed)}"
        }
    }

    private fun rounded(color: Int, radiusDp: Int): GradientDrawable = GradientDrawable().apply {
        shape = GradientDrawable.RECTANGLE
        cornerRadius = dp(radiusDp).toFloat()
        setColor(color)
    }

    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).roundToInt()
}
