-keepattributes JavascriptInterface
-keepattributes *Annotation*
-keep class com.looply.browser.app.** { *; }

# llama_flutter_android / llama.cpp JNI + Pigeon callback bridge.
-keep class com.write4me.llama_flutter_android.** { *; }

-keep class kotlin.jvm.functions.Function1
-keepclassmembers class * implements kotlin.jvm.functions.Function1 {
    public java.lang.Object invoke(java.lang.Object);
}

-keepclasseswithmembernames class * {
    native <methods>;
}
