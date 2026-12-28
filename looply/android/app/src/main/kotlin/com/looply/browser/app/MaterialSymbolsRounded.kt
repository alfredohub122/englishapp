package com.looply.browser.app

import android.content.Context
import android.graphics.Canvas
import android.graphics.ColorFilter
import android.graphics.PixelFormat
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.drawable.Drawable
import android.widget.TextView
import android.view.Gravity
import android.graphics.Typeface
import java.util.Locale
import kotlin.math.roundToInt
import com.caverock.androidsvg.SVG
import io.flutter.FlutterInjector

/**
 * Ponte de compatibilidade: mantém a API usada pelo browser Kotlin e carrega
 * os símbolos vetoriais do catálogo SVG partilhado com a interface Flutter.
 * Os nomes históricos dos controlos nativos são resolvidos para caminhos
 * funcionais estáveis dentro de assets/icons/svg/.
 */
internal object MaterialSymbolsRounded {
    private val svgSourceCache = mutableMapOf<String, String>()

    private val assetBySymbol = mapOf(
        "home" to "navigation/home_outlined.svg",
        "more_vert" to "actions/more_vertical.svg",
        "menu" to "navigation/menu.svg",
        "arrow_upward" to "actions/arrow_up.svg",
        "arrow_downward" to "actions/arrow_down.svg",
        "close" to "actions/close.svg",
        "arrow_back" to "navigation/chevron_left.svg",
        "arrow_forward" to "navigation/chevron_right.svg",
        "chevron_left" to "navigation/chevron_left.svg",
        "chevron_right" to "navigation/chevron_right.svg",
        "add" to "actions/add_circle.svg",
        "add_box" to "actions/add_circle.svg",
        "tab" to "navigation/tabs.svg",
        "tabs" to "navigation/tabs.svg",
        "bookmark" to "actions/bookmark_filled.svg",
        "bookmarks" to "actions/bookmark_filled.svg",
        "history" to "actions/history_filled.svg",
        "download" to "files/download_filled.svg",
        "downloads" to "files/download_filled.svg",
        "refresh" to "actions/redo.svg",
        "search" to "browser/search.svg",
        "desktop_windows" to "browser/desktop.svg",
        "translate" to "settings/translate_filled.svg",
        "text_decrease" to "actions/remove_circle.svg",
        "text_increase" to "actions/add_circle.svg",
        "text_fields" to "actions/text.svg",
        "zoom_in" to "browser/zoom_in.svg",
        "zoom_out" to "browser/zoom_out.svg",
        "print" to "files/printer_filled.svg",
        "content_copy" to "actions/copy.svg",
        "share" to "actions/share.svg",
        "info" to "actions/info.svg",
        "settings" to "settings/settings_filled.svg",
        "open_in_new" to "browser/browser_filled.svg",
        "link" to "actions/link.svg",
        "archive" to "files/archive_filled.svg",
        "code" to "browser/code.svg",
        "code_blocks" to "browser/code.svg",
        "visibility" to "browser/eye.svg",
        "eye" to "browser/eye.svg",
        "play_circle" to "media/play_filled.svg",
        "play_arrow" to "media/play_filled.svg",
        "image" to "media/gallery_filled.svg",
        "audio_file" to "media/music_filled.svg",
        "description" to "files/document_text_filled.svg",
        "pause" to "media/pause_filled.svg",
        "star" to "actions/star.svg",
        "domino_mask" to "browser/incognito_outlined.svg",
        "extension" to "actions/extensions_filled.svg",
        "find" to "browser/find_in_page.svg",
        "football" to "actions/football.svg",
        "forward" to "navigation/chevron_right.svg",
        "site_info" to "actions/info.svg",
    )

    /**
     * Native controls must never crash OrbitBrowserActivity just because an
     * asset was omitted from an APK or a future icon rename was not bundled.
     * Keep a deterministic vector fallback for the critical tab/menu symbols
     * and a neutral info glyph for any other missing icon.
     */
    private fun fallbackSvg(name: String): String = when (name) {
        "tab" -> """
            <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">
              <rect x="3.5" y="3.5" width="17" height="17" rx="3" fill="none" stroke="#000000" stroke-width="1.8"/>
            </svg>
        """.trimIndent()
        "more_vert" -> """
            <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">
              <circle cx="12" cy="5" r="1.8" fill="#000000"/>
              <circle cx="12" cy="12" r="1.8" fill="#000000"/>
              <circle cx="12" cy="19" r="1.8" fill="#000000"/>
            </svg>
        """.trimIndent()
        "menu" -> """
            <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">
              <path d="M4 6h16M4 12h16M4 18h16" fill="none" stroke="#000000" stroke-width="1.8" stroke-linecap="round"/>
            </svg>
        """.trimIndent()
        else -> """
            <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">
              <circle cx="12" cy="12" r="8.5" fill="none" stroke="#000000" stroke-width="1.7"/>
              <path d="M12 10.5v5M12 7.5h.01" fill="none" stroke="#000000" stroke-width="1.9" stroke-linecap="round"/>
            </svg>
        """.trimIndent()
    }

