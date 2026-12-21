package com.looply.browser.app

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.drawable.Drawable
import android.graphics.PixelFormat
import android.view.Gravity
import android.widget.TextView
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Compatibilidade da API antiga do Orbit, agora desenhada integralmente em Kotlin.
 * Não usa Flutter, SVG, fontes externas, recursos Base64 ou ficheiros de ícones.
 */
internal object NativeKotlinIcons {
    fun drawable(context: Context, name: String, color: Int): Drawable =
        NativeVectorIcon(name, color)

    fun drawable(context: Context, name: String, color: Int, sizePx: Int): Drawable =
        NativeVectorIcon(name, color).apply {
            setBounds(0, 0, sizePx.coerceAtLeast(1), sizePx.coerceAtLeast(1))
        }

    fun textView(
        context: Context,
        name: String,
        color: Int,
        sizeSp: Float,
        description: String? = null,
    ): TextView {
        val px = (sizeSp * context.resources.displayMetrics.density).roundToInt().coerceAtLeast(1)
        val icon = drawable(context, name, color, px)
        return TextView(context).apply {
            text = ""
            gravity = Gravity.CENTER
            setCompoundDrawables(null, icon, null, null)
            contentDescription = description
            isSingleLine = true
            includeFontPadding = false
            importantForAccessibility = if (description == null) {
                android.view.View.IMPORTANT_FOR_ACCESSIBILITY_NO
            } else android.view.View.IMPORTANT_FOR_ACCESSIBILITY_YES
        }
    }

    fun tabsCounterDrawable(context: Context, count: Int, color: Int, sizePx: Int): Drawable =
        NativeTabCounterDrawable(color, count.coerceAtLeast(0).let { if (it > 99) "99+" else it.toString() })
            .apply { setBounds(0, 0, sizePx.coerceAtLeast(1), sizePx.coerceAtLeast(1)) }

    private class NativeVectorIcon(private val name: String, private val tint: Int) : Drawable() {
        private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = tint
            style = Paint.Style.STROKE
            strokeWidth = 1.8f
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
        }
        private val path = Path()
        private val rect = RectF()

