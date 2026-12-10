package com.looply.browser.app

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.widget.TextView
import android.view.Gravity
import android.graphics.Color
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
    private val solarBySymbol = mapOf(
        "home" to "home-smile-linear",
        "more_vert" to "menu-dots-linear",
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
        "text_decrease" to "magnifer-zoom-out-linear",
        "text_increase" to "magnifer-zoom-in-linear",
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

    private fun solarSvg(context: Context, name: String, color: Int): SVG {
        val slug = solarBySymbol[name] ?: "info-circle-linear"
        val lookup = FlutterInjector.instance().flutterLoader()
            .getLookupKeyForAsset("assets/icons/solar/$slug.svg")
        val source = context.assets.open(lookup).bufferedReader(Charsets.UTF_8).use { it.readText() }
        val hex = String.format(Locale.US, "#%06X", color and 0x00FFFFFF)
        val tinted = source.replace("currentColor", hex, ignoreCase = true)
            .replace("#000000", hex, ignoreCase = true)
        return SVG.getFromString(tinted)
    }

    private fun solarBitmap(context: Context, name: String, color: Int, sizePx: Int): Bitmap {
        val dimension = sizePx.coerceAtLeast(1)
        val bitmap = Bitmap.createBitmap(dimension, dimension, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val svg = solarSvg(context, name, color)
        svg.documentWidth = dimension.toFloat()
        svg.documentHeight = dimension.toFloat()
        svg.renderToCanvas(canvas, RectF(0f, 0f, dimension.toFloat(), dimension.toFloat()))
        return bitmap
    }

    fun glyph(name: String): String = ""

    fun textView(
        context: Context,
        name: String,
        color: Int,
        sizeSp: Float,
        description: String? = null,
    ): TextView {
        val sizePx = (sizeSp * context.resources.displayMetrics.density).roundToInt().coerceAtLeast(1)
        val drawable = BitmapDrawable(context.resources, solarBitmap(context, name, color, sizePx)).apply {
            setBounds(0, 0, sizePx, sizePx)
        }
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

    fun bitmapDrawable(context: Context, name: String, color: Int, sizePx: Int): Drawable =
        BitmapDrawable(context.resources, solarBitmap(context, name, color, sizePx))

    fun menuOptionsDrawable(context: Context, color: Int, sizePx: Int): Drawable =
        bitmapDrawable(context, "more_vert", color, sizePx)

    /** Usa um quadrado Solar de contorno com a contagem de abas centrada. */
    fun tabsCounterDrawable(context: Context, count: Int, color: Int, sizePx: Int): Drawable {
        val dimension = sizePx.coerceAtLeast(1)
        val bitmap = solarBitmap(context, "tab", color, dimension)
        val canvas = Canvas(bitmap)
        val text = if (count > 99) "99+" else count.toString()
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            this.color = color
            textAlign = Paint.Align.CENTER
            textSize = dimension * .36f
            typeface = Typeface.DEFAULT_BOLD
        }
        val baseline = dimension / 2f - (paint.ascent() + paint.descent()) / 2f
        canvas.drawText(text, dimension / 2f, baseline, paint)
        return BitmapDrawable(context.resources, bitmap)
    }
}
