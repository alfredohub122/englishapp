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
import android.graphics.PorterDuff
import kotlin.math.roundToInt
import java.util.Locale
import com.caverock.androidsvg.SVG
import com.looply.browser.app.icons.svg.regular.TABS_COUNTER_SVG
import io.flutter.FlutterInjector

/**
 * Ícones do browser nativo renderizados a partir dos SVGs fornecidos para o BrowseIt.
 * A rasterização é feita por AndroidSVG para manter compatibilidade com ImageView/TextView.
 */
internal object MaterialSymbolsRounded {
    private val assetBySymbol = mapOf(
        "home" to "home-bold",
        "more_vert" to "menu-options",
        "arrow_upward" to "back",
        "arrow_downward" to "downloads",
        "close" to "close",
        "arrow_back" to "back",
        "arrow_forward" to "share",
        "add" to "plus",
        "add_box" to "plus",
        "tab" to "tabs-counter",
        "bookmark" to "bookmarks",
        "bookmarks" to "bookmarks",
        "history" to "history",
        "download" to "downloads",
        "refresh" to "refresh",
        "search" to "search-engine",
        "desktop_windows" to "desktop",
        "translate" to "language",
        "text_decrease" to "zoom-out",
        "text_increase" to "zoom-in",
        "text_fields" to "paper",
        "zoom_in" to "zoom-in",
        "print" to "printer",
        "content_copy" to "paper",
        "share" to "share",
        "info" to "info",
        "settings" to "settings",
        "open_in_new" to "link",
        "link" to "link",
        "archive" to "import",
        "code" to "code",
        "code_blocks" to "code",
        "visibility" to "eye",
        "play_circle" to "play",
        "image" to "photo",
        "audio_file" to "music",
        "description" to "document-text",
        "chevron_left" to "back",
        "chevron_right" to "chevron-right",
        "play_arrow" to "play",
        "pause" to "pause",
        "star" to "bookmarks",
        "domino_mask" to "incognito-bold",
    )

    private fun svgBitmap(context: Context, name: String, color: Int, sizePx: Int): Bitmap {
        val dimension = sizePx.coerceAtLeast(1)
        val bitmap = Bitmap.createBitmap(dimension, dimension, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val loader = FlutterInjector.instance().flutterLoader()
        val assetName = assetBySymbol[name] ?: "info"
        val assetPath = "assets/icons/svg/app/$assetName.svg"
        val assetKey = loader.getLookupKeyForAsset(assetPath)
        val markup = context.assets.open(assetKey).bufferedReader(Charsets.UTF_8).use { it.readText() }
        val hex = String.format(Locale.US, "#%06X", color and 0x00FFFFFF)
        val tinted = markup.replace("currentColor", hex)
        val svg = SVG.getFromString(tinted)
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
        val icon = BitmapDrawable(context.resources, svgBitmap(context, name, color, sizePx)).apply {
            setBounds(0, 0, sizePx, sizePx)
        }
        return TextView(context).apply {
            text = ""
            gravity = Gravity.CENTER
            setCompoundDrawables(null, icon, null, null)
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

    fun bitmapDrawable(
        context: Context,
        name: String,
        color: Int,
        sizePx: Int,
    ): Drawable = BitmapDrawable(context.resources, svgBitmap(context, name, color, sizePx))

    private fun menuOptionsSvg(context: Context, color: Int): SVG {
        val loader = FlutterInjector.instance().flutterLoader()
        val assetKey = loader.getLookupKeyForAsset("assets/icons/svg/regular/menu-options.svg")
        val markup = context.assets.open(assetKey).bufferedReader(Charsets.UTF_8).use { it.readText() }
        val hex = String.format(Locale.US, "#%06X", color and 0x00FFFFFF)
        val rgb = "rgb(${android.graphics.Color.red(color)}," +
            "${android.graphics.Color.green(color)}," +
            "${android.graphics.Color.blue(color)})"
        return SVG.getFromString(
            markup.replace("#000000", hex).replace("rgb(0,0,0)", rgb)
        )
    }

    fun menuOptionsDrawable(context: Context, color: Int, sizePx: Int): Drawable {
        val dimension = sizePx.coerceAtLeast(1)
        val bitmap = Bitmap.createBitmap(dimension, dimension, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val svg = menuOptionsSvg(context, color)
        svg.documentWidth = dimension.toFloat()
        svg.documentHeight = dimension.toFloat()
        svg.renderToCanvas(canvas, RectF(0f, 0f, dimension.toFloat(), dimension.toFloat()))
        return BitmapDrawable(context.resources, bitmap)
    }

    private fun tabsCounterSvg(color: Int): SVG {
        val hex = String.format(
            Locale.US,
            "#%06X",
            color and 0x00FFFFFF
        )
        val rgb = "rgb(${android.graphics.Color.red(color)}," +
            "${android.graphics.Color.green(color)}," +
            "${android.graphics.Color.blue(color)})"

        // O SVG de origem contém preto fixo em fill/stroke. Substitui pela
        // cor efetiva da barra antes de rasterizar, incluindo o modo escuro.
        val tintedMarkup = TABS_COUNTER_SVG
            .replace("#000000", hex)
            .replace("rgb(0,0,0)", rgb)

        return SVG.getFromString(tintedMarkup)
    }

    /**
     * Desenha o quadrado tabs-counter.svg com o número de abas centralizado
     * dentro dele, equivalente ao widget _TabsCountIcon do lado Flutter.
     */
    fun tabsCounterDrawable(
        context: Context,
        count: Int,
        color: Int,
        sizePx: Int,
    ): Drawable {
        val dimension = sizePx.coerceAtLeast(1)
        val bitmap = Bitmap.createBitmap(dimension, dimension, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)

        val svg = tabsCounterSvg(color)
        svg.documentWidth = dimension.toFloat()
        svg.documentHeight = dimension.toFloat()
        svg.renderToCanvas(canvas, RectF(0f, 0f, dimension.toFloat(), dimension.toFloat()))

        val text = if (count > 99) "99+" else count.toString()
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            this.color = color
            textAlign = Paint.Align.CENTER
            textSize = dimension * .42f
            typeface = Typeface.DEFAULT_BOLD
        }
        val baseline = dimension / 2f - (paint.ascent() + paint.descent()) / 2f
        canvas.drawText(text, dimension / 2f, baseline, paint)

        return BitmapDrawable(context.resources, bitmap)
    }
}