        override fun draw(canvas: Canvas) {
            val b = bounds
            if (b.width() <= 0 || b.height() <= 0) return
            val save = canvas.save()
            canvas.translate(b.left.toFloat(), b.top.toFloat())
            val scale = min(b.width(), b.height()) / 24f
            canvas.scale(scale, scale)
            paint.color = tint
            paint.style = Paint.Style.STROKE
            paint.strokeWidth = 1.8f
            path.reset()
            when (name.lowercase()) {
                "home", "home-smile", "home-smile-linear" -> drawHome(canvas)
                "search", "magnifier", "magnifer-linear" -> drawSearch(canvas)
                "tabs", "tab", "square", "square-linear", "tabs-counter" -> drawTabs(canvas)
                "grid", "apps", "grid-view" -> drawGrid(canvas)
                "add", "add-box", "plus" -> drawPlus(canvas)
                "close", "x" -> drawClose(canvas)
                "arrow_back", "arrow-back", "back", "chevron_left", "alt-arrow-left-linear" -> drawArrow(canvas, false)
                "arrow_forward", "arrow-forward", "forward", "chevron_right", "alt-arrow-right-linear" -> drawArrow(canvas, true)
                "arrow_upward", "alt-arrow-up-linear" -> drawVerticalArrow(canvas, true)
                "arrow_downward", "download", "downloads", "download-minimalistic-linear", "download-minimalistic-bold-duotone" -> drawDownload(canvas)
                "refresh", "refresh-linear" -> drawRefresh(canvas)
                "bookmark", "bookmarks", "bookmark-linear" -> drawBookmark(canvas)
                "history", "history-linear", "clock" -> drawHistory(canvas)
                "more", "more_vert", "menu-dots-vertical-bold-duotone", "menu-dots-linear" -> drawMore(canvas)
                "menu", "menu-2-linear" -> drawMenu(canvas)
                "play", "play_arrow", "play-linear", "play_circle" -> drawPlay(canvas)
                "pause", "pause-linear" -> drawPause(canvas)
                "previous", "skip-previous" -> drawSkip(canvas, false)
                "next", "skip-next" -> drawSkip(canvas, true)
                "download-box" -> drawDownload(canvas)
                "document", "description", "document-text-linear", "text_fields" -> drawDocument(canvas)
                "gallery", "image", "gallery-linear" -> drawImage(canvas)
                "music", "audio_file", "music-library-2-linear" -> drawMusic(canvas)
                "video", "video-camera" -> drawVideo(canvas)
                "user", "profile", "user-circle" -> drawUser(canvas)
                "settings", "settings-minimalistic-linear" -> drawSettings(canvas)
                "shield", "security" -> drawShield(canvas)
                "lock" -> drawLock(canvas)
                "share", "share-linear" -> drawShare(canvas)
                "copy", "content_copy", "copy-linear" -> drawCopy(canvas)
                "info", "site_info", "info-circle-linear" -> drawInfo(canvas)
                "globe", "web" -> drawGlobe(canvas)
                "extension", "puzzle", "puzzle-linear" -> drawPuzzle(canvas)
                "translate", "translation-linear" -> drawTranslate(canvas)
                "find", "text-search-linear" -> drawSearch(canvas)
                "print", "printer-linear" -> drawDocument(canvas)
                "visibility", "eye", "eye-linear" -> drawEye(canvas)
                "zoom_in", "magnifer-zoom-in-linear" -> drawZoom(canvas, true)
                "zoom_out", "magnifer-zoom-out-linear" -> drawZoom(canvas, false)
                "open_in_new", "square-top-down-linear" -> drawOpenNew(canvas)
                "link", "link-linear" -> drawLink(canvas)
                "code", "code_blocks", "code-square-linear" -> drawCode(canvas)
                "image_file" -> drawImage(canvas)
                else -> drawInfo(canvas)
            }
            canvas.restoreToCount(save)
        }

