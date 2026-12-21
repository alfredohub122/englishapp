# Keep WebView JavaScript bridge methods if a bridge is added in a future build.
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}
