package com.looply.browser.app

import android.content.Context
import android.content.res.ColorStateList
import android.graphics.drawable.Drawable
import android.widget.ImageButton
import androidx.appcompat.content.res.AppCompatResources
import androidx.core.graphics.drawable.DrawableCompat

/** Material-rounded style icon set used by the native Kotlin interface. */
internal object MaterialSymbolsRounded {
    private val icons = mapOf(
        "home" to R.drawable.ic_home,
        "back" to R.drawable.ic_back,
        "forward" to R.drawable.ic_forward,
        "refresh" to R.drawable.ic_refresh,
        "search" to R.drawable.ic_search,
        "add" to R.drawable.ic_add,
        "tabs" to R.drawable.ic_tabs,
        "more" to R.drawable.ic_more,
        "bookmark" to R.drawable.ic_bookmark,
        "history" to R.drawable.ic_history,
        "download" to R.drawable.ic_download,
        "settings" to R.drawable.ic_settings,
        "close" to R.drawable.ic_close,
        "desktop" to R.drawable.ic_desktop,
        "shield" to R.drawable.ic_shield,
        "share" to R.drawable.ic_share,
        "lock" to R.drawable.ic_lock,
        "globe" to R.drawable.ic_globe,
        "puzzle" to R.drawable.ic_puzzle,
        "delete" to R.drawable.ic_delete,
    )

    fun drawable(context: Context, name: String, tint: Int): Drawable? {
        val resource = icons[name] ?: icons["globe"] ?: return null
        val drawable = AppCompatResources.getDrawable(context, resource)?.mutate() ?: return null
        DrawableCompat.setTint(drawable, tint)
        return drawable
    }

    fun button(context: Context, name: String, description: String, tint: Int): ImageButton {
        return ImageButton(context).apply {
            contentDescription = description
            setImageDrawable(drawable(context, name, tint))
            imageTintList = ColorStateList.valueOf(tint)
            background = AppCompatResources.getDrawable(
                context,
                android.R.drawable.list_selector_background,
            )
            scaleType = android.widget.ImageView.ScaleType.CENTER
            isFocusable = true
            isClickable = true
        }
    }
}