        private fun line(c: Canvas, x1: Float, y1: Float, x2: Float, y2: Float) = c.drawLine(x1, y1, x2, y2, paint)
        private fun circle(c: Canvas, x: Float, y: Float, r: Float) = c.drawCircle(x, y, r, paint)
        private fun arc(c: Canvas, l: Float, t: Float, r: Float, b: Float, start: Float, sweep: Float) {
            c.drawArc(RectF(l, t, r, b), start, sweep, false, paint)
        }
        private fun strokePath(c: Canvas, vararg points: Float) {
            path.reset()
            if (points.size < 4) return
            path.moveTo(points[0], points[1])
            var i = 2
            while (i + 1 < points.size) { path.lineTo(points[i], points[i + 1]); i += 2 }
            c.drawPath(path, paint)
        }
        private fun filledPath(c: Canvas, points: FloatArray) {
            path.reset(); path.moveTo(points[0], points[1])
            var i = 2
            while (i + 1 < points.size) { path.lineTo(points[i], points[i + 1]); i += 2 }
            path.close(); val old = paint.style; paint.style = Paint.Style.FILL; c.drawPath(path, paint); paint.style = old
        }
        private fun drawHome(c: Canvas) {
            strokePath(c, 3f, 10f, 12f, 3f, 21f, 10f, 21f, 20f, 14f, 20f, 14f, 14f, 10f, 14f, 10f, 20f, 3f, 20f, 3f, 10f)
            arc(c, 8.1f, 15.2f, 15.9f, 22f, 205f, 130f)
        }
        private fun drawSearch(c: Canvas) { circle(c, 10.6f, 10.6f, 7.2f); line(c, 16f, 16f, 21.2f, 21.2f) }
        private fun drawTabs(c: Canvas) { c.drawRoundRect(3.5f, 3.5f, 20.5f, 20.5f, 3.2f, 3.2f, paint) }
        private fun drawGrid(c: Canvas) {
            val old = paint.style; paint.style = Paint.Style.FILL
            c.drawRoundRect(3f, 3f, 10f, 10f, 2.2f, 2.2f, paint)
            c.drawRoundRect(14f, 3f, 21f, 10f, 2.2f, 2.2f, paint)
            c.drawRoundRect(3f, 14f, 10f, 21f, 2.2f, 2.2f, paint)
            c.drawRoundRect(14f, 14f, 21f, 21f, 2.2f, 2.2f, paint)
            paint.style = old
        }
        private fun drawPlus(c: Canvas) { line(c, 12f, 4f, 12f, 20f); line(c, 4f, 12f, 20f, 12f) }
        private fun drawClose(c: Canvas) { line(c, 5f, 5f, 19f, 19f); line(c, 19f, 5f, 5f, 19f) }
        private fun drawArrow(c: Canvas, right: Boolean) {
            if (right) { line(c, 4f, 12f, 20f, 12f); line(c, 13f, 5f, 20f, 12f); line(c, 13f, 19f, 20f, 12f) }
            else { line(c, 20f, 12f, 4f, 12f); line(c, 11f, 5f, 4f, 12f); line(c, 11f, 19f, 4f, 12f) }
        }
        private fun drawVerticalArrow(c: Canvas, up: Boolean) {
            if (up) { line(c, 12f, 20f, 12f, 4f); line(c, 5f, 11f, 12f, 4f); line(c, 19f, 11f, 12f, 4f) }
            else drawDownload(c)
        }
        private fun drawDownload(c: Canvas) {
            line(c, 12f, 3f, 12f, 15f); line(c, 7f, 10f, 12f, 15f); line(c, 17f, 10f, 12f, 15f)
            line(c, 4f, 17f, 4f, 20f); line(c, 4f, 20f, 20f, 20f); line(c, 20f, 20f, 20f, 17f)
        }
        private fun drawRefresh(c: Canvas) {
            arc(c, 4f, 4f, 20f, 20f, 205f, 250f)
            line(c, 4.2f, 5.3f, 4.2f, 10f); line(c, 4.2f, 5.3f, 9f, 5.3f)
            line(c, 19.8f, 18.7f, 19.8f, 14f); line(c, 19.8f, 18.7f, 15f, 18.7f)
        }
        private fun drawBookmark(c: Canvas) {
            path.reset(); path.moveTo(6f, 3.5f); path.lineTo(18f, 3.5f); path.lineTo(18f, 21f); path.lineTo(12f, 16.7f); path.lineTo(6f, 21f); path.close(); c.drawPath(path, paint)
        }
        private fun drawHistory(c: Canvas) { circle(c, 12f, 12f, 8.5f); line(c, 12f, 6.5f, 12f, 12f); line(c, 12f, 12f, 16.5f, 14.7f); line(c, 3f, 7f, 5.5f, 7f); line(c, 3f, 7f, 3f, 4.5f) }
        private fun drawMore(c: Canvas) { val old = paint.style; paint.style = Paint.Style.FILL; c.drawCircle(12f, 5f, 1.7f, paint); c.drawCircle(12f, 12f, 1.7f, paint); c.drawCircle(12f, 19f, 1.7f, paint); paint.style = old }
        private fun drawMenu(c: Canvas) { line(c, 4f, 6f, 20f, 6f); line(c, 4f, 12f, 20f, 12f); line(c, 4f, 18f, 20f, 18f) }
        private fun drawPlay(c: Canvas) { filledPath(c, floatArrayOf(7f, 4f, 19.5f, 12f, 7f, 20f)) }
        private fun drawPause(c: Canvas) { val old = paint.style; paint.style = Paint.Style.FILL; c.drawRoundRect(6f, 4f, 10f, 20f, 1f, 1f, paint); c.drawRoundRect(14f, 4f, 18f, 20f, 1f, 1f, paint); paint.style = old }
        private fun drawSkip(c: Canvas, next: Boolean) { val old = paint.style; paint.style = Paint.Style.FILL; if (next) { filledPath(c, floatArrayOf(4f, 5f, 17f, 12f, 4f, 19f)); line(c, 20f, 5f, 20f, 19f) } else { filledPath(c, floatArrayOf(20f, 5f, 7f, 12f, 20f, 19f)); line(c, 4f, 5f, 4f, 19f) }; paint.style = old }
        private fun drawDocument(c: Canvas) { c.drawRoundRect(5f, 3f, 19f, 21f, 2f, 2f, paint); line(c, 8f, 8f, 16f, 8f); line(c, 8f, 12f, 16f, 12f); line(c, 8f, 16f, 14f, 16f) }
        private fun drawImage(c: Canvas) { c.drawRoundRect(3f, 4f, 21f, 20f, 3f, 3f, paint); circle(c, 9f, 9f, 1.7f); strokePath(c, 5f, 17f, 10f, 12f, 13f, 15f, 16f, 12f, 19f, 16f) }
        private fun drawMusic(c: Canvas) { c.drawRoundRect(4f, 3f, 20f, 21f, 3f, 3f, paint); line(c, 14f, 6f, 14f, 15f); line(c, 14f, 6f, 18f, 5f); circle(c, 11f, 16.5f, 2f); circle(c, 16.5f, 15.5f, 1.7f) }
        private fun drawVideo(c: Canvas) { c.drawRoundRect(3f, 6f, 16f, 18f, 2f, 2f, paint); strokePath(c, 16f, 10f, 21f, 7f, 21f, 17f, 16f, 14f, 16f, 10f) }
        private fun drawUser(c: Canvas) { circle(c, 12f, 8f, 3.5f); arc(c, 4f, 12f, 20f, 22f, 180f, 180f); circle(c, 12f, 12f, 9.5f) }
        private fun drawSettings(c: Canvas) { circle(c, 12f, 12f, 3f); for (i in 0..7) { val a = i * 45f * Math.PI / 180.0; val x1 = 12f + (7.5 * kotlin.math.cos(a)).toFloat(); val y1 = 12f + (7.5 * kotlin.math.sin(a)).toFloat(); val x2 = 12f + (10 * kotlin.math.cos(a)).toFloat(); val y2 = 12f + (10 * kotlin.math.sin(a)).toFloat(); line(c, x1, y1, x2, y2) } }
        private fun drawShield(c: Canvas) { strokePath(c, 12f, 3f, 19f, 6f, 18f, 14f, 12f, 21f, 6f, 14f, 5f, 6f, 12f, 3f); line(c, 9f, 12f, 11f, 14f); line(c, 11f, 14f, 15.5f, 9f) }
        private fun drawLock(c: Canvas) { c.drawRoundRect(4f, 10f, 20f, 21f, 2f, 2f, paint); arc(c, 7f, 3f, 17f, 15f, 180f, 180f); line(c, 12f, 14f, 12f, 17f) }
        private fun drawShare(c: Canvas) { circle(c, 18f, 5f, 2.4f); circle(c, 6f, 12f, 2.4f); circle(c, 18f, 19f, 2.4f); line(c, 8f, 11f, 16f, 6f); line(c, 8f, 13f, 16f, 18f) }
        private fun drawCopy(c: Canvas) { c.drawRoundRect(8f, 4f, 20f, 17f, 2f, 2f, paint); c.drawRoundRect(4f, 8f, 16f, 21f, 2f, 2f, paint) }
        private fun drawInfo(c: Canvas) { circle(c, 12f, 12f, 9f); line(c, 12f, 10f, 12f, 16f); paint.style = Paint.Style.FILL; c.drawCircle(12f, 7f, 1f, paint); paint.style = Paint.Style.STROKE }
        private fun drawGlobe(c: Canvas) { circle(c, 12f, 12f, 9f); arc(c, 7f, 3f, 17f, 21f, 90f, 180f); arc(c, 7f, 3f, 17f, 21f, 270f, 180f); line(c, 3.5f, 12f, 20.5f, 12f) }
        private fun drawPuzzle(c: Canvas) { strokePath(c, 4f, 4f, 9f, 4f, 9f, 7f, 12f, 7f, 12f, 4f, 20f, 4f, 20f, 10f, 17f, 10f, 17f, 13f, 20f, 13f, 20f, 20f, 13f, 20f, 13f, 17f, 10f, 17f, 10f, 20f, 4f, 20f, 4f, 4f) }
        private fun drawTranslate(c: Canvas) { circle(c, 8f, 8f, 4f); circle(c, 16f, 16f, 4f); line(c, 4f, 16f, 12f, 16f); line(c, 12f, 8f, 20f, 8f) }
        private fun drawEye(c: Canvas) { path.reset(); path.moveTo(2.5f, 12f); path.quadTo(12f, 2f, 21.5f, 12f); path.quadTo(12f, 22f, 2.5f, 12f); c.drawPath(path, paint); circle(c, 12f, 12f, 3.2f) }
        private fun drawZoom(c: Canvas, plus: Boolean) { drawSearch(c); line(c, 17f, 7f, 20f, 7f); if (plus) line(c, 18.5f, 5.5f, 18.5f, 8.5f) }
        private fun drawOpenNew(c: Canvas) { c.drawRoundRect(3f, 7f, 17f, 21f, 2f, 2f, paint); line(c, 10f, 4f, 20f, 4f); line(c, 20f, 4f, 20f, 14f); line(c, 20f, 4f, 11f, 13f) }
        private fun drawLink(c: Canvas) { arc(c, 3f, 5f, 15f, 17f, 315f, 190f); arc(c, 9f, 7f, 21f, 19f, 135f, 190f); line(c, 8f, 14f, 16f, 10f) }
        private fun drawCode(c: Canvas) { strokePath(c, 8f, 6f, 3f, 12f, 8f, 18f); strokePath(c, 16f, 6f, 21f, 12f, 16f, 18f); line(c, 14f, 4f, 10f, 20f) }

