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
 * Ponte de compatibilidade: mantém a API usada pelo browser Kotlin, mas todos
 * os símbolos visuais são carregados da coleção Solar incluída no APK.
 * Os nomes antigos do código nativo são convertidos para os slugs Solar usados
 * pelo AppSvgIcon do Flutter.
 */
internal object MaterialSymbolsRounded {
    private val svgSourceCache = mutableMapOf<String, String>()

    private val solarBySymbol = mapOf(
        "home" to "home-smile-linear",
        "more_vert" to "menu-dots-vertical-bold-duotone",
        "menu" to "menu-2-linear",
        "arrow_upward" to "alt-arrow-up-linear",
        "arrow_downward" to "download-minimalistic-bold-duotone",
        "close" to "close-linear",
        "arrow_back" to "alt-arrow-left-linear",
        "arrow_forward" to "alt-arrow-right-linear",
        "chevron_left" to "alt-arrow-left-linear",
        "chevron_right" to "alt-arrow-right-linear",
        "add" to "add-linear",
        "add_box" to "add-linear",
        "tab" to "square-linear",
        "tabs" to "square-linear",
        "bookmark" to "bookmark-linear",
        "bookmarks" to "bookmark-linear",
        "history" to "history-linear",
        "download" to "download-minimalistic-linear",
        "downloads" to "download-minimalistic-linear",
        "refresh" to "refresh-linear",
        "search" to "magnifer-linear",
        "desktop_windows" to "monitor-linear",
        "translate" to "translation-linear",
        "text_decrease" to "minus-circle-linear",
        "text_increase" to "add-circle-linear",
        "text_fields" to "document-linear",
        "zoom_in" to "magnifer-zoom-in-linear",
        "print" to "printer-linear",
        "content_copy" to "copy-linear",
        "share" to "share-linear",
        "info" to "info-circle-linear",
        "settings" to "settings-minimalistic-linear",
        "open_in_new" to "square-top-down-linear",
        "link" to "link-linear",
        "archive" to "archive-linear",
        "code" to "code-square-linear",
        "code_blocks" to "code-square-linear",
        "visibility" to "eye-linear",
        "play_circle" to "play-linear",
        "image" to "gallery-linear",
        "audio_file" to "music-library-2-linear",
        "description" to "document-text-linear",
        "play_arrow" to "play-linear",
        "pause" to "pause-linear",
        "star" to "star-linear",
        "domino_mask" to "incognito-linear",
        "extension" to "puzzle-linear",
        "find" to "text-search-linear",
        "football" to "football-linear",
        "forward" to "alt-arrow-right-linear",
        "site_info" to "info-circle-linear",
        "eye" to "eye-linear",
        "zoom_out" to "magnifer-zoom-out-linear",
    )

    /**
     * Native controls must never crash OrbitBrowserActivity just because an
     * asset was omitted from an APK or a future icon rename was not bundled.
     * Keep a deterministic vector fallback for the critical tab/menu symbols
     * and a neutral info glyph for any other missing icon.
     */
    private fun fallbackSvg(slug: String): String = when (slug) {
        "square-linear" -> """
            <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">
              <rect x="3.5" y="3.5" width="17" height="17" rx="2.2" fill="none" stroke="#000000" stroke-width="1.7"/>
            </svg>
        """.trimIndent()
        "menu-dots-vertical-bold-duotone" -> """
            <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">
              <circle cx="12" cy="5" r="2" fill="#000000"/>
              <circle cx="12" cy="12" r="2" fill="#000000"/>
              <circle cx="12" cy="19" r="2" fill="#000000"/>
            </svg>
        """.trimIndent()
        "menu-dots-linear" -> """
            <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">
              <circle cx="12" cy="5" r="1.7" fill="#000000"/>
              <circle cx="12" cy="12" r="1.7" fill="#000000"/>
              <circle cx="12" cy="19" r="1.7" fill="#000000"/>
            </svg>
        """.trimIndent()
        "menu-2-linear" -> """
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

    private fun solarSvg(context: Context, name: String, color: Int): SVG {
        val slug = solarBySymbol[name] ?: "info-circle-linear"
        val source = synchronized(svgSourceCache) {
            svgSourceCache[slug] ?: run {
                val loaded = try {
                    val lookup = FlutterInjector.instance().flutterLoader()
                        .getLookupKeyForAsset("assets/icons/svg/solar/$slug.svg")
                    context.assets.open(lookup).bufferedReader(Charsets.UTF_8).use { it.readText() }
                } catch (_: Exception) {
                    fallbackSvg(slug)
                }
                svgSourceCache[slug] = loaded
                loaded
            }
        }
        val hex = String.format(Locale.US, "#%06X", color and 0x00FFFFFF)
        val tinted = source.replace("currentColor", hex, ignoreCase = true)
            .replace("#000000", hex, ignoreCase = true)
        return try {
            SVG.getFromString(tinted)
        } catch (_: Exception) {
            SVG.getFromString(fallbackSvg(slug).replace("#000000", hex, ignoreCase = true))
        }
    }

    private fun solarDrawable(context: Context, name: String, color: Int, sizePx: Int): Drawable {
        val svg = solarSvg(context, name, color)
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
        val drawable = solarDrawable(context, name, color, sizePx)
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
        solarDrawable(context, name, color, sizePx)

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
