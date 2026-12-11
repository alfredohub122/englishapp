package com.looply.browser.app

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import android.os.Process
import android.util.Base64
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.PrintWriter
import java.io.StringWriter
import kotlin.system.exitProcess

/** Captura exceções JVM e motivos de término recuperáveis pelo Android. */
internal object NativeCrashReporter {
    private const val PREFS_NAME = "FlutterSharedPreferences"
    private const val ACTIVE_AREA = "flutter.browseit_active_area"
    private const val ACTIVE_AI_PHASE = "flutter.browseit_active_ai_phase"
    private const val PENDING_CRASH = "flutter.browseit_pending_crash_report"
    private const val PENDING_ISSUE = "flutter.browseit_pending_native_issue_report"
    private const val LAST_CAPTURED_EXIT = "browseit_last_captured_exit_timestamp"

    @Volatile
    private var installed = false

    @Synchronized
    fun install(context: Context) {
        if (installed) return
        val appContext = context.applicationContext
        val previousHandler = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, throwable ->
            runCatching { storeFatalException(appContext, thread, throwable) }
            if (previousHandler != null) {
                previousHandler.uncaughtException(thread, throwable)
            } else {
                Process.killProcess(Process.myPid())
                exitProcess(10)
            }
        }
        installed = true
    }

    fun setActiveArea(context: Context, area: String) {
        runCatching {
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putString(ACTIVE_AREA, area)
                .commit()
        }
    }

    fun clearActiveArea(context: Context, expectedArea: String) {
        runCatching {
            val preferences = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            if (preferences.getString(ACTIVE_AREA, null) == expectedArea) {
                preferences.edit().remove(ACTIVE_AREA).remove(ACTIVE_AI_PHASE).apply()
            }
        }
    }

    fun recordIssue(
        context: Context,
        area: String,
        title: String,
        message: String,
        errorType: String,
        stackTrace: String = "",
        metadata: JSONObject = JSONObject(),
    ) {
        runCatching {
            val report = buildReport(
                area = area,
                title = title,
                message = message,
                errorType = errorType,
                stackTrace = stackTrace,
                metadata = metadata,
                isCrash = false,
            )
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putString(PENDING_ISSUE, report.toString())
                .apply()
        }
    }

    /** Recupera crashes Java, nativos, ANR e low-memory mesmo após SIGSEGV. */
    fun capturePreviousExit(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return
        runCatching {
            val preferences = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            if (!preferences.getString(PENDING_CRASH, null).isNullOrBlank()) {
                preferences.edit().remove(ACTIVE_AREA).remove(ACTIVE_AI_PHASE).apply()
                return
            }

            val manager = context.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
                ?: return
            val latest = manager.getHistoricalProcessExitReasons(context.packageName, 0, 8)
                .maxByOrNull { it.timestamp }
                ?: run {
                    preferences.edit().remove(ACTIVE_AREA).remove(ACTIVE_AI_PHASE).apply()
                    return
                }
            val lastCaptured = preferences.getLong(LAST_CAPTURED_EXIT, 0L)
            if (latest.timestamp <= lastCaptured) {
                preferences.edit().remove(ACTIVE_AREA).remove(ACTIVE_AI_PHASE).apply()
                return
            }
            val activeArea = preferences.getString(ACTIVE_AREA, null)
            val activeAiPhase = preferences.getString(ACTIVE_AI_PHASE, null)
            preferences.edit()
                .putLong(LAST_CAPTURED_EXIT, latest.timestamp)
                .remove(ACTIVE_AREA)
                .remove(ACTIVE_AI_PHASE)
                .apply()

            val fatalReason = latest.reason == ApplicationExitInfo.REASON_CRASH ||
                latest.reason == ApplicationExitInfo.REASON_CRASH_NATIVE ||
                latest.reason == ApplicationExitInfo.REASON_ANR ||
                latest.reason == ApplicationExitInfo.REASON_LOW_MEMORY ||
                (latest.reason == ApplicationExitInfo.REASON_SIGNALED && activeArea == "ai")
            if (!fatalReason) return

            val trace = readTrace(latest)
            val area = classifyArea(activeArea, trace, "android-process-exit")
            val report = buildReport(
                area = area,
                title = titleFor(area),
                message = latest.description?.takeIf { it.isNotBlank() }
                    ?: exitMessage(latest.reason, latest.status, activeArea),
                errorType = reasonLabel(latest.reason),
                stackTrace = trace,
                metadata = JSONObject()
                    .put("androidReasonCode", latest.reason)
                    .put("processName", latest.processName ?: context.packageName)
                    .put("pid", latest.pid)
                    .put("exitStatus", latest.status)
                    .put("activeArea", activeArea ?: "unknown")
                    .put("aiPhase", activeAiPhase ?: "unknown")
                    .put("signalNumber", if (latest.reason == ApplicationExitInfo.REASON_SIGNALED) latest.status else JSONObject.NULL)
                    .put("importance", latest.importance)
                    .put("pssKb", latest.pss)
                    .put("rssKb", latest.rss)
                    .put("traceFormat", if (latest.reason == ApplicationExitInfo.REASON_CRASH_NATIVE) "protobuf-base64" else "text")
                    .put("timestamp", latest.timestamp),
                isCrash = true,
                timestamp = latest.timestamp,
            )
            preferences.edit()
                .putString(PENDING_CRASH, report.toString())
                .putString("flutter.browseit_last_native_crash_report", report.toString())
                .remove(ACTIVE_AREA)
                .remove(ACTIVE_AI_PHASE)
                .commit()
        }
    }

    private fun storeFatalException(context: Context, thread: Thread, throwable: Throwable) {
        val preferences = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val stack = StringWriter().also { writer ->
            throwable.printStackTrace(PrintWriter(writer))
        }.toString().take(30000)
        val activeArea = preferences.getString(ACTIVE_AREA, null)
        val activeAiPhase = preferences.getString(ACTIVE_AI_PHASE, null)
        val area = classifyArea(activeArea, stack, thread.name)
        val report = buildReport(
            area = area,
            title = titleFor(area),
            message = throwable.message ?: throwable.toString(),
            errorType = throwable.javaClass.name,
            stackTrace = stack,
            metadata = JSONObject()
                .put("thread", thread.name)
                .put("fatal", true)
                .put("process", context.packageName)
                .put("activeArea", activeArea ?: "unknown")
                .put("aiPhase", activeAiPhase ?: "unknown"),
            isCrash = true,
        )
        preferences.edit()
            .putString(PENDING_CRASH, report.toString())
            .putString("flutter.browseit_last_native_crash_report", report.toString())
            .remove(ACTIVE_AREA)
            .remove(ACTIVE_AI_PHASE)
            .commit()
    }

    private fun classifyArea(activeArea: String?, stackTrace: String, threadName: String): String {
        if (activeArea == "ai" || activeArea == "browser") return activeArea
        val source = "$stackTrace $threadName".lowercase()
        return when {
            source.contains("orbitbrowseractivity") || source.contains("android.webkit") || source.contains("chromium") -> "browser"
            source.contains("llama") || source.contains("llama_flutter_android") || source.contains("llamacontroller") -> "ai"
            else -> "startup"
        }
    }

    private fun titleFor(area: String): String = when (area) {
        "ai" -> "Crash durante a execução da IA"
        "browser" -> "Crash no Browser Kotlin"
        else -> "Crash no arranque do BrowseIt"
    }

    private fun reasonLabel(reason: Int): String = when (reason) {
        ApplicationExitInfo.REASON_CRASH -> "APP_CRASH"
        ApplicationExitInfo.REASON_CRASH_NATIVE -> "NATIVE_CRASH"
        ApplicationExitInfo.REASON_ANR -> "APP_NOT_RESPONDING"
        ApplicationExitInfo.REASON_LOW_MEMORY -> "LOW_MEMORY_TERMINATION"
        ApplicationExitInfo.REASON_SIGNALED -> "PROCESS_SIGNALED"
        else -> "ANDROID_PROCESS_EXIT_$reason"
    }

    private fun exitMessage(reason: Int, status: Int, activeArea: String?): String = when (reason) {
        ApplicationExitInfo.REASON_LOW_MEMORY -> "O Android encerrou o processo por falta de memória durante ${activeArea ?: "a aplicação"}. Reduz o tamanho do modelo ou fecha outras aplicações."
        ApplicationExitInfo.REASON_CRASH_NATIVE -> "O motor nativo terminou inesperadamente (crash JNI/llama.cpp). Consulta a tombstone nativa e a fase registada."
        ApplicationExitInfo.REASON_ANR -> "O Android detetou que a aplicação deixou de responder (ANR). Código de saída: $status."
        ApplicationExitInfo.REASON_SIGNALED -> "O processo foi terminado por um sinal do sistema (signal $status) durante ${activeArea ?: "a aplicação"}."
        ApplicationExitInfo.REASON_CRASH -> "A aplicação terminou devido a uma exceção fatal. Código de saída: $status."
        else -> reasonLabel(reason)
    }

    private fun readTrace(exitInfo: ApplicationExitInfo): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return ""
        return runCatching {
            val input = exitInfo.traceInputStream ?: return@runCatching ""
            val bytes = input.use { stream ->
                val output = ByteArrayOutputStream()
                val buffer = ByteArray(4096)
                var total = 0
                while (total < 18000) {
                    val count = stream.read(buffer, 0, minOf(buffer.size, 18000 - total))
                    if (count <= 0) break
                    output.write(buffer, 0, count)
                    total += count
                }
                output.toByteArray()
            }
            if (exitInfo.reason == ApplicationExitInfo.REASON_CRASH_NATIVE) {
                "Tombstone nativo fornecido pelo Android (protobuf, Base64):\n" +
                    Base64.encodeToString(bytes, Base64.NO_WRAP)
            } else {
                bytes.toString(Charsets.UTF_8).take(24000)
            }
        }.getOrDefault("")
    }

    private fun buildReport(
        area: String,
        title: String,
        message: String,
        errorType: String,
        stackTrace: String,
        metadata: JSONObject,
        isCrash: Boolean,
        timestamp: Long = System.currentTimeMillis(),
    ): JSONObject = JSONObject()
        .put("id", "native-$timestamp-${Process.myPid()}")
        .put("area", area)
        .put("title", title)
        .put("message", message.take(5000))
        .put("errorType", errorType)
        .put("stackTrace", stackTrace.take(30000))
        .put("timestamp", timestamp)
        .put("metadata", metadata)
        .put("isCrash", isCrash)
}
