package com.looply.browser.app

/**
 * Temporary, single-page Orbit surface used only when another application
 * opens an HTTP(S) link through BrowseIt's default-browser handler.
 * A separate task affinity lets finish() return directly to the calling app.
 */
class ExternalOrbitBrowserActivity : OrbitBrowserActivity() {
    override val isExternalEntry: Boolean get() = true
}