        override fun setAlpha(alpha: Int) { paint.alpha = alpha; invalidateSelf() }
        override fun setColorFilter(colorFilter: android.graphics.ColorFilter?) { paint.colorFilter = colorFilter; invalidateSelf() }
        @Deprecated("Deprecated in Android graphics APIs")
        override fun getOpacity(): Int = PixelFormat.TRANSLUCENT
    }

    private class NativeTabCounterDrawable(color: Int, private val label: String) : Drawable() {
        private val icon = NativeVectorIcon("tabs", color)
        private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            this.color = color
            textAlign = Paint.Align.CENTER
            typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
        }
        override fun draw(canvas: Canvas) {
            val b = bounds
            if (b.isEmpty) return
            icon.bounds = b
            icon.draw(canvas)
            textPaint.textSize = b.width() * if (label.length > 2) .28f else .36f
            val baseline = b.exactCenterY() - (textPaint.ascent() + textPaint.descent()) / 2f
            canvas.drawText(label, b.exactCenterX(), baseline, textPaint)
        }
        override fun setAlpha(alpha: Int) { icon.alpha = alpha; textPaint.alpha = alpha; invalidateSelf() }
        override fun setColorFilter(colorFilter: android.graphics.ColorFilter?) { icon.colorFilter = colorFilter; textPaint.colorFilter = colorFilter; invalidateSelf() }
        @Deprecated("Deprecated in Android graphics APIs")
        override fun getOpacity(): Int = PixelFormat.TRANSLUCENT
    }
}