    private fun iconSvg(context: Context, name: String, color: Int): SVG {
        val asset = assetBySymbol[name] ?: "actions/info.svg"
        val cacheKey = "assets/icons/svg/$asset"
        val source = synchronized(svgSourceCache) {
            svgSourceCache[cacheKey] ?: run {
                val loaded = try {
                    val lookup = FlutterInjector.instance().flutterLoader()
                        .getLookupKeyForAsset(cacheKey)
                    context.assets.open(lookup).bufferedReader(Charsets.UTF_8).use { it.readText() }
                } catch (_: Exception) {
                    fallbackSvg(name)
                }
                svgSourceCache[cacheKey] = loaded
                loaded
            }
        }
        val hex = String.format(Locale.US, "#%06X", color and 0x00FFFFFF)
        val tinted = source
            .replace("currentColor", hex, ignoreCase = true)
            .replace("#000000", hex, ignoreCase = true)
            .replace("#000", hex, ignoreCase = true)
        return try {
            SVG.getFromString(tinted)
        } catch (_: Exception) {
            SVG.getFromString(fallbackSvg(name).replace("#000000", hex, ignoreCase = true))
        }
    }

    private fun iconDrawable(context: Context, name: String, color: Int, sizePx: Int): Drawable {
        val svg = iconSvg(context, name, color)
        return NativeSvgDrawable(svg).apply {
            val dimension = sizePx.coerceAtLeast(1)
            setBounds(0, 0, dimension, dimension)
        }
    }

    private class NativeSvgDrawable(private val svg: SVG) : Drawable() {
        private val layerPaint = Paint(Paint.ANTI_ALIAS_FLAG)
        private var drawableAlpha = 255
        private var drawableColorFilter: ColorFilter? = null

        override fun draw(canvas: Canvas) {
            val area = bounds
            if (area.isEmpty) return
            svg.documentWidth = area.width().toFloat()
            svg.documentHeight = area.height().toFloat()
            val target = RectF(
                area.left.toFloat(), area.top.toFloat(),
                area.right.toFloat(), area.bottom.toFloat(),
            )
            try {
                if (drawableAlpha == 255 && drawableColorFilter == null) {
                    svg.renderToCanvas(canvas, target)
                } else {
                    layerPaint.alpha = drawableAlpha
                    layerPaint.colorFilter = drawableColorFilter
                    val save = canvas.saveLayer(
                        target.left, target.top, target.right, target.bottom, layerPaint,
                    )
                    try {
                        svg.renderToCanvas(canvas, target)
                    } finally {
                        canvas.restoreToCount(save)
                    }
                }
            } catch (_: Exception) {
                // An invalid third-party vector stays invisible rather than
                // replacing a real UI icon with a misleading placeholder.
            }
        }

        override fun setAlpha(alpha: Int) {
            drawableAlpha = alpha.coerceIn(0, 255)
            invalidateSelf()
        }

        override fun setColorFilter(colorFilter: ColorFilter?) {
            drawableColorFilter = colorFilter
            invalidateSelf()
        }

        @Deprecated("Deprecated in Android graphics APIs")
        override fun getOpacity(): Int = PixelFormat.TRANSLUCENT
    }

    private class TabsCounterSvgDrawable(
        private val icon: Drawable,
        private val label: String,
        color: Int,
    ) : Drawable() {
        private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            this.color = color
            textAlign = Paint.Align.CENTER
            typeface = Typeface.DEFAULT_BOLD
        }

        override fun draw(canvas: Canvas) {
            val area = bounds
            if (area.isEmpty) return
            icon.bounds = area
            icon.draw(canvas)
            textPaint.textSize = area.width() * if (label.length > 2) .315f else .4074f
            val baseline = area.exactCenterY() - (textPaint.ascent() + textPaint.descent()) / 2f
            canvas.drawText(label, area.exactCenterX(), baseline, textPaint)
        }

        override fun setAlpha(alpha: Int) {
            icon.alpha = alpha
            textPaint.alpha = alpha.coerceIn(0, 255)
            invalidateSelf()
        }

        override fun setColorFilter(colorFilter: ColorFilter?) {
            icon.colorFilter = colorFilter
            textPaint.colorFilter = colorFilter
            invalidateSelf()
        }

        @Deprecated("Deprecated in Android graphics APIs")
        override fun getOpacity(): Int = PixelFormat.TRANSLUCENT
    }


    fun textView(
        context: Context,
        name: String,
        color: Int,
        sizeSp: Float,
        description: String? = null,
    ): TextView {
        val sizePx = (sizeSp * context.resources.displayMetrics.density).roundToInt().coerceAtLeast(1)
        val drawable = iconDrawable(context, name, color, sizePx)
        return TextView(context).apply {
            text = ""
            gravity = Gravity.CENTER
            setCompoundDrawables(null, drawable, null, null)
            contentDescription = description
            isSingleLine = true
            includeFontPadding = false
            importantForAccessibility = if (description == null) {
                android.view.View.IMPORTANT_FOR_ACCESSIBILITY_NO
            } else {
                android.view.View.IMPORTANT_FOR_ACCESSIBILITY_YES
            }
        }
    }

    fun svgDrawable(context: Context, name: String, color: Int, sizePx: Int): Drawable =
        iconDrawable(context, name, color, sizePx)

    fun menuOptionsDrawable(context: Context, color: Int, sizePx: Int): Drawable =
        svgDrawable(context, "more_vert", color, sizePx)

    /** Desenha o contador como SVG + texto vetorial, sem bitmap intermédio. */
    fun tabsCounterDrawable(context: Context, count: Int, color: Int, sizePx: Int): Drawable {
        val text = if (count > 99) "99+" else count.toString()
        return TabsCounterSvgDrawable(
            svgDrawable(context, "tab", color, sizePx),
            text,
            color,
        ).apply {
            val dimension = sizePx.coerceAtLeast(1)
            setBounds(0, 0, dimension, dimension)
        }
    }
}
