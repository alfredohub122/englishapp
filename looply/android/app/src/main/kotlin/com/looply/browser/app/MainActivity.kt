package com.looply.browser.app

import android.app.UiModeManager
import android.app.ActivityManager
import android.Manifest
import android.app.Dialog
import android.app.role.RoleManager
import android.content.pm.PackageManager
import android.net.Uri
import android.webkit.PermissionRequest
import android.webkit.GeolocationPermissions
import androidx.credentials.CredentialManager
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.core.view.WindowCompat
import androidx.credentials.GetCredentialRequest
import androidx.credentials.CustomCredential
import androidx.credentials.exceptions.NoCredentialException
import com.google.android.libraries.identity.googleid.GetGoogleIdOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import java.security.SecureRandom
import java.io.File
import android.util.Base64
import android.util.Size
import android.content.Context
import android.content.ContentResolver
import android.content.BroadcastReceiver
import android.content.IntentFilter
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Notification
import android.content.Intent
import android.content.ClipData
import android.content.ContentValues
import android.content.ContentUris
import android.database.Cursor
import android.provider.MediaStore
import androidx.core.content.FileProvider
import android.provider.Settings
import android.provider.OpenableColumns
import android.provider.DocumentsContract
import android.os.Environment
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.ByteArrayOutputStream
import android.content.SharedPreferences
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.ContextThemeWrapper
import android.view.Gravity
import android.view.LayoutInflater
import android.view.MenuItem
import android.view.SubMenu
import android.view.ViewGroup
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.FrameLayout
import android.widget.PopupWindow
import android.widget.TextView
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.GradientDrawable
import android.graphics.Typeface
import androidx.appcompat.view.menu.MenuBuilder
import androidx.appcompat.widget.PopupMenu
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.android.FlutterView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.lang.ref.WeakReference
import kotlin.math.roundToInt

class MainActivity : FlutterFragmentActivity() {
    private var pendingOrbitBrowserPopTransition = false

    companion object {
        private const val CHANNEL = "looply/native_ui"
        private const val PREFS_NAME = "FlutterSharedPreferences"
        private const val PREF_THEME_MODE = "flutter.looply_theme_mode"
        private const val ORBIT_BROWSER_REQUEST_CODE = 7418
        private const val DOCUMENTS_TREE_REQUEST_CODE = 7622
        private const val APK_UNKNOWN_SOURCES_REQUEST_CODE = 7411
        const val EXTRA_CONTINUE_EXTERNAL_URL = "com.looply.browser.app.EXTRA_CONTINUE_EXTERNAL_URL"
        private const val STORAGE_ACCESS_PREFS = "browseit_storage_access_v1"
        private const val PREF_DOCUMENTS_TREE_URI = "documents_tree_uri"
        private const val NOTIFICATION_PERMISSION_REQUEST_CODE = 7403
        private const val ORBIT_TAB_STATE_PREFS = "looply_orbit_native_tab_state_v1"
        private const val MAX_ORBIT_STATE_CHARS = 3_000_000
        private var nativeDownloadChannel: MethodChannel? = null
        @Volatile private var activeMainActivity: WeakReference<MainActivity>? = null

        /** Completes the Flutter call when a retained live WebView returns to the Flutter shell. */
        fun completeRetainedOrbitBrowser(payload: HashMap<String, Any?>): Boolean {
            val activity = activeMainActivity?.get() ?: return false
            return activity.deliverRetainedOrbitBrowser(payload)
        }
        private var nativeDownloadBridgeReady = false
        private val pendingNativeDownloadEvents = java.util.ArrayDeque<HashMap<String, Any?>>()

        fun notifyNativeDownloadRequested(
            url: String,
            filename: String,
            mimeType: String?,
            headers: Map<String, String>,
        ) {
            Handler(Looper.getMainLooper()).post {
                val payload = hashMapOf<String, Any?>(
                    "url" to url,
                    "filename" to filename,
                    "mimeType" to mimeType,
                    "headers" to HashMap(headers),
                )
                val channel = nativeDownloadChannel
                if (channel != null && nativeDownloadBridgeReady) {
                    channel.invokeMethod("downloadRequested", payload)
                } else {
                    pendingNativeDownloadEvents.addLast(payload)
                }
            }
        }
    }


    private val mainHandler = Handler(Looper.getMainLooper())
    private val nativeAuthScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val nativeMediaScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val pendingExternalUrls = java.util.ArrayDeque<String>()
    private var defaultBrowserIntentChannel: MethodChannel? = null
    private var defaultBrowserBridgeReady = false
    private var pendingRuntimePermissionCallback: ((Boolean) -> Unit)? = null
    private var pendingRuntimePermissionNames: Set<String> = emptySet()
    private var pendingLocationPermissionAcceptAny = false
    private val webPermissionPreferences by lazy {
        getSharedPreferences("browseit_web_permissions", Context.MODE_PRIVATE)
    }
    private val runtimePermissionRequestCode = 7401
    private var pendingOrbitBrowserResult: MethodChannel.Result? = null
    private var pendingOrbitBrowserInstanceId: String? = null
    private var pendingDocumentsTreeResult: MethodChannel.Result? = null
    private var pendingApkInstallUri: Uri? = null
    private var pendingDocumentsOffset: Int = 0
    private var pendingDocumentsLimit: Int = 80
    private var nativeStatsChannel: MethodChannel? = null
    private var mediaLibraryChannel: MethodChannel? = null
    private var mediaPlayerChannel: MethodChannel? = null
    private var pendingNotificationPermissionResult: MethodChannel.Result? = null
    private var mediaStateReceiverRegistered = false
    private val mediaStateReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            val payload = hashMapOf<String, Any>(
                "position" to (intent?.getIntExtra("position", 0) ?: 0),
                "isPlaying" to (intent?.getBooleanExtra("isPlaying", false) ?: false),
                "trackId" to (intent?.getStringExtra("trackId") ?: ""),
                "title" to (intent?.getStringExtra("title") ?: ""),
                "artist" to (intent?.getStringExtra("artist") ?: ""),
            )
            mediaPlayerChannel?.invokeMethod("stateChanged", payload)
        }
    }
    private lateinit var appPreferences: SharedPreferences
    private var deviceBiometricPrompt: BiometricPrompt? = null
    private var deviceAuthenticationResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // O Android guarda o modo de aparência escolhido pela aplicação.
        // Aplicá-lo antes de criar a janela permite que os recursos values-night
        // do splash acompanhem a preferência da Looply, não apenas o tema global.
        val savedMode = readSavedThemeMode()
        val savedPureBlack = readSavedPureBlack()
        val savedDark = isAppDarkTheme(savedMode)
        // Choose an explicit launch theme from BrowseIt's stored preference.
        // This prevents older Android versions from selecting the splash solely
        // from the device's uiMode qualifier.
        setTheme(if (savedDark) R.style.LaunchTheme_Dark else R.style.LaunchTheme_Light)
        applyApplicationNightMode(savedMode)
        val initialHtmlDocument = extractHtmlDocumentUri(intent)
        val initialExternalUrl = extractBrowsableUrl(intent)
            ?.takeIf { intent.getStringExtra(EXTRA_CONTINUE_EXTERNAL_URL).isNullOrBlank() }
        intent.getStringExtra(EXTRA_CONTINUE_EXTERNAL_URL)
            ?.takeIf { isSafeExternalWebUrl(it) }
            ?.let(pendingExternalUrls::addLast)
        super.onCreate(savedInstanceState)
        if (initialExternalUrl != null && initialHtmlDocument == null) {
            openExternalOrbitAndFinish(initialExternalUrl)
            return
        }
        // Warm the embedded browser while Flutter builds the home screen.
        // This moves WebView cold-start work away from the first URL navigation.
        OrbitWebViewStartup.warmUp(applicationContext)
        // Keep a live reference to the Flutter host while OrbitBrowserActivity
        // is temporarily placed above it. The retained WebView returns through
        // this exact Activity instead of being destroyed and re-created.
        activeMainActivity = WeakReference(this)
        pendingOrbitBrowserPopTransition = intent.getBooleanExtra(
            OrbitBrowserActivity.EXTRA_SETTINGS_RETURN_ANIMATION,
            false,
        )
        NativeCrashReporter.install(applicationContext)
        NativeCrashReporter.capturePreviousExit(applicationContext)

        // O LaunchTheme fornece o splash nativo do Android; este overlay curto
        // garante que o fundo respeita a preferência interna do BrowseIt também
        // nas versões em que o Android só disponibiliza o tema do sistema.
        applyWindowTheme(savedMode, savedPureBlack)

        appPreferences = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (initialHtmlDocument != null) {
            openHtmlDocumentInOrbit(initialHtmlDocument, intent)
        } else {
            openIncomingSupportedFile(intent)
        }
    }

    private fun isAppDarkTheme(mode: String): Boolean = when (mode) {
        "dark" -> true
        "light" -> false
        else -> (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
            Configuration.UI_MODE_NIGHT_YES
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // RSS generation runs on-device. The crawler uses OkHttp + Jsoup and
        // writes an RSS 2.0 file inside the app's private files directory.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "browseit/news_rss")
            .setMethodCallHandler { call, result ->
                if (call.method != "generate") {
                    result.notImplemented()
                } else {
                    val forceRefresh = call.argument<Boolean>("forceRefresh") ?: false
                    val maxArticles = (call.argument<Int>("maxArticles") ?: 120).coerceIn(20, 180)
                    nativeMediaScope.launch {
                        try {
                            val feed = NewsRssGenerator.generate(
                                applicationContext,
                                forceRefresh = forceRefresh,
                                maxArticles = maxArticles,
                            )
                            runOnUiThread { result.success(feed) }
                        } catch (error: Exception) {
                            runOnUiThread {
                                result.error(
                                    "news_rss_generation_failed",
                                    error.message ?: "Não foi possível gerar o feed RSS local.",
                                    null,
                                )
                            }
                        }
                    }
                }
            }

        nativeDownloadBridgeReady = false
        nativeDownloadChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "looply/native_downloads").also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "ping" -> {
                        nativeDownloadBridgeReady = true
                        while (pendingNativeDownloadEvents.isNotEmpty()) {
                            channel.invokeMethod("downloadRequested", pendingNativeDownloadEvents.removeFirst())
                        }
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "looply/public_downloads")
            .setMethodCallHandler { call, result ->
                if (call.method != "publishFile") {
                    result.notImplemented()
                } else {
                    var insertedUri: Uri? = null
                    try {
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                            result.success(false)
                        } else {
                            val sourcePath = call.argument<String>("path").orEmpty()
                            val displayName = call.argument<String>("name")?.takeIf { it.isNotBlank() }
                                ?: File(sourcePath).name
                            val mimeType = call.argument<String>("mimeType")?.takeIf { it.isNotBlank() }
                                ?: "application/octet-stream"
                            val source = File(sourcePath)
                            if (!source.isFile) throw IllegalArgumentException("O ficheiro transferido já não existe.")

                            val collection = when {
                                mimeType.startsWith("image/") -> MediaStore.Images.Media.EXTERNAL_CONTENT_URI
                                mimeType.startsWith("video/") -> MediaStore.Video.Media.EXTERNAL_CONTENT_URI
                                mimeType.startsWith("audio/") -> MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
                                else -> MediaStore.Downloads.EXTERNAL_CONTENT_URI
                            }
                            val relativePath = when {
                                mimeType.startsWith("image/") -> Environment.DIRECTORY_PICTURES + "/BrowseIt"
                                mimeType.startsWith("video/") -> Environment.DIRECTORY_MOVIES + "/BrowseIt"
                                mimeType.startsWith("audio/") -> Environment.DIRECTORY_MUSIC + "/BrowseIt"
                                else -> Environment.DIRECTORY_DOWNLOADS + "/BrowseIt"
                            }
                            val values = ContentValues().apply {
                                put(MediaStore.MediaColumns.DISPLAY_NAME, displayName)
                                put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
                                put(MediaStore.MediaColumns.RELATIVE_PATH, relativePath)
                                put(MediaStore.MediaColumns.IS_PENDING, 1)
                            }
                            insertedUri = contentResolver.insert(collection, values)
                                ?: throw IllegalStateException("O Android não permitiu guardar o ficheiro em armazenamento partilhado.")
                            contentResolver.openOutputStream(insertedUri!!, "w")?.use { output ->
                                FileInputStream(source).use { input -> input.copyTo(output) }
                            } ?: throw IllegalStateException("Não foi possível escrever o ficheiro no armazenamento do telemóvel.")
                            val published = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
                            contentResolver.update(insertedUri!!, published, null, null)
                            result.success(insertedUri!!.toString())
                        }
                    } catch (error: Exception) {
                        insertedUri?.let { runCatching { contentResolver.delete(it, null, null) } }
                        result.error("public_download_error", error.message ?: "Não foi possível copiar o ficheiro para o telemóvel.", null)
                    }
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "looply/native_extensions")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "list" -> result.success(NativeBrowserExtensions.list(this))
                        "install" -> {
                            val installed = NativeBrowserExtensions.install(
                                context = this,
                                id = call.argument<String>("id").orEmpty(),
                                requestedName = call.argument<String>("name").orEmpty(),
                                requestedDescription = call.argument<String>("description").orEmpty(),
                                sourceUrl = call.argument<String>("sourceUrl").orEmpty(),
                                sourceCode = call.argument<String>("sourceCode").orEmpty(),
                            )
                            result.success(installed)
                        }
                        "setEnabled" -> result.success(
                            NativeBrowserExtensions.setEnabled(
                                this,
                                call.argument<String>("id").orEmpty(),
                                call.argument<Boolean>("enabled") ?: false,
                            )
                        )
                        "remove" -> result.success(
                            NativeBrowserExtensions.remove(this, call.argument<String>("id").orEmpty())
                        )
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) {
                    result.error("browser_extension_error", error.message ?: "Não foi possível gerir o script.", null)
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "browseit/status_saver")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAvailableStatuses" -> getAvailableStatuses(result)
                    "getSavedStatuses" -> result.success(readSavedStatuses())
                    "saveStatus" -> saveCachedStatus(call, result)
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "looply/document_library")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "query" -> queryDocumentLibrary(
                        call.argument<Int>("offset") ?: 0,
                        call.argument<Int>("limit") ?: 80,
                        result,
                    )
                    "open" -> openDocumentLibraryItem(call, result)
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "looply/device_memory").setMethodCallHandler { call, result ->
            if (call.method != "read") {
                result.notImplemented()
            } else {
                try {
                    val manager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                    val info = ActivityManager.MemoryInfo()
                    manager.getMemoryInfo(info)
                    result.success(hashMapOf<String, Any>(
                        "availableBytes" to info.availMem,
                        "totalBytes" to info.totalMem,
                        "lowMemory" to info.lowMemory,
                    ))
                } catch (error: Exception) {
                    result.error("memory_read_failed", error.message ?: "Não foi possível consultar a memória.", null)
                }
            }
        }

        mediaLibraryChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "looply/media_library").also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "query" -> queryMediaLibrary(call.argument<String>("kind").orEmpty(), call.argument<Int>("offset") ?: 0, call.argument<Int>("limit") ?: 48, call.argument<String>("id"), result)
                    "open" -> openMediaItem(call, result)
                    "save" -> saveMediaItem(call, result)
                    "openPath" -> openPickedFile(call, result)
                    "savePath" -> savePickedPath(call, result)
                    else -> result.notImplemented()
                }
            }
        }
        mediaPlayerChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "looply/media_player").also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "play" -> {
                        val uri = call.argument<String>("uri").orEmpty()
                        if (uri.isBlank()) {
                            result.error("invalid_audio_uri", "O endereço da música está vazio.", null)
                        } else {
                            val queue = call.argument<List<Map<String, Any?>>>("queue").orEmpty()
                            val queueJson = org.json.JSONArray().apply {
                                queue.forEach { item -> put(JSONObject().apply {
                                    put("id", item["id"]?.toString().orEmpty())
                                    put("uri", item["uri"]?.toString().orEmpty())
                                    put("title", item["title"]?.toString().orEmpty())
                                    put("artist", item["artist"]?.toString().orEmpty())
                                    put("album", item["album"]?.toString().orEmpty())
                                }) }
                            }.toString()
                            MediaPlaybackService.command(this, MediaPlaybackService.ACTION_PLAY) {
                                putExtra("uri", uri)
                                putExtra("trackId", call.argument<String>("id").orEmpty())
                                putExtra("title", call.argument<String>("title").orEmpty())
                                putExtra("artist", call.argument<String>("artist").orEmpty())
                                putExtra("album", call.argument<String>("album").orEmpty())
                                putExtra("queue", queueJson)
                            }
                            result.success(hashMapOf("duration" to 0, "isPlaying" to true))
                        }
                    }
                    "pause" -> { MediaPlaybackService.command(this, MediaPlaybackService.ACTION_PAUSE); result.success(true) }
                    "resume" -> { MediaPlaybackService.command(this, MediaPlaybackService.ACTION_RESUME); result.success(true) }
                    "seekTo" -> {
                        MediaPlaybackService.command(this, MediaPlaybackService.ACTION_SEEK) {
                            putExtra("position", call.argument<Int>("position") ?: 0)
                        }
                        result.success(true)
                    }
                    "next" -> { MediaPlaybackService.command(this, MediaPlaybackService.ACTION_NEXT); result.success(true) }
                    "previous" -> { MediaPlaybackService.command(this, MediaPlaybackService.ACTION_PREVIOUS); result.success(true) }
                    "restore" -> { MediaPlaybackService.command(this, MediaPlaybackService.ACTION_RESTORE); result.success(true) }
                    "state" -> result.success(MediaPlaybackService.state(this))
                    "stop" -> { MediaPlaybackService.command(this, MediaPlaybackService.ACTION_STOP); result.success(true) }
                    else -> result.notImplemented()
                }
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "looply/notifications")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestPermission" -> requestNotificationPermission(result)
                    "hasPermission" -> result.success(
                        Build.VERSION.SDK_INT < 33 || checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
                    )
                    "show" -> {
                        showBrowseItNotification(
                            call.argument<String>("title") ?: "BrowseIt",
                            call.argument<String>("body") ?: "",
                            call.argument<Int>("id") ?: 4200,
                            call.argument<Int>("progress") ?: -1,
                            call.argument<Boolean>("ongoing") ?: false,
                            call.argument<Boolean>("completed") ?: false,
                        )
                        result.success(true)
                    }
                    "cancel" -> {
                        getSystemService(NotificationManager::class.java).cancel(call.argument<Int>("id") ?: 4200)
                        result.success(true)
                    }
                    "openSettings" -> {
                        val intent = Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                            putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, packageName)
                        }
                        startActivity(intent)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }


        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
                when (call.method) {
                    "setAppThemeMode" -> {
                        val mode = call.argument<String>("mode") ?: "system"
                        val pureBlack = call.argument<Boolean>("pureBlack") ?: false
                        // Persist synchronously on the native side as well. The
                        // next process launch can select the correct launch theme
                        // before Flutter initializes SharedPreferences.
                        getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).edit()
                            .putString(PREF_THEME_MODE, mode)
                            .putBoolean("flutter.looply_theme_pure_dark", pureBlack)
                            .apply()
                        applyApplicationNightMode(mode)
                        applyWindowTheme(mode, pureBlack)
                        result.success(true)
                    }
                    "canAuthenticateDevice" -> {
                        val authenticators = BiometricManager.Authenticators.BIOMETRIC_WEAK or
                            BiometricManager.Authenticators.DEVICE_CREDENTIAL
                        result.success(BiometricManager.from(this).canAuthenticate(authenticators) == BiometricManager.BIOMETRIC_SUCCESS)
                    }
                    "authenticateDevice" -> authenticateDevice(call.argument<String>("reason") ?: "Confirmar identidade", result)
                    "shareText" -> shareText(call, result)
                    "showNativePopup" -> showNativePopup(call, result)
                    "showNativeDialog" -> showNativeDialog(call, result)
                    "openNativeBrowser" -> openNativeBrowser(call, result)
                    "openLocalHtmlDocument" -> openLocalHtmlDocument(call, result)
                    "openNativeFileViewer" -> openNativeFileViewer(call, result)
                    "openGame" -> openGame(call, result)
                    "exportOrbitSessions" -> exportOrbitSessions(result)
                    "compressBrowserThumbnail" -> compressBrowserThumbnail(call, result)
                    "importOrbitSessions" -> importOrbitSessions(call, result)
                    "showNativeDrawer" -> showNativeDrawer(call, result)
                    "isDefaultBrowser" -> result.success(isDefaultBrowser())
                    "requestDefaultBrowser" -> result.success(requestDefaultBrowser())
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "browseit/google_auth")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "signInGoogle" -> startGoogleSignIn(call, result)
                    else -> result.notImplemented()
                }
            }

        defaultBrowserIntentChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "browseit/default_browser",
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "consumeInitialUrl" -> {
                        defaultBrowserBridgeReady = true
                        result.success(if (pendingExternalUrls.isEmpty()) null else pendingExternalUrls.removeFirst())
                    }
                    else -> result.notImplemented()
                }
            }
        }

        nativeStatsChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "looply/native_adblock",
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "install" -> result.success(false)
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun authenticateDevice(reason: String, result: MethodChannel.Result) {
        if (deviceAuthenticationResult != null) {
            result.error("AUTHENTICATION_BUSY", "Já existe uma autenticação em curso.", null)
            return
        }
        val authenticators = BiometricManager.Authenticators.BIOMETRIC_WEAK or
            BiometricManager.Authenticators.DEVICE_CREDENTIAL
        val availability = BiometricManager.from(this).canAuthenticate(authenticators)
        if (availability != BiometricManager.BIOMETRIC_SUCCESS) {
            result.error("DEVICE_AUTH_UNAVAILABLE", "Configure um bloqueio de ecrã no Android.", availability)
            return
        }
        deviceAuthenticationResult = result
        val executor = ContextCompat.getMainExecutor(this)
        deviceBiometricPrompt = BiometricPrompt(this, executor, object : BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(authResult: BiometricPrompt.AuthenticationResult) {
                deviceAuthenticationResult?.success(true)
                deviceAuthenticationResult = null
                deviceBiometricPrompt = null
            }

            override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                deviceAuthenticationResult?.success(false)
                deviceAuthenticationResult = null
                deviceBiometricPrompt = null
            }

            override fun onAuthenticationFailed() {
                // A tentativa não terminal mantém o prompt visível para nova tentativa.
            }
        })
        val promptInfo = BiometricPrompt.PromptInfo.Builder()
            .setTitle("Proteção do Looply")
            .setSubtitle(reason.take(120))
            .setAllowedAuthenticators(authenticators)
            .build()
        deviceBiometricPrompt?.authenticate(promptInfo)
    }

    override fun onStart() {
        super.onStart()
        // Se o processo foi encerrado, recupera a última faixa em pausa e com
        // a posição guardada. Não reinicia a reprodução automaticamente.
        MediaPlaybackService.restoreIfNeeded(this)
        if (!mediaStateReceiverRegistered) {
            val filter = IntentFilter(MediaPlaybackService.ACTION_STATE)
            if (Build.VERSION.SDK_INT >= 33) registerReceiver(mediaStateReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
            else {
                @Suppress("DEPRECATION")
                registerReceiver(mediaStateReceiver, filter)
            }
            mediaStateReceiverRegistered = true
            mediaPlayerChannel?.invokeMethod("stateChanged", MediaPlaybackService.state(this))
        }
    }

    override fun onStop() {
        if (mediaStateReceiverRegistered) {
            runCatching { unregisterReceiver(mediaStateReceiver) }
            mediaStateReceiverRegistered = false
        }
        super.onStop()
    }

    override fun onResume() {
        super.onResume()
        activeMainActivity = WeakReference(this)
        applyNavigationBarVisibility()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) applyNavigationBarVisibility()
    }

    override fun onDestroy() {
        if (activeMainActivity?.get() === this) activeMainActivity = null
        deviceAuthenticationResult?.success(false)
        deviceAuthenticationResult = null
        deviceBiometricPrompt = null
        nativeStatsChannel = null
        mediaLibraryChannel = null
        mediaPlayerChannel = null
        nativeDownloadChannel = null
        nativeDownloadBridgeReady = false
        defaultBrowserIntentChannel = null
        defaultBrowserBridgeReady = false
        nativeAuthScope.cancel()
        nativeMediaScope.cancel()
        super.onDestroy()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        activeMainActivity = WeakReference(this)
        setIntent(intent)
        pendingOrbitBrowserPopTransition = intent.getBooleanExtra(
            OrbitBrowserActivity.EXTRA_SETTINGS_RETURN_ANIMATION,
            false,
        )
        val continuedUrl = intent.getStringExtra(EXTRA_CONTINUE_EXTERNAL_URL)
            ?.takeIf { isSafeExternalWebUrl(it) }
        if (continuedUrl != null) {
            if (defaultBrowserBridgeReady) defaultBrowserIntentChannel?.invokeMethod("openUrl", continuedUrl)
            else pendingExternalUrls.addLast(continuedUrl)
            return
        }
        val htmlDocument = extractHtmlDocumentUri(intent)
        if (htmlDocument != null) {
            openHtmlDocumentInOrbit(htmlDocument, intent)
            return
        }
        if (openIncomingSupportedFile(intent)) return
        val url = extractBrowsableUrl(intent) ?: return
        openExternalOrbitAndFinish(url)
    }

    /**
     * Open quick-view links in their own task. Finishing the transient MainActivity
     * leaves the originating app directly underneath, so closing the WebView
     * returns to the app that supplied the link instead of BrowseIt's home screen.
     */
    private fun openExternalOrbitAndFinish(url: String) {
        if (!isSafeExternalWebUrl(url)) return
        try {
            val external = Intent(this, ExternalOrbitBrowserActivity::class.java).apply {
                action = Intent.ACTION_VIEW
                data = Uri.parse(url)
                putExtra(OrbitBrowserActivity.EXTRA_URL, url)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(external)
            finish()
            overridePendingTransition(0, 0)
        } catch (error: Exception) {
            NativeCrashReporter.recordIssue(
                context = applicationContext,
                area = "browser",
                title = "Falha ao abrir WebView externo",
                message = error.message ?: error.toString(),
                errorType = error.javaClass.name,
                stackTrace = error.stackTraceToString(),
                metadata = JSONObject().put("urlHost", runCatching { Uri.parse(url).host }.getOrNull()),
            )
        }
    }

    private fun extractHtmlDocumentUri(source: Intent?): Uri? {
        if (source?.action != Intent.ACTION_VIEW) return null
        val uri = source.data ?: return null
        val scheme = uri.scheme?.lowercase(Locale.ROOT) ?: return null
        if (scheme != "content" && scheme != "file") return null
        val mime = source.type?.substringBefore(';')?.trim()?.lowercase(Locale.ROOT)
        val extension = uri.lastPathSegment?.substringAfterLast('.', "")?.lowercase(Locale.ROOT)
        val isHtmlMime = mime == "text/html" || mime == "application/xhtml+xml"
        val isHtmlExtension = extension == "html" || extension == "htm" || extension == "xhtml"
        return uri.takeIf { isHtmlMime || isHtmlExtension }
    }

    private fun openHtmlDocumentInOrbit(uri: Uri, source: Intent?): Boolean {
        val htmlTabId = "html_${java.util.UUID.nameUUIDFromBytes(uri.toString().toByteArray()).toString()}"
        val labelsJson = "{}"
        try {
            // If this exact HTML document is already retained under the app
            // shell, bring its existing WebView forward instead of opening a
            // second copy and losing its live DOM/scroll position.
            val retained = OrbitBrowserActivity.createRetainedResumeIntent(
                this,
                htmlTabId,
                requestedIncognito = false,
                count = 1,
                labelsJson = labelsJson,
            )
            if (retained != null) {
                startActivity(retained)
                overridePendingTransition(0, 0)
                return true
            }

            val instanceId = java.util.UUID.randomUUID().toString()
            val grantFlags = (source?.flags ?: 0) and
                (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
            if (((source?.flags ?: 0) and Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION) != 0) {
                runCatching { contentResolver.takePersistableUriPermission(uri, grantFlags) }
            }
            val launch = Intent(this, OrbitBrowserActivity::class.java).apply {
                putExtra(OrbitBrowserActivity.EXTRA_INSTANCE_ID, instanceId)
                putExtra(OrbitBrowserActivity.EXTRA_URL, uri.toString())
                putExtra(OrbitBrowserActivity.EXTRA_HTML_DOCUMENT_URI, uri.toString())
                putExtra(OrbitBrowserActivity.EXTRA_TAB_ID, htmlTabId)
                putExtra(OrbitBrowserActivity.EXTRA_TAB_COUNT, 1)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                if (grantFlags and Intent.FLAG_GRANT_WRITE_URI_PERMISSION != 0) {
                    addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                }
                data = uri
                clipData = source?.clipData ?: ClipData.newUri(contentResolver, "HTML document", uri)
            }
            startActivity(launch)
            overridePendingTransition(0, 0)
            return true
        } catch (error: Exception) {
            android.widget.Toast.makeText(
                this,
                "Não foi possível abrir este documento HTML: ${error.message.orEmpty()}",
                android.widget.Toast.LENGTH_LONG,
            ).show()
            return false
        }
    }

    private fun openLocalHtmlDocument(call: MethodCall, result: MethodChannel.Result) {
        val raw = call.argument<String>("uri").orEmpty().trim()
        val uri = runCatching { Uri.parse(raw) }.getOrNull()
        if (uri == null || uri.scheme !in setOf("file", "content")) {
            result.error("invalid_html_uri", "O endereço do ficheiro HTML não é válido.", null)
            return
        }
        result.success(openHtmlDocumentInOrbit(uri, null))
    }

    private fun extractBrowsableUrl(source: Intent?): String? {
        if (source?.action != Intent.ACTION_VIEW) return null
        val uri = source.data ?: return null
        if (uri.scheme?.lowercase(Locale.ROOT) !in setOf("http", "https")) return null
        return uri.toString().takeIf { it.isNotBlank() }
    }

    private fun isSafeExternalWebUrl(value: String): Boolean = runCatching {
        val uri = Uri.parse(value.trim())
        uri.scheme?.lowercase(Locale.ROOT) in setOf("http", "https") && !uri.host.isNullOrBlank()
    }.getOrDefault(false)

    /** Only file families actually rendered by NativeFileViewerActivity are advertised. */
    private fun openIncomingSupportedFile(source: Intent?): Boolean {
        if (source?.action != Intent.ACTION_VIEW) return false
        val uri = source.data ?: return false
        if (uri.scheme !in setOf("content", "file")) return false
        val name = resolveIncomingDisplayName(uri)
        val mime = source.type?.substringBefore(';')?.trim()?.lowercase(Locale.ROOT)
            ?.takeIf { it.isNotBlank() }
            ?: contentResolver.getType(uri)?.substringBefore(';')?.trim()?.lowercase(Locale.ROOT)
            ?: android.webkit.MimeTypeMap.getSingleton()
                .getMimeTypeFromExtension(name.substringAfterLast('.', "").lowercase(Locale.ROOT))
                .orEmpty()
        val extension = name.substringAfterLast('.', "").lowercase(Locale.ROOT)
        val isApk = extension == "apk" || mime == "application/vnd.android.package-archive"
        if (isApk) {
            installApkFromUri(uri, name)
            return true
        }
        if (!isSupportedNativeViewerInput(extension, mime)) return false
        return try {
            val cached = copyIncomingUriToViewerCache(uri, name)
            launchNativeViewer(cached, name, mime, null)
            true
        } catch (error: Exception) {
            android.widget.Toast.makeText(
                this,
                "Não foi possível abrir este ficheiro: ${error.message.orEmpty()}",
                android.widget.Toast.LENGTH_LONG,
            ).show()
            true
        }
    }

    private fun resolveIncomingDisplayName(uri: Uri): String {
        if (uri.scheme == "file") return File(uri.path.orEmpty()).name.ifBlank { "document" }
        return runCatching {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                val column = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (column >= 0 && cursor.moveToFirst()) cursor.getString(column).orEmpty() else ""
            }.orEmpty()
        }.getOrDefault("").ifBlank { uri.lastPathSegment?.substringAfterLast('/') ?: "document" }
    }

    private fun isSupportedNativeViewerInput(extension: String, mime: String): Boolean {
        return mime.startsWith("image/") || mime.startsWith("video/") || mime.startsWith("audio/") ||
            mime == "application/pdf" || extension in setOf(
                "png", "jpg", "jpeg", "gif", "webp", "bmp", "svg",
                "mp4", "m4v", "mov", "webm", "mkv", "avi", "3gp",
                "mp3", "m4a", "aac", "ogg", "wav", "flac", "opus", "pdf",
                "txt", "rtf", "json", "xml", "html", "htm", "css", "js", "kt", "dart",
                "java", "yaml", "yml", "md", "csv", "log", "docx", "odt", "pptx", "xlsx",
            )
    }

    private fun copyIncomingUriToViewerCache(uri: Uri, name: String): File {
        val folder = File(cacheDir, "browseit-viewer").apply { mkdirs() }
        val safeName = name.replace(Regex("[^A-Za-z0-9._-]"), "_").takeLast(120).ifBlank { "document" }
        val target = File(folder, "${System.currentTimeMillis()}-$safeName")
        val input = if (uri.scheme == "file") File(uri.path.orEmpty()).inputStream()
            else contentResolver.openInputStream(uri) ?: throw IllegalStateException("O Android não conseguiu abrir este ficheiro.")
        input.use { stream -> target.outputStream().use { output -> stream.copyTo(output) } }
        return target
    }

    private fun installApkFromUri(uri: Uri, name: String) {
        try {
            val cached = copyIncomingUriToViewerCache(uri, name.ifBlank { "application.apk" })
            val installUri = FileProvider.getUriForFile(this, "$packageName.fileprovider", cached)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
                pendingApkInstallUri = installUri
                val settings = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName"))
                startActivityForResult(settings, APK_UNKNOWN_SOURCES_REQUEST_CODE)
                return
            }
            launchApkPackageInstaller(installUri)
        } catch (error: Exception) {
            android.widget.Toast.makeText(this, "Não foi possível iniciar a instalação: ${error.message.orEmpty()}", android.widget.Toast.LENGTH_LONG).show()
        }
    }

    private fun launchApkPackageInstaller(uri: Uri) {
        try {
            val installer = Intent(Intent.ACTION_INSTALL_PACKAGE).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                putExtra(Intent.EXTRA_RETURN_RESULT, true)
            }
            startActivity(installer)
        } catch (error: Exception) {
            android.widget.Toast.makeText(this, "Não foi possível abrir o instalador do Android: ${error.message.orEmpty()}", android.widget.Toast.LENGTH_LONG).show()
        }
    }

    private fun readSavedThemeMode(): String {
        return getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(PREF_THEME_MODE, "system") ?: "system"
    }

    private fun readSavedPureBlack(): Boolean {
        return getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getBoolean("flutter.looply_theme_pure_dark", false)
    }

    private fun applyApplicationNightMode(mode: String) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        val nightMode = when (mode) {
            "light" -> UiModeManager.MODE_NIGHT_NO
            "dark" -> UiModeManager.MODE_NIGHT_YES
            // MODE_NIGHT_AUTO é a opção automática oferecida por UiModeManager;
            // o SDK Android não expõe FOLLOW_SYSTEM neste método.
            else -> UiModeManager.MODE_NIGHT_AUTO
        }
        try {
            getSystemService(UiModeManager::class.java)?.setApplicationNightMode(nightMode)
        } catch (_: RuntimeException) {
            // A configuração Flutter continua funcional mesmo em dispositivos
            // Android modificados que não implementem o modo por aplicação.
        }
    }


    private fun applyWindowTheme(mode: String, pureBlack: Boolean) {
        val dark = when (mode) {
            "dark" -> true
            "light" -> false
            else -> (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
                Configuration.UI_MODE_NIGHT_YES
        }
        val background = when {
            !dark -> Color.WHITE
            pureBlack -> Color.BLACK
            else -> Color.rgb(15, 15, 15)
        }

        // A cor visível da status bar é controlada pelo AnnotatedRegion no
        // Flutter: #FFFFFF no tema claro, #0F0F0F no escuro e #000000 em AMOLED.
        // A janela nativa fica transparente para permitir que o cabeçalho
        // ilustrado do Início passe por trás do relógio e dos ícones.
        window.setBackgroundDrawable(ColorDrawable(background))
        window.statusBarColor = Color.TRANSPARENT
        window.navigationBarColor = Color.TRANSPARENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isNavigationBarContrastEnforced = false
            window.isStatusBarContrastEnforced = false
        }

        // O conteúdo pode desenhar por trás da status bar e da área inferior.
        // As telas normais respeitam o inset superior; o Início usa top=false
        // para deixar a imagem do header ocupar também a área da status bar.
        WindowCompat.setDecorFitsSystemWindows(window, false)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            window.insetsController?.let { controller ->
                val lightAppearance = if (dark) 0 else
                    android.view.WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS
                controller.setSystemBarsAppearance(
                    lightAppearance,
                    android.view.WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS,
                )
                controller.setSystemBarsAppearance(
                    if (dark) 0 else android.view.WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS,
                    android.view.WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS,
                )
            }
        } else {
            @Suppress("DEPRECATION")
            var flags = window.decorView.systemUiVisibility or
                View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
                View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
                View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
            flags = flags and View.SYSTEM_UI_FLAG_FULLSCREEN.inv()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                flags = if (dark) {
                    flags and View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR.inv()
                } else {
                    flags or View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR
                }
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                flags = if (dark) {
                    flags and View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR.inv()
                } else {
                    flags or View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR
                }
            }
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility = flags
        }

        applyNavigationBarVisibility()
    }

    /** Mantém a status bar visível e oculta somente a navigation bar. */
    private fun applyNavigationBarVisibility() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            window.insetsController?.let { controller ->
                controller.systemBarsBehavior =
                    android.view.WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                controller.show(android.view.WindowInsets.Type.statusBars())
                controller.hide(android.view.WindowInsets.Type.navigationBars())
            }
        } else {
            @Suppress("DEPRECATION")
            val flags = (
                window.decorView.systemUiVisibility or
                    View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
                    View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
                    View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION or
                    View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or
                    View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                ) and View.SYSTEM_UI_FLAG_FULLSCREEN.inv()
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility = flags
        }
    }

    private fun startGoogleSignIn(call: MethodCall, result: MethodChannel.Result) {
        nativeAuthScope.launch {
            try {
                // Reutiliza o challenge devolvido pelo Worker. O token Google
                // passa a conter exatamente o nonce que o backend vai validar.
                val suppliedNonce = call.argument<String>("nonce")
                val nonce = suppliedNonce?.takeIf {
                    it.length in 16..256 && it.matches(Regex("^[A-Za-z0-9_-]+$"))
                } ?: generateNonce()
                val googleIdOption = GetGoogleIdOption.Builder()
                    .setFilterByAuthorizedAccounts(false)
                    .setServerClientId(BuildConfig.GOOGLE_WEB_CLIENT_ID)
                    .setNonce(nonce)
                    .build()
                val request = GetCredentialRequest.Builder()
                    .addCredentialOption(googleIdOption)
                    .build()
                val credentialManager = CredentialManager.create(this@MainActivity)
                val response = credentialManager.getCredential(this@MainActivity, request)
                val credential = response.credential
                if (credential is CustomCredential &&
                    credential.type == GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL
                ) {
                    val googleCredential = GoogleIdTokenCredential.createFrom(credential.data)
                    result.success(
                        mapOf(
                            "idToken" to googleCredential.idToken,
                            "email" to googleCredential.email,
                            "displayName" to (googleCredential.displayName ?: ""),
                            "photoUrl" to (googleCredential.profilePictureUri?.toString() ?: ""),
                            "nonce" to nonce,
                        ),
                    )
                } else {
                    result.error("invalid_credential", "A credencial devolvida não é do Google.", null)
                }
            } catch (_: NoCredentialException) {
                result.error("no_credential", "Nenhuma conta Google disponível neste dispositivo.", null)
            } catch (error: Exception) {
                result.error("google_sign_in_failed", error.message, null)
            }
        }
    }

    private fun generateNonce(): String {
        val bytes = ByteArray(32)
        SecureRandom().nextBytes(bytes)
        return Base64.encodeToString(bytes, Base64.URL_SAFE or Base64.NO_WRAP or Base64.NO_PADDING)
    }

    private fun isDefaultBrowser(): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val roleManager = getSystemService(RoleManager::class.java)
                roleManager?.isRoleHeld(RoleManager.ROLE_BROWSER) == true
            } else {
                val intent = Intent(Intent.ACTION_VIEW, Uri.parse("https://example.com"))
                val resolveInfo = packageManager.resolveActivity(intent, PackageManager.MATCH_DEFAULT_ONLY)
                resolveInfo?.activityInfo?.packageName == packageName
            }
        } catch (_: Exception) {
            false
        }
    }

    private fun requestDefaultBrowser(): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val roleManager = getSystemService(RoleManager::class.java) ?: return false
                if (!roleManager.isRoleAvailable(RoleManager.ROLE_BROWSER)) return false
                if (roleManager.isRoleHeld(RoleManager.ROLE_BROWSER)) return true
                startActivityForResult(roleManager.createRequestRoleIntent(RoleManager.ROLE_BROWSER), 7402)
            } else {
                startActivity(Intent("android.settings.MANAGE_DEFAULT_APPS_SETTINGS"))
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    /** Called only after an individual website asks to use the camera/microphone. */
    internal fun requestOrbitWebPermissions(request: PermissionRequest, origin: String) {
        val parsedOrigin = Uri.parse(origin)
        if (parsedOrigin.scheme != "https" && parsedOrigin.host != "localhost") {
            request.deny()
            return
        }
        val resources = request.resources?.toSet().orEmpty()
        val video = PermissionRequest.RESOURCE_VIDEO_CAPTURE
        val audio = PermissionRequest.RESOURCE_AUDIO_CAPTURE
        if (resources.isEmpty() || resources.any { it != video && it != audio }) {
            request.deny()
            return
        }
        val androidPermissions = buildList {
            if (video in resources) add(Manifest.permission.CAMERA)
            if (audio in resources) add(Manifest.permission.RECORD_AUDIO)
        }.toTypedArray()
        val displayName = origin.removePrefix("https://").removePrefix("http://").substringBefore('/')
        showNativePermissionSheet(
            title = "Permitir acesso ao dispositivo?",
            message = "$displayName pretende utilizar ${buildList { if (video in resources) add("a câmara"); if (audio in resources) add("o microfone") }.joinToString(" e ")}.",
            negativeLabel = "Bloquear",
            positiveLabel = "Permitir",
            onNegative = { request.deny() },
            onPositive = {
                requestRuntimePermissions(androidPermissions) { granted ->
                    try {
                        if (granted) request.grant(resources.toTypedArray()) else request.deny()
                    } catch (_: RuntimeException) {
                        // O site pode ter cancelado o pedido enquanto o diálogo Android estava aberto.
                    }
                }
            },
            onDismiss = { request.deny() },
        )
    }

    /** A geolocalização também exige a permissão do Android e consentimento do site. */
    internal fun requestOrbitGeolocation(origin: String, callback: GeolocationPermissions.Callback) {
        val parsedOrigin = Uri.parse(origin)
        if (parsedOrigin.scheme != "https" && parsedOrigin.host != "localhost") {
            callback.invoke(origin, false, false)
            return
        }
        val host = origin.removePrefix("https://").removePrefix("http://").substringBefore('/')
        val savedDecision = webPermissionPreferences.getString("geo:$origin", null)
        val hasSystemPermission = Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
            checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED ||
            checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
        if (savedDecision == "allow" && hasSystemPermission) {
            callback.invoke(origin, true, false)
            return
        }
        if (savedDecision == "deny") {
            callback.invoke(origin, false, false)
            return
        }
        showNativePermissionSheet(
            title = "Permitir localização?",
            message = "$host pretende aceder à localização deste dispositivo.",
            negativeLabel = "Bloquear",
            positiveLabel = "Permitir",
            onNegative = {
                webPermissionPreferences.edit().putString("geo:$origin", "deny").apply()
                callback.invoke(origin, false, false)
            },
            onPositive = {
                requestRuntimeLocationPermissions { granted ->
                    webPermissionPreferences.edit().putString("geo:$origin", if (granted) "allow" else "deny").apply()
                    callback.invoke(origin, granted, false)
                }
            },
            onDismiss = { callback.invoke(origin, false, false) },
        )
    }

    /** Permissões solicitadas por páginas Web usam a superfície Paper-Sheet do browser. */
    private fun showNativePermissionSheet(
        title: String,
        message: String,
        negativeLabel: String,
        positiveLabel: String,
        onNegative: () -> Unit,
        onPositive: () -> Unit,
        onDismiss: () -> Unit,
    ) {
        val dark = isAppDarkTheme()
        val surfaceColor = when {
            !dark -> Color.WHITE
            isAppPureBlackTheme() -> Color.rgb(25, 25, 25)
            else -> Color.rgb(43, 45, 48)
        }
        val textColor = if (dark) Color.rgb(230, 230, 232) else Color.rgb(32, 33, 36)
        val mutedColor = if (dark) Color.rgb(178, 180, 184) else Color.rgb(95, 99, 104)
        val accentColor = if (dark) Color.rgb(138, 180, 248) else Color.rgb(26, 115, 232)
        val themedContext = ContextThemeWrapper(
            this,
            if (dark) R.style.LooplyDialog_Dark else R.style.LooplyDialog_Light,
        )
        val dialogView = LayoutInflater.from(themedContext).inflate(R.layout.dialog_native, null, false)
        dialogView.findViewById<View>(R.id.dialog_handle).background = GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = dpToPx(2).toFloat()
            setColor(Color.argb(105, Color.red(mutedColor), Color.green(mutedColor), Color.blue(mutedColor)))
        }
        dialogView.findViewById<TextView>(R.id.dialog_title).apply {
            text = title
            setTextColor(textColor)
        }
        dialogView.findViewById<TextView>(R.id.dialog_message).apply {
            text = message
            setTextColor(mutedColor)
        }
        dialogView.findViewById<TextView>(R.id.dialog_secondary_message).visibility = View.GONE
        dialogView.background = GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            val radius = dpToPx(16).toFloat()
            setCornerRadii(floatArrayOf(radius, radius, radius, radius, 0f, 0f, 0f, 0f))
            setColor(surfaceColor)
        }

        val dialog = Dialog(themedContext).apply {
            setContentView(dialogView)
            setCancelable(true)
            setCanceledOnTouchOutside(true)
        }
        var resolved = false
        fun resolve(action: () -> Unit) {
            if (resolved) return
            resolved = true
            action()
            dialog.dismiss()
        }
        val actions = dialogView.findViewById<LinearLayout>(R.id.dialog_actions)
        fun makeAction(label: String, primary: Boolean, callback: () -> Unit): Button = Button(themedContext).apply {
            text = label
            isAllCaps = false
            textSize = 14f
            minWidth = 0
            minimumWidth = dpToPx(52)
            minHeight = 0
            minimumHeight = dpToPx(44)
            setPadding(dpToPx(12), dpToPx(8), dpToPx(12), dpToPx(8))
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dpToPx(22).toFloat()
                setColor(if (primary) accentColor else Color.TRANSPARENT)
            }
            setTextColor(if (primary) Color.WHITE else mutedColor)
            setOnClickListener { resolve(callback) }
        }
        actions.addView(makeAction(negativeLabel, false, onNegative), LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT,
        ).apply { marginStart = dpToPx(6) })
        actions.addView(makeAction(positiveLabel, true, onPositive), LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT,
        ).apply { marginStart = dpToPx(6) })
        dialog.setOnCancelListener { if (!resolved) { resolved = true; onDismiss() } }
        dialog.setOnDismissListener {
            if (!resolved) { resolved = true; onDismiss() }
            window.decorView.post { applyWindowTheme(readSavedThemeMode(), readSavedPureBlack()) }
        }
        try {
            dialog.window?.setWindowAnimations(R.style.LooplyPaperSheetWindowAnimation)
            dialog.show()
            dialog.window?.setBackgroundDrawable(ColorDrawable(Color.TRANSPARENT))
            dialog.window?.addFlags(android.view.WindowManager.LayoutParams.FLAG_DIM_BEHIND)
            dialog.window?.let { dialogWindow ->
                dialogWindow.statusBarColor = if (dark) Color.rgb(18, 19, 21) else Color.rgb(205, 207, 211)
                dialogWindow.navigationBarColor = surfaceColor
                val attributes = dialogWindow.attributes
                attributes.dimAmount = .38f
                dialogWindow.attributes = attributes
                dialogWindow.setGravity(Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL)
                dialogWindow.setLayout(minOf(dpToPx(560), resources.displayMetrics.widthPixels), ViewGroup.LayoutParams.WRAP_CONTENT)
                dialogWindow.setSoftInputMode(android.view.WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    dialogWindow.insetsController?.setSystemBarsAppearance(
                        if (dark) 0 else android.view.WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS or android.view.WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS,
                        android.view.WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS or android.view.WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS,
                    )
                }
            }
        } catch (_: RuntimeException) {
            if (!resolved) { resolved = true; onDismiss() }
        }
    }

    private fun requestRuntimeLocationPermissions(callback: (Boolean) -> Unit) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            callback(true)
            return
        }
        val hasCoarse = checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
        val hasFine = checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
        if (hasCoarse || hasFine) {
            callback(true)
            return
        }
        if (pendingRuntimePermissionCallback != null) {
            callback(false)
            return
        }
        pendingRuntimePermissionNames = setOf(
            Manifest.permission.ACCESS_COARSE_LOCATION,
            Manifest.permission.ACCESS_FINE_LOCATION,
        )
        pendingLocationPermissionAcceptAny = true
        pendingRuntimePermissionCallback = callback
        requestPermissions(
            arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION, Manifest.permission.ACCESS_FINE_LOCATION),
            runtimePermissionRequestCode,
        )
    }

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33 || checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) {
            result.success(true)
            return
        }
        if (pendingNotificationPermissionResult != null) {
            result.error("permission_request_in_progress", "Já existe um pedido de permissão em curso.", null)
            return
        }
        pendingNotificationPermissionResult = result
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFICATION_PERMISSION_REQUEST_CODE)
    }

    private fun showBrowseItNotification(title: String, body: String, id: Int, progress: Int, ongoing: Boolean, completed: Boolean) {
        if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
        val manager = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(NotificationChannel("browseit_updates", "BrowseIt", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "Respostas da IA e estado das transferências"
                setShowBadge(true)
            })
        }
        val openApp = android.app.PendingIntent.getActivity(
            this, id, Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }, android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(this, "browseit_updates") else Notification.Builder(this)
        builder.setSmallIcon(if (completed) android.R.drawable.stat_sys_download_done else android.R.drawable.stat_notify_more)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setContentIntent(openApp)
            .setAutoCancel(!ongoing)
            .setOnlyAlertOnce(true)
            .setOngoing(ongoing)
        if (progress >= 0) builder.setProgress(100, progress.coerceIn(0, 100), false)
        manager.notify(id, builder.build())
    }

    private fun requestRuntimePermissions(permissions: Array<String>, callback: (Boolean) -> Unit) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            callback(true)
            return
        }
        val missing = permissions.distinct().filter {
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED
        }
        if (missing.isEmpty()) {
            callback(true)
            return
        }
        if (pendingRuntimePermissionCallback != null) {
            callback(false)
            return
        }
        pendingRuntimePermissionNames = missing.toSet()
        pendingLocationPermissionAcceptAny = false
        pendingRuntimePermissionCallback = callback
        requestPermissions(missing.toTypedArray(), runtimePermissionRequestCode)
    }

    @Deprecated("Deprecated in Android API; retained for compatibility with the FlutterActivity permission callback")
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == NOTIFICATION_PERMISSION_REQUEST_CODE) {
            val granted = Build.VERSION.SDK_INT < 33 || checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
            pendingNotificationPermissionResult?.success(granted)
            pendingNotificationPermissionResult = null
            return
        }
        if (requestCode != runtimePermissionRequestCode) return
        val callback = pendingRuntimePermissionCallback
        val required = pendingRuntimePermissionNames
        pendingRuntimePermissionCallback = null
        pendingRuntimePermissionNames = emptySet()
        val granted = required.isNotEmpty() && if (pendingLocationPermissionAcceptAny) {
            required.any { checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }
        } else {
            required.all { checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }
        }
        pendingLocationPermissionAcceptAny = false
        callback?.invoke(granted)
    }

    @Deprecated("Deprecated in Android API; retained for Flutter compatibility")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)

        if (requestCode == APK_UNKNOWN_SOURCES_REQUEST_CODE) {
            val uri = pendingApkInstallUri
            pendingApkInstallUri = null
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || packageManager.canRequestPackageInstalls()) {
                if (uri != null) launchApkPackageInstaller(uri)
            } else {
                android.widget.Toast.makeText(this, "Autoriza o BrowseIt a instalar aplicações para continuar.", android.widget.Toast.LENGTH_LONG).show()
            }
            return
        }

        if (requestCode == DOCUMENTS_TREE_REQUEST_CODE) {
            val callback = pendingDocumentsTreeResult
            pendingDocumentsTreeResult = null
            val treeUri = data?.data
            if (resultCode == android.app.Activity.RESULT_OK && treeUri != null) {
                persistTreePermission(treeUri, data?.flags ?: 0)
                storageAccessPreferences().edit().putString(PREF_DOCUMENTS_TREE_URI, treeUri.toString()).apply()
                val offset = pendingDocumentsOffset
                val limit = pendingDocumentsLimit
                nativeMediaScope.launch {
                    try {
                        val documents = readDocumentLibrary(treeUri, offset, limit)
                        runOnUiThread { callback?.success(documents) }
                    } catch (error: Exception) {
                        runOnUiThread {
                            callback?.error("document_query_failed", error.message ?: "Não foi possível consultar a pasta selecionada.", null)
                        }
                    }
                }
            } else {
                callback?.error(
                    "document_folder_not_selected",
                    "Seleciona uma pasta do armazenamento (por exemplo, Armazenamento interno) para listar os documentos disponíveis.",
                    null,
                )
            }
            return
        }

        if (requestCode != ORBIT_BROWSER_REQUEST_CODE) return
        val callback = pendingOrbitBrowserResult ?: return
        val returnedInstanceId = data?.getStringExtra(OrbitBrowserActivity.RESULT_INSTANCE_ID)
        if (returnedInstanceId.isNullOrBlank() || returnedInstanceId != pendingOrbitBrowserInstanceId) {
            // A retained/evicted Activity may finish after a newer tab has
            // opened. Ignore its result instead of completing the newer call
            // or recording a false browser-crash report.
            return
        }
        if (resultCode != android.app.Activity.RESULT_OK) {
            NativeCrashReporter.recordIssue(
                context = applicationContext,
                area = "browser",
                title = "Browser Kotlin terminou sem resultado",
                message = "A Activity nativa terminou antes de devolver o estado da navegação.",
                errorType = "NativeBrowserActivityAborted",
                metadata = JSONObject().put("resultCode", resultCode),
            )
        }
        NativeCrashReporter.clearActiveArea(applicationContext, "browser")
        pendingOrbitBrowserResult = null
        pendingOrbitBrowserInstanceId = null
        if (resultCode == android.app.Activity.RESULT_OK) {
            callback.success(hashMapOf<String, Any?>(
                "url" to data?.getStringExtra(OrbitBrowserActivity.RESULT_URL),
                "title" to data?.getStringExtra(OrbitBrowserActivity.RESULT_TITLE),
                "tabId" to data?.getStringExtra(OrbitBrowserActivity.RESULT_TAB_ID),
                "action" to data?.getStringExtra(OrbitBrowserActivity.RESULT_ACTION),
                "newUrl" to data?.getStringExtra(OrbitBrowserActivity.RESULT_NEW_URL),
                "thumbnail" to data?.getByteArrayExtra(OrbitBrowserActivity.RESULT_THUMBNAIL),
                "transitionScreenshot" to data?.getByteArrayExtra(OrbitBrowserActivity.RESULT_TRANSITION_SCREENSHOT),
            ))
        } else callback.success(hashMapOf("action" to "home"))
    }

    private fun deliverRetainedOrbitBrowser(payload: HashMap<String, Any?>): Boolean {
        val callback = pendingOrbitBrowserResult ?: return false
        val instanceId = payload["instanceId"]?.toString()
        if (instanceId.isNullOrBlank() || instanceId != pendingOrbitBrowserInstanceId) return false
        pendingOrbitBrowserResult = null
        pendingOrbitBrowserInstanceId = null
        NativeCrashReporter.clearActiveArea(applicationContext, "browser")
        callback.success(payload)
        return true
    }

    /**
     * Menu popup 100% nativo do Android: usa androidx.appcompat.widget.PopupMenu,
     * o mesmo componente usado nos menus de overflow do sistema. A animação de
     * abertura/fecho, a elevação e o ripple dos itens vêm todos do próprio
     * Android — nada disso é desenhado manualmente pelo Flutter ou pela app.
     *
     * O primeiro item ("Pesquisa com IA") usa um actionView customizado com um
     * SwitchCompat, a forma suportada pelo Android de colocar um controlo
     * interativo dentro de um item de menu nativo.
     */
    private fun openNativeBrowser(call: MethodCall, result: MethodChannel.Result) {
        val rawUrl = call.argument<String>("url")?.trim().takeUnless { it.isNullOrEmpty() }
            ?: "https://www.google.com"
        val uri = runCatching { Uri.parse(rawUrl) }.getOrNull()
        if (uri == null || uri.scheme !in listOf("http", "https") || uri.host.isNullOrBlank()) {
            result.error("invalid_native_browser_url", "O endereço do browser é inválido.", null)
            return
        }
        val requestedTabId = call.argument<String>("tabId") ?: ""
        val requestedIncognito = call.argument<Boolean>("isIncognito") ?: false
        val requestedTabCount = call.argument<Int>("tabCount") ?: 1
        val labels = call.argument<Map<String, String>>("menuLabels") ?: emptyMap()
        val labelsJson = JSONObject(labels).toString()

        // If the exact same normal tab is still alive under MainActivity, bring
        // that Activity forward instead of constructing a new WebView and
        // reloading the current page.
        val retainedIntent = OrbitBrowserActivity.createRetainedResumeIntent(
            this,
            requestedTabId,
            requestedIncognito,
            requestedTabCount,
            labelsJson,
        )
        if (retainedIntent != null) {
            if (pendingOrbitBrowserResult != null) {
                result.error("browser_already_open", "O browser nativo já está aberto.", null)
                return
            }
            // Keep this MethodChannel call pending until the retained Activity
            // returns to Flutter. The same contract is used for new WebViews,
            // so the Dart route can process its normal `home` result exactly once.
            pendingOrbitBrowserResult = result
            pendingOrbitBrowserInstanceId = retainedIntent.getStringExtra(OrbitBrowserActivity.EXTRA_INSTANCE_ID)
            try {
                NativeCrashReporter.setActiveArea(applicationContext, "browser")
                startActivity(retainedIntent)
                if (pendingOrbitBrowserPopTransition) {
                    overridePendingTransition(R.anim.browser_settings_pop_enter, R.anim.browser_settings_pop_exit)
                    pendingOrbitBrowserPopTransition = false
                } else {
                    overridePendingTransition(0, 0)
                }
            } catch (error: Exception) {
                pendingOrbitBrowserResult = null
                pendingOrbitBrowserInstanceId = null
                NativeCrashReporter.clearActiveArea(applicationContext, "browser")
                result.error("native_browser_resume_failed", error.message, null)
            }
            return
        }

        if (pendingOrbitBrowserResult != null) {
            result.error("browser_already_open", "O browser nativo já está aberto.", null)
            return
        }

        val instanceId = java.util.UUID.randomUUID().toString()
        val intent = Intent(this, OrbitBrowserActivity::class.java).apply {
            putExtra(OrbitBrowserActivity.EXTRA_INSTANCE_ID, instanceId)
            putExtra(OrbitBrowserActivity.EXTRA_URL, uri.toString())
            putExtra(OrbitBrowserActivity.EXTRA_TAB_ID, requestedTabId)
            putExtra(OrbitBrowserActivity.EXTRA_INCOGNITO, requestedIncognito)
            putExtra(OrbitBrowserActivity.EXTRA_TAB_COUNT, requestedTabCount)
            putExtra(OrbitBrowserActivity.EXTRA_PREVIEW_ONLY, call.argument<Boolean>("previewOnly") ?: false)
            putExtra(OrbitBrowserActivity.EXTRA_MENU_LABELS_JSON, labelsJson)
            putExtra("com.looply.browser.app.orbit.SKIP_ENTER_ANIMATION", call.argument<Boolean>("skipNativeEnterAnimation") ?: false)
            putExtra("com.looply.browser.app.orbit.FADE_ENTER_ANIMATION", call.argument<Boolean>("fadeNativeEnterTransition") ?: false)
        }
        pendingOrbitBrowserResult = result
        pendingOrbitBrowserInstanceId = instanceId
        NativeCrashReporter.setActiveArea(applicationContext, "browser")
        try {
            startActivityForResult(intent, ORBIT_BROWSER_REQUEST_CODE)
            when {
                intent.getBooleanExtra("com.looply.browser.app.orbit.SKIP_ENTER_ANIMATION", false) -> {
                    pendingOrbitBrowserPopTransition = false
                    overridePendingTransition(0, 0)
                }
                pendingOrbitBrowserPopTransition -> {
                    overridePendingTransition(R.anim.browser_settings_pop_enter, R.anim.browser_settings_pop_exit)
                    pendingOrbitBrowserPopTransition = false
                }
                else ->
                    overridePendingTransition(android.R.anim.fade_in, android.R.anim.fade_out)
            }
        } catch (error: Exception) {
            pendingOrbitBrowserResult = null
            NativeCrashReporter.clearActiveArea(applicationContext, "browser")
            NativeCrashReporter.recordIssue(
                context = applicationContext,
                area = "browser",
                title = "Falha ao abrir o Browser Kotlin",
                message = error.message ?: error.toString(),
                errorType = error.javaClass.name,
                stackTrace = error.stackTraceToString(),
                metadata = JSONObject().put("phase", "startActivityForResult"),
            )
            result.error("native_browser_unavailable", error.message, null)
        }
    }

    private fun storageAccessPreferences(): SharedPreferences =
        getSharedPreferences(STORAGE_ACCESS_PREFS, Context.MODE_PRIVATE)

    private fun persistTreePermission(uri: Uri, returnedFlags: Int) {
        val requested = returnedFlags and (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
        val flags = if (requested == 0) Intent.FLAG_GRANT_READ_URI_PERMISSION else requested
        runCatching { contentResolver.takePersistableUriPermission(uri, flags) }
    }

    private fun launchTreePicker(requestCode: Int, result: MethodChannel.Result): Boolean {
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
            addFlags(Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
            addFlags(Intent.FLAG_GRANT_PREFIX_URI_PERMISSION)
        }
        return try {
            startActivityForResult(intent, requestCode)
            true
        } catch (error: Exception) {
            result.error("storage_picker_unavailable", error.message ?: "O seletor de pastas do Android não está disponível.", null)
            false
        }
    }

    private fun getAvailableStatuses(result: MethodChannel.Result) {
        val permissions = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            arrayOf(Manifest.permission.READ_MEDIA_IMAGES, Manifest.permission.READ_MEDIA_VIDEO)
        } else {
            arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
        }

        requestRuntimePermissions(permissions) { granted ->
            if (!granted) {
                result.error(
                    "status_media_permission_denied",
                    "Permite o acesso a fotografias e vídeos para procurar os estados do WhatsApp.",
                    null,
                )
                return@requestRuntimePermissions
            }

            nativeMediaScope.launch {
                try {
                    val rows = scanWhatsAppStatusFiles()
                    runOnUiThread { result.success(rows) }
                } catch (error: Exception) {
                    runOnUiThread {
                        result.error(
                            "status_query_failed",
                            error.message ?: "Não foi possível ler a cache de estados do WhatsApp.",
                            null,
                        )
                    }
                }
            }
        }
    }

    /**
     * WhatsApp stores statuses that have already been opened in a hidden
     * .Statuses directory. The folder is not indexed by MediaStore because it
     * is hidden from gallery apps, so scan the known shared-storage locations
     * directly after the user grants photo/video access.
     */
    private fun scanWhatsAppStatusFiles(): List<Map<String, Any?>> {
        val storageRoot = Environment.getExternalStorageDirectory()
        val statusDirectories = listOf(
            File(storageRoot, "Android/media/com.whatsapp/WhatsApp/Media/.Statuses") to "WhatsApp",
            File(storageRoot, "WhatsApp/Media/.Statuses") to "WhatsApp",
            File(storageRoot, "Android/media/com.whatsapp.w4b/WhatsApp Business/Media/.Statuses") to "WhatsApp Business",
            File(storageRoot, "WhatsApp Business/Media/.Statuses") to "WhatsApp Business",
        )
        val extensions = setOf("jpg", "jpeg", "png", "webp", "gif", "mp4", "3gp", "mkv", "webm")
        val found = LinkedHashMap<String, Pair<File, String>>()
        for ((directory, source) in statusDirectories) {
            if (!directory.exists() || !directory.isDirectory) continue
            val children = directory.listFiles()
                ?: throw SecurityException("O Android bloqueou o acesso à cache de estados em ${directory.absolutePath}. Confirma a permissão de fotografias e vídeos.")
            for (file in children) {
                if (!file.isFile || !file.canRead()) continue
                if (file.extension.lowercase(Locale.ROOT) !in extensions) continue
                found[file.canonicalPath] = file to source
            }
        }

        return found.values
            .mapNotNull { (file, source) ->
                val extension = file.extension.lowercase(Locale.ROOT)
                val mime = android.webkit.MimeTypeMap.getSingleton()
                    .getMimeTypeFromExtension(extension)
                    ?: when (extension) {
                        "jpg", "jpeg" -> "image/jpeg"
                        "png" -> "image/png"
                        "webp" -> "image/webp"
                        "gif" -> "image/gif"
                        "mp4" -> "video/mp4"
                        "3gp" -> "video/3gpp"
                        "mkv" -> "video/x-matroska"
                        "webm" -> "video/webm"
                        else -> return@mapNotNull null
                    }
                if (!mime.startsWith("image/") && !mime.startsWith("video/")) return@mapNotNull null
                hashMapOf<String, Any?>(
                    "id" to file.absolutePath,
                    "uri" to Uri.fromFile(file).toString(),
                    "path" to file.absolutePath,
                    "name" to file.name,
                    "mimeType" to mime,
                    "size" to file.length(),
                    "modifiedAt" to file.lastModified(),
                    "source" to source,
                )
            }
            .sortedByDescending { it["modifiedAt"] as? Long ?: 0L }
    }

    private fun readSavedStatuses(): List<Map<String, Any?>> {
        val directory = File(filesDir, "browseit-statuses")
        if (!directory.exists()) return emptyList()
        return directory.listFiles()?.filter { it.isFile }?.sortedByDescending { it.lastModified() }?.map { file ->
            val mime = android.webkit.MimeTypeMap.getSingleton()
                .getMimeTypeFromExtension(file.extension.lowercase(Locale.ROOT)).orEmpty()
            hashMapOf<String, Any?>(
                "id" to file.absolutePath,
                "uri" to Uri.fromFile(file).toString(),
                "path" to file.absolutePath,
                "name" to file.name,
                "mimeType" to mime,
                "size" to file.length(),
            )
        } ?: emptyList()
    }

    private fun saveCachedStatus(call: MethodCall, result: MethodChannel.Result) {
        val rawUri = call.argument<String>("uri")?.takeIf { it.isNotBlank() }
        if (rawUri == null) {
            result.error("invalid_status_uri", "O estado não contém um endereço válido.", null)
            return
        }
        nativeMediaScope.launch {
            try {
                val sourceUri = Uri.parse(rawUri)
                val requestedName = call.argument<String>("name")?.takeIf { it.isNotBlank() } ?: "whatsapp-status"
                val safeName = requestedName.replace(Regex("[^A-Za-z0-9._-]"), "_").take(120).ifBlank { "whatsapp-status" }
                val directory = File(filesDir, "browseit-statuses").apply { mkdirs() }
                val target = File(directory, "${System.currentTimeMillis()}-$safeName")
                val input = if (sourceUri.scheme == "file" && !sourceUri.path.isNullOrBlank()) {
                    FileInputStream(File(sourceUri.path!!))
                } else {
                    contentResolver.openInputStream(sourceUri)
                        ?: throw IllegalStateException("O Android não conseguiu ler o estado em cache.")
                }
                input.use { source -> FileOutputStream(target).use { output -> source.copyTo(output) } }
                val mime = call.argument<String>("mimeType")?.takeIf { it.isNotBlank() }
                    ?: contentResolver.getType(sourceUri).orEmpty()
                val payload = hashMapOf<String, Any?>(
                    "id" to target.absolutePath,
                    "uri" to Uri.fromFile(target).toString(),
                    "path" to target.absolutePath,
                    "name" to target.name,
                    "mimeType" to mime,
                    "size" to target.length(),
                )
                runOnUiThread { result.success(payload) }
            } catch (error: Exception) {
                runOnUiThread { result.error("status_save_failed", error.message ?: "Não foi possível copiar o estado.", null) }
            }
        }
    }

    private fun readDocumentChildren(treeUri: Uri, parentDocumentId: String): List<Map<String, Any?>> {
        val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, parentDocumentId)
        val projection = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
            DocumentsContract.Document.COLUMN_SIZE,
            DocumentsContract.Document.COLUMN_LAST_MODIFIED,
        )
        val rows = ArrayList<Map<String, Any?>>()
        contentResolver.query(childrenUri, projection, null, null, null)?.use { cursor ->
            val idColumn = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
            val nameColumn = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
            val mimeColumn = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_MIME_TYPE)
            val sizeColumn = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_SIZE)
            val modifiedColumn = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_LAST_MODIFIED)
            while (cursor.moveToNext()) {
                val id = if (idColumn >= 0) cursor.getString(idColumn).orEmpty() else ""
                if (id.isBlank()) continue
                rows.add(hashMapOf(
                    "id" to id,
                    "name" to if (nameColumn >= 0) cursor.getString(nameColumn).orEmpty() else "",
                    "mimeType" to if (mimeColumn >= 0) cursor.getString(mimeColumn).orEmpty() else "application/octet-stream",
                    "size" to if (sizeColumn >= 0 && !cursor.isNull(sizeColumn)) cursor.getLong(sizeColumn) else 0L,
                    "modifiedAt" to if (modifiedColumn >= 0 && !cursor.isNull(modifiedColumn)) cursor.getLong(modifiedColumn) else 0L,
                ))
            }
        }
        return rows
    }

    private fun queryDocumentLibrary(offset: Int, limit: Int, result: MethodChannel.Result) {
        val rawTree = storageAccessPreferences().getString(PREF_DOCUMENTS_TREE_URI, null)
        if (rawTree.isNullOrBlank()) {
            if (pendingDocumentsTreeResult != null) {
                result.error("documents_picker_busy", "O seletor de pastas já está aberto.", null)
                return
            }
            pendingDocumentsOffset = offset.coerceAtLeast(0)
            pendingDocumentsLimit = limit.coerceIn(1, 100)
            pendingDocumentsTreeResult = result
            if (!launchTreePicker(DOCUMENTS_TREE_REQUEST_CODE, result)) pendingDocumentsTreeResult = null
            return
        }
        val treeUri = runCatching { Uri.parse(rawTree) }.getOrNull()
        if (treeUri == null) {
            storageAccessPreferences().edit().remove(PREF_DOCUMENTS_TREE_URI).apply()
            queryDocumentLibrary(offset, limit, result)
            return
        }
        nativeMediaScope.launch {
            try {
                val page = readDocumentLibrary(treeUri, offset, limit)
                runOnUiThread { result.success(page) }
            } catch (error: Exception) {
                runOnUiThread { result.error("document_query_failed", error.message ?: "Não foi possível consultar os documentos.", null) }
            }
        }
    }

    private fun readDocumentLibrary(treeUri: Uri, offset: Int, limit: Int): List<Map<String, Any?>> {
        val rootId = DocumentsContract.getTreeDocumentId(treeUri)
        val queue = ArrayDeque<Pair<String, Int>>()
        val visited = HashSet<String>()
        val documents = ArrayList<Map<String, Any?>>()
        queue.add(rootId to 0)
        var scanned = 0
        val maxScanned = 5000
        val maxDepth = 6
        val allowedExtensions = setOf(
            "pdf", "txt", "rtf", "doc", "docx", "xls", "xlsx", "ppt", "pptx",
            "csv", "md", "odt", "ods", "odp", "epub", "zip", "json", "xml",
        )
        while (queue.isNotEmpty() && scanned < maxScanned) {
            val (parentId, depth) = queue.removeFirst()
            if (!visited.add(parentId) || depth > maxDepth) continue
            val children = readDocumentChildren(treeUri, parentId)
            scanned += children.size
            for (row in children) {
                val id = row["id"]?.toString().orEmpty()
                val name = row["name"]?.toString().orEmpty()
                val mime = row["mimeType"]?.toString().orEmpty()
                if (mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                    if (depth < maxDepth && name != "Android" && !name.startsWith(".")) queue.add(id to (depth + 1))
                    continue
                }
                val extension = name.substringAfterLast('.', "").lowercase(Locale.ROOT)
                if (extension !in allowedExtensions) continue
                val uri = runCatching { DocumentsContract.buildDocumentUriUsingTree(treeUri, id) }.getOrNull() ?: continue
                val resolvedMime = mime.ifBlank {
                    android.webkit.MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension).orEmpty()
                }
                documents.add(hashMapOf(
                    "id" to id,
                    "uri" to uri.toString(),
                    "name" to name,
                    "mimeType" to resolvedMime,
                    "size" to (row["size"] as? Long ?: 0L),
                    "modifiedAt" to (row["modifiedAt"] as? Long ?: 0L),
                ))
            }
        }
        return documents.sortedByDescending { (it["modifiedAt"] as? Long) ?: 0L }
            .drop(offset.coerceAtLeast(0))
            .take(limit.coerceIn(1, 100))
    }

    private fun openDocumentLibraryItem(call: MethodCall, result: MethodChannel.Result) {
        val rawUri = call.argument<String>("uri")?.takeIf { it.isNotBlank() }
        if (rawUri == null) {
            result.error("invalid_document_uri", "O documento não contém um endereço válido.", null)
            return
        }
        try {
            val uri = Uri.parse(rawUri)
            val name = call.argument<String>("name")?.takeIf { it.isNotBlank() } ?: "document"
            val mime = call.argument<String>("mimeType")?.takeIf { it.isNotBlank() }
                ?: contentResolver.getType(uri).orEmpty()
            val cached = copyUriToViewerCache(uri, name)
            launchNativeViewer(cached, name, mime, result)
        } catch (error: Exception) {
            result.error("document_open_failed", error.message ?: "Não foi possível abrir o documento.", null)
        }
    }

    private fun queryMediaLibrary(kind: String, offset: Int, limit: Int, filterId: String?, result: MethodChannel.Result) {
        val permission = when (kind.lowercase()) {
            "audio" -> if (Build.VERSION.SDK_INT >= 33) Manifest.permission.READ_MEDIA_AUDIO else Manifest.permission.READ_EXTERNAL_STORAGE
            "video" -> if (Build.VERSION.SDK_INT >= 33) Manifest.permission.READ_MEDIA_VIDEO else Manifest.permission.READ_EXTERNAL_STORAGE
            "image", "images", "photo", "photos" -> if (Build.VERSION.SDK_INT >= 33) Manifest.permission.READ_MEDIA_IMAGES else Manifest.permission.READ_EXTERNAL_STORAGE
            else -> {
                result.error("invalid_media_kind", "Tipo de biblioteca desconhecido.", null)
                return
            }
        }
        requestRuntimePermissions(arrayOf(permission)) { granted ->
            if (!granted) {
                result.error("media_permission_denied", "Permissão de acesso aos ficheiros multimédia não concedida.", null)
                return@requestRuntimePermissions
            }
            nativeMediaScope.launch {
                try {
                    val page = readMediaLibrary(kind.lowercase(), offset.coerceAtLeast(0), limit.coerceIn(1, 48), filterId)
                    runOnUiThread { result.success(page) }
                } catch (error: Exception) {
                    runOnUiThread { result.error("media_query_failed", error.message ?: "Não foi possível ler a biblioteca multimédia.", null) }
                }
            }
        }
    }

    private fun readMediaLibrary(kind: String, offset: Int, limit: Int, filterId: String? = null): List<Map<String, Any?>> {
        val collection = when (kind) {
            "audio" -> MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
            "video" -> MediaStore.Video.Media.EXTERNAL_CONTENT_URI
            else -> MediaStore.Images.Media.EXTERNAL_CONTENT_URI
        }
        val baseColumns = arrayListOf(
            MediaStore.MediaColumns._ID,
            MediaStore.MediaColumns.DISPLAY_NAME,
            MediaStore.MediaColumns.MIME_TYPE,
            MediaStore.MediaColumns.SIZE,
            MediaStore.MediaColumns.DATE_ADDED,
        )
        when (kind) {
            "audio" -> baseColumns.addAll(listOf(
                MediaStore.Audio.Media.TITLE,
                MediaStore.Audio.Media.ARTIST,
                MediaStore.Audio.Media.ALBUM,
                MediaStore.Audio.Media.ALBUM_ID,
                MediaStore.Audio.Media.DURATION,
            ))
            "video" -> baseColumns.add(MediaStore.Video.Media.DURATION)
            else -> baseColumns.addAll(listOf(MediaStore.Images.Media.WIDTH, MediaStore.Images.Media.HEIGHT))
        }
        val items = ArrayList<Map<String, Any?>>()
        val order = "${MediaStore.MediaColumns.DATE_ADDED} DESC"
        val cursor = if (!filterId.isNullOrBlank()) {
            contentResolver.query(
                collection,
                baseColumns.toTypedArray(),
                "${MediaStore.MediaColumns._ID} = ?",
                arrayOf(filterId),
                null,
            )
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val queryArgs = Bundle().apply {
                putStringArray(ContentResolver.QUERY_ARG_SORT_COLUMNS, arrayOf(MediaStore.MediaColumns.DATE_ADDED))
                putInt(ContentResolver.QUERY_ARG_SORT_DIRECTION, ContentResolver.QUERY_SORT_DIRECTION_DESCENDING)
                putInt(ContentResolver.QUERY_ARG_LIMIT, limit)
                putInt(ContentResolver.QUERY_ARG_OFFSET, offset)
            }
            contentResolver.query(collection, baseColumns.toTypedArray(), queryArgs, null)
        } else {
            contentResolver.query(collection, baseColumns.toTypedArray(), null, null, order)
        }
        cursor?.use { cursor ->
            val idIndex = cursor.getColumnIndexOrThrow(MediaStore.MediaColumns._ID)
            val nameIndex = cursor.getColumnIndex(MediaStore.MediaColumns.DISPLAY_NAME)
            val mimeIndex = cursor.getColumnIndex(MediaStore.MediaColumns.MIME_TYPE)
            val sizeIndex = cursor.getColumnIndex(MediaStore.MediaColumns.SIZE)
            val dateIndex = cursor.getColumnIndex(MediaStore.MediaColumns.DATE_ADDED)
            val titleIndex = cursor.getColumnIndex(MediaStore.Audio.Media.TITLE)
            val artistIndex = cursor.getColumnIndex(MediaStore.Audio.Media.ARTIST)
            val albumIndex = cursor.getColumnIndex(MediaStore.Audio.Media.ALBUM)
            val albumIdIndex = cursor.getColumnIndex(MediaStore.Audio.Media.ALBUM_ID)
            val durationIndex = cursor.getColumnIndex(MediaStore.MediaColumns.DURATION)
            val widthIndex = cursor.getColumnIndex(MediaStore.Images.Media.WIDTH)
            val heightIndex = cursor.getColumnIndex(MediaStore.Images.Media.HEIGHT)
            if (filterId.isNullOrBlank() && Build.VERSION.SDK_INT < Build.VERSION_CODES.O && offset > 0) {
                cursor.moveToPosition(offset - 1)
            }
            var pageCount = 0
            while (cursor.moveToNext() && pageCount < limit) {
                pageCount++
                val id = cursor.getLong(idIndex)
                val uri = ContentUris.withAppendedId(collection, id)
                val name = if (nameIndex >= 0) cursor.getString(nameIndex).orEmpty() else ""
                val title = if (titleIndex >= 0) cursor.getString(titleIndex).orEmpty().ifBlank { name } else name
                val artworkBytes: ByteArray? = if (kind == "audio" && albumIdIndex >= 0) {
                    runCatching {
                        val albumId = cursor.getLong(albumIdIndex)
                        val artworkUri = Uri.parse("content://media/external/audio/albumart/$albumId")
                        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                        contentResolver.openInputStream(artworkUri)?.use { input ->
                            BitmapFactory.decodeStream(input, null, bounds)
                        }
                        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) {
                            null
                        } else {
                            var sample = 1
                            while (maxOf(bounds.outWidth / sample, bounds.outHeight / sample) > 420) sample *= 2
                            val options = BitmapFactory.Options().apply { inSampleSize = sample.coerceAtLeast(1) }
                            val bitmap = contentResolver.openInputStream(artworkUri)?.use { input ->
                                BitmapFactory.decodeStream(input, null, options)
                            }
                            if (bitmap == null) null else try {
                                ByteArrayOutputStream().use { output ->
                                    bitmap.compress(android.graphics.Bitmap.CompressFormat.JPEG, 78, output)
                                    val bytes = output.toByteArray()
                                    if (bytes.isNotEmpty() && bytes.size <= 180 * 1024) bytes else null
                                }
                            } finally {
                                bitmap.recycle()
                            }
                        }
                    }.getOrNull()
                } else null
                val mediaThumbnail: ByteArray? = if (kind != "audio" && Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    runCatching {
                        val bitmap = contentResolver.loadThumbnail(uri, Size(240, 300), null)
                        try {
                            ByteArrayOutputStream().use { output ->
                                bitmap.compress(android.graphics.Bitmap.CompressFormat.JPEG, 72, output)
                                val bytes = output.toByteArray()
                                if (bytes.isNotEmpty() && bytes.size <= 180 * 1024) bytes else null
                            }
                        } finally {
                            bitmap.recycle()
                        }
                    }.getOrNull()
                } else null
                items.add(hashMapOf(
                    "id" to id.toString(),
                    "uri" to uri.toString(),
                    "name" to name,
                    "title" to title,
                    "artist" to if (artistIndex >= 0) cursor.getString(artistIndex).orEmpty() else "",
                    "album" to if (albumIndex >= 0) cursor.getString(albumIndex).orEmpty() else "",
                    "artwork" to artworkBytes,
                    "thumbnail" to mediaThumbnail,
                    "mimeType" to if (mimeIndex >= 0) cursor.getString(mimeIndex).orEmpty() else "",
                    "size" to if (sizeIndex >= 0) cursor.getLong(sizeIndex) else 0L,
                    "dateAdded" to if (dateIndex >= 0) cursor.getLong(dateIndex) else 0L,
                    "duration" to if (durationIndex >= 0) cursor.getLong(durationIndex) else 0L,
                    "width" to if (widthIndex >= 0) cursor.getInt(widthIndex) else 0,
                    "height" to if (heightIndex >= 0) cursor.getInt(heightIndex) else 0,
                ))
            }
        }
        return items
    }

    private fun openMediaItem(call: MethodCall, result: MethodChannel.Result) {
        val rawUri = call.argument<String>("uri")?.takeIf { it.isNotBlank() }
        if (rawUri == null) {
            result.error("invalid_media_uri", "O endereço do ficheiro está vazio.", null)
            return
        }
        val uri = runCatching { Uri.parse(rawUri) }.getOrNull()
        if (uri == null || uri.scheme != "content") {
            result.error("invalid_media_uri", "O ficheiro multimédia não tem um endereço válido.", null)
            return
        }
        try {
            val name = call.argument<String>("name")?.takeIf { it.isNotBlank() } ?: "browseit-media"
            val mime = call.argument<String>("mimeType")?.takeIf { it.isNotBlank() }
                ?: contentResolver.getType(uri).orEmpty()
            val cached = copyUriToViewerCache(uri, name)
            launchNativeViewer(cached, name, mime, result)
        } catch (error: Exception) {
            result.error("media_open_failed", error.message ?: "Não foi possível abrir o ficheiro.", null)
        }
    }

    private fun openPickedFile(call: MethodCall, result: MethodChannel.Result) {
        val rawPath = call.argument<String>("path")?.takeIf { it.isNotBlank() }
        if (rawPath == null) {
            result.error("invalid_file_path", "O caminho do ficheiro está vazio.", null)
            return
        }
        try {
            val source = File(rawPath).canonicalFile
            if (!source.isFile) throw IllegalArgumentException("O ficheiro selecionado já não existe.")
            val folder = File(cacheDir, "browseit-viewer").apply { mkdirs() }
            val safeName = source.name.replace(Regex("[^A-Za-z0-9._-]"), "_").takeLast(120).ifBlank { "document" }
            val target = File(folder, "${System.currentTimeMillis()}-$safeName")
            source.inputStream().use { input -> target.outputStream().use { output -> input.copyTo(output) } }
            val mime = call.argument<String>("mimeType")?.takeIf { it.isNotBlank() }
                ?: android.webkit.MimeTypeMap.getSingleton().getMimeTypeFromExtension(source.extension.lowercase()).orEmpty()
            launchNativeViewer(target, source.name, mime, result)
        } catch (error: Exception) {
            result.error("file_open_failed", error.message ?: "Não foi possível abrir o ficheiro selecionado.", null)
        }
    }

    private fun copyUriToViewerCache(uri: Uri, name: String): File {
        val folder = File(cacheDir, "browseit-viewer").apply { mkdirs() }
        val safeName = name.replace(Regex("[^A-Za-z0-9._-]"), "_").takeLast(120).ifBlank { "media" }
        val target = File(folder, "${System.currentTimeMillis()}-$safeName")
        val input = contentResolver.openInputStream(uri) ?: throw IllegalStateException("O Android não conseguiu abrir este ficheiro.")
        input.use { stream -> target.outputStream().use { output -> stream.copyTo(output) } }
        return target
    }

    private fun launchNativeViewer(file: File, name: String, mime: String, result: MethodChannel.Result?) {
        val viewer = Intent(this, NativeFileViewerActivity::class.java).apply {
            putExtra(NativeFileViewerActivity.EXTRA_PATH, file.canonicalPath)
            putExtra(NativeFileViewerActivity.EXTRA_NAME, name)
            putExtra(NativeFileViewerActivity.EXTRA_MIME, mime)
        }
        startActivity(viewer)
        overridePendingTransition(R.anim.browser_slide_up, R.anim.browser_stay)
        result?.success(true)
    }

    private fun savePickedPath(call: MethodCall, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            result.error("media_save_unsupported", "Guardar na galeria exige Android 10 ou superior.", null)
            return
        }
        val rawPath = call.argument<String>("path")?.takeIf { it.isNotBlank() }
        if (rawPath == null) {
            result.error("invalid_file_path", "O caminho do ficheiro está vazio.", null)
            return
        }
        var inserted: Uri? = null
        try {
            val source = File(rawPath).canonicalFile
            if (!source.isFile) throw IllegalArgumentException("O ficheiro selecionado já não existe.")
            val name = call.argument<String>("name")?.takeIf { it.isNotBlank() } ?: source.name
            val mime = call.argument<String>("mimeType")?.takeIf { it.isNotBlank() }
                ?: android.webkit.MimeTypeMap.getSingleton().getMimeTypeFromExtension(source.extension.lowercase()).orEmpty()
            val isVideo = mime.startsWith("video/")
            if (!isVideo && !mime.startsWith("image/")) throw IllegalArgumentException("Seleciona uma imagem ou um vídeo.")
            val collection = if (isVideo) MediaStore.Video.Media.EXTERNAL_CONTENT_URI else MediaStore.Images.Media.EXTERNAL_CONTENT_URI
            val relativePath = if (isVideo) Environment.DIRECTORY_MOVIES + "/BrowseIt/Status Saver" else Environment.DIRECTORY_PICTURES + "/BrowseIt/Status Saver"
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                put(MediaStore.MediaColumns.MIME_TYPE, mime)
                put(MediaStore.MediaColumns.RELATIVE_PATH, relativePath)
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            inserted = contentResolver.insert(collection, values)
                ?: throw IllegalStateException("O Android não permitiu guardar este ficheiro.")
            source.inputStream().use { input ->
                contentResolver.openOutputStream(inserted!!, "w")?.use { output -> input.copyTo(output) }
                    ?: throw IllegalStateException("Não foi possível escrever o ficheiro na galeria.")
            }
            contentResolver.update(inserted!!, ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }, null, null)
            result.success(true)
        } catch (error: Exception) {
            inserted?.let { runCatching { contentResolver.delete(it, null, null) } }
            result.error("media_save_failed", error.message ?: "Não foi possível guardar este ficheiro.", null)
        }
    }

    private fun saveMediaItem(call: MethodCall, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            result.error("media_save_unsupported", "Guardar diretamente na galeria exige Android 10 ou superior.", null)
            return
        }
        val rawUri = call.argument<String>("uri")?.takeIf { it.isNotBlank() }
        if (rawUri == null) {
            result.error("invalid_media_uri", "O endereço do ficheiro está vazio.", null)
            return
        }
        var inserted: Uri? = null
        try {
            val sourceUri = Uri.parse(rawUri)
            val name = call.argument<String>("name")?.takeIf { it.isNotBlank() } ?: "BrowseIt-status"
            val mime = call.argument<String>("mimeType")?.takeIf { it.isNotBlank() }
                ?: contentResolver.getType(sourceUri).orEmpty().ifBlank { "application/octet-stream" }
            val (collection, relativePath) = when {
                mime.startsWith("video/") -> MediaStore.Video.Media.EXTERNAL_CONTENT_URI to (Environment.DIRECTORY_MOVIES + "/BrowseIt/Status Saver")
                else -> MediaStore.Images.Media.EXTERNAL_CONTENT_URI to (Environment.DIRECTORY_PICTURES + "/BrowseIt/Status Saver")
            }
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                put(MediaStore.MediaColumns.MIME_TYPE, mime)
                put(MediaStore.MediaColumns.RELATIVE_PATH, relativePath)
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            inserted = contentResolver.insert(collection, values)
                ?: throw IllegalStateException("O Android não permitiu guardar este ficheiro.")
            val input = contentResolver.openInputStream(sourceUri) ?: throw IllegalStateException("Não foi possível ler o ficheiro original.")
            input.use { source ->
                contentResolver.openOutputStream(inserted!!, "w")?.use { output -> source.copyTo(output) }
                    ?: throw IllegalStateException("Não foi possível guardar o ficheiro.")
            }
            contentResolver.update(inserted!!, ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }, null, null)
            result.success(true)
        } catch (error: Exception) {
            inserted?.let { runCatching { contentResolver.delete(it, null, null) } }
            result.error("media_save_failed", error.message ?: "Não foi possível guardar este ficheiro.", null)
        }
    }

    private fun openNativeFileViewer(call: MethodCall, result: MethodChannel.Result) {
        val rawPath = call.argument<String>("path")?.takeIf { it.isNotBlank() }
        if (rawPath == null) {
            result.error("invalid_file_path", "O caminho do ficheiro está vazio.", null)
            return
        }
        val file = runCatching { File(rawPath).canonicalFile }.getOrNull()
        val root = runCatching { File(applicationInfo.dataDir).canonicalFile }.getOrNull()
        if (file == null || root == null || !file.isFile ||
            !file.path.startsWith(root.path + File.separator)) {
            result.error("file_not_available", "O ficheiro não existe ou não pertence ao armazenamento privado da aplicação.", null)
            return
        }
        try {
            val viewer = Intent(this, NativeFileViewerActivity::class.java).apply {
                putExtra(NativeFileViewerActivity.EXTRA_PATH, file.path)
                putExtra(NativeFileViewerActivity.EXTRA_NAME, call.argument<String>("filename") ?: file.name)
                putExtra(NativeFileViewerActivity.EXTRA_MIME, call.argument<String>("mimeType") ?: "")
            }
            startActivity(viewer)
            overridePendingTransition(R.anim.browser_slide_up, R.anim.browser_stay)
            result.success(true)
        } catch (error: Exception) {
            result.error("file_viewer_failed", error.message ?: "Não foi possível abrir o visualizador.", null)
        }
    }

    private fun openGame(call: MethodCall, result: MethodChannel.Result) {
        val launchType = call.argument<String>("launchType")?.trim().orEmpty()
        val url = call.argument<String>("url")?.trim().orEmpty()
        val html = call.argument<String>("html").orEmpty()
        val baseUrl = call.argument<String>("baseUrl")?.trim().orEmpty()
        val title = call.argument<String>("title")?.trim().orEmpty().take(100)
        val orientation = call.argument<String>("orientation")?.trim().orEmpty().ifBlank { "auto" }
        if (launchType !in setOf("url", "source_url", "html")) {
            result.error("invalid_game", "O tipo de lançamento deste jogo não é válido.", null)
            return
        }
        if (launchType == "html") {
            if (html.isBlank() || html.toByteArray(Charsets.UTF_8).size > 24 * 1024 * 1024) {
                result.error("invalid_game_html", "O código HTML está vazio ou excede o limite de 24 MB.", null)
                return
            }
            if (baseUrl.isNotBlank()) {
                val parsedBase = runCatching { Uri.parse(baseUrl) }.getOrNull()
                if (parsedBase?.scheme != "https" || parsedBase.host.isNullOrBlank()) {
                    result.error("invalid_game_base_url", "A origem dos recursos deve ser HTTPS.", null)
                    return
                }
            }
        } else {
            val parsedUrl = runCatching { Uri.parse(url) }.getOrNull()
            if (parsedUrl?.scheme != "https" || parsedUrl.host.isNullOrBlank() || parsedUrl.userInfo != null) {
                result.error("invalid_game_url", "O jogo precisa de um link HTTPS válido.", null)
                return
            }
        }
        var htmlCacheFile: File? = null
        try {
            // Não transportar dezenas de MB num Intent extra: o Binder tem um
            // limite de transação baixo. O HTML fica temporariamente no cache
            // privado e a Activity nativa recebe apenas o caminho interno.
            if (launchType == "html") {
                htmlCacheFile = File.createTempFile("browseit-game-", ".html", cacheDir).apply {
                    writeText(html, Charsets.UTF_8)
                }
            }
            val gameIntent = Intent(this, GamesWebViewActivity::class.java).apply {
                putExtra(GamesWebViewActivity.EXTRA_LAUNCH_TYPE, launchType)
                putExtra(GamesWebViewActivity.EXTRA_URL, url)
                putExtra(GamesWebViewActivity.EXTRA_HTML_FILE, htmlCacheFile?.absolutePath)
                putExtra(GamesWebViewActivity.EXTRA_BASE_URL, baseUrl)
                putExtra(GamesWebViewActivity.EXTRA_TITLE, title.ifBlank { "Jogo" })
                putExtra(GamesWebViewActivity.EXTRA_ORIENTATION, orientation)
            }
            startActivity(gameIntent)
            overridePendingTransition(android.R.anim.fade_in, android.R.anim.fade_out)
            result.success(true)
        } catch (error: Exception) {
            htmlCacheFile?.delete()
            result.error("game_open_failed", error.message ?: "Não foi possível abrir o jogo.", null)
        }
    }

    private fun compressBrowserThumbnail(call: MethodCall, result: MethodChannel.Result) {
        try {
            val bytes = call.argument<ByteArray>("bytes")
            if (bytes == null || bytes.isEmpty()) {
                result.success(null)
                return
            }
            val maxWidth = (call.argument<Int>("maxWidth") ?: 320).coerceIn(96, 480)
            val maxHeight = (call.argument<Int>("maxHeight") ?: 180).coerceIn(64, 320)
            val quality = (call.argument<Int>("quality") ?: 42).coerceIn(25, 70)
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) {
                result.success(null)
                return
            }
            val scale = minOf(maxWidth.toFloat() / bounds.outWidth, maxHeight.toFloat() / bounds.outHeight, 1f)
            val width = (bounds.outWidth * scale).toInt().coerceAtLeast(1)
            val height = (bounds.outHeight * scale).toInt().coerceAtLeast(1)
            val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: run {
                result.success(null)
                return
            }
            val resized = if (decoded.width == width && decoded.height == height) decoded
                else Bitmap.createScaledBitmap(decoded, width, height, true)
            val output = ByteArrayOutputStream()
            resized.compress(Bitmap.CompressFormat.JPEG, quality, output)
            if (resized !== decoded) resized.recycle()
            decoded.recycle()
            result.success(output.toByteArray())
        } catch (error: Exception) {
            result.error("thumbnail_compression_failed", error.message ?: "Não foi possível comprimir a miniatura.", null)
        }
    }

    private fun exportOrbitSessions(result: MethodChannel.Result) {
        val sessions = getSharedPreferences(ORBIT_TAB_STATE_PREFS, Context.MODE_PRIVATE)
            .all
            .filter { (key, value) -> key.startsWith("tab_") && value is String && value.length <= MAX_ORBIT_STATE_CHARS }
            .mapValues { it.value as String }
        result.success(sessions)
    }

    private fun importOrbitSessions(call: MethodCall, result: MethodChannel.Result) {
        val raw = call.argument<Map<*, *>>("sessions")
        if (raw == null) {
            result.error("invalid_orbit_sessions", "O backup não contém sessões nativas válidas.", null)
            return
        }
        val editor = getSharedPreferences(ORBIT_TAB_STATE_PREFS, Context.MODE_PRIVATE).edit().clear()
        var accepted = 0
        raw.forEach { (key, value) ->
            if (key is String && key.matches(Regex("tab_[A-Za-z0-9_-]{1,100}")) &&
                value is String && value.length <= MAX_ORBIT_STATE_CHARS) {
                editor.putString(key, value)
                accepted++
            }
        }
        editor.apply()
        result.success(accepted)
    }

    /** Mostra um diálogo Android real, mantendo o conteúdo de texto em Views nativas. */
    private fun showNativeDialog(call: MethodCall, result: MethodChannel.Result) {
        val title = call.argument<String>("title")
        val message = call.argument<String>("message")
        val actions = call.argument<List<Map<String, Any?>>>("actions")
        if (title == null || message == null || actions.isNullOrEmpty()) {
            result.error("invalid_dialog", "Título, mensagem ou ações do diálogo são inválidos.", null)
            return
        }

        val secondaryMessage = call.argument<String>("secondaryMessage")
        val barrierDismissible = call.argument<Boolean>("barrierDismissible") ?: true
        val dark = isAppDarkTheme()
        val backgroundColor = when {
            !dark -> Color.WHITE
            isAppPureBlackTheme() -> Color.rgb(25, 25, 25)
            else -> Color.rgb(43, 45, 48)
        }
        val textColor = if (dark) Color.rgb(230, 230, 232) else Color.rgb(32, 33, 36)
        val mutedColor = if (dark) Color.rgb(178, 180, 184) else Color.rgb(95, 99, 104)
        val accentColor = if (dark) Color.rgb(138, 180, 248) else Color.rgb(26, 115, 232)
        val destructiveColor = Color.rgb(255, 69, 58)
        val themedContext = ContextThemeWrapper(
            this,
            if (dark) R.style.LooplyDialog_Dark else R.style.LooplyDialog_Light,
        )
        val dialogView = LayoutInflater.from(themedContext).inflate(R.layout.dialog_native, null, false)
        dialogView.findViewById<View>(R.id.dialog_handle).background = GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = dpToPx(2).toFloat()
            setColor(Color.argb(105, Color.red(mutedColor), Color.green(mutedColor), Color.blue(mutedColor)))
        }
        val titleView = dialogView.findViewById<TextView>(R.id.dialog_title)
        val messageView = dialogView.findViewById<TextView>(R.id.dialog_message)
        val secondaryView = dialogView.findViewById<TextView>(R.id.dialog_secondary_message)
        val actionsContainer = dialogView.findViewById<LinearLayout>(R.id.dialog_actions)

        titleView.text = title
        titleView.setTextColor(textColor)
        messageView.text = message
        messageView.setTextColor(mutedColor)
        if (!secondaryMessage.isNullOrBlank()) {
            // No diálogo de informação do site, a primeira linha é o nome/título
            // e a segunda é o endereço, com peso e contraste secundário.
            messageView.setTextColor(textColor)
            messageView.setTypeface(Typeface.DEFAULT, Typeface.BOLD)
            secondaryView.text = secondaryMessage
            secondaryView.setTextColor(mutedColor)
            secondaryView.visibility = View.VISIBLE
        } else {
            secondaryView.visibility = View.GONE
        }

        dialogView.background = GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            setCornerRadii(floatArrayOf(
                dpToPx(16).toFloat(), dpToPx(16).toFloat(),
                dpToPx(16).toFloat(), dpToPx(16).toFloat(),
                0f, 0f, 0f, 0f,
            ))
            setColor(backgroundColor)
        }

        // Diálogo nativo no mesmo formato paper-sheet dos modals Flutter:
        // superfície opaca, largura total e ancoragem inferior.
        val dialog = Dialog(themedContext).apply {
            setContentView(dialogView)
            setCancelable(barrierDismissible)
            setCanceledOnTouchOutside(barrierDismissible)
        }

        var completed = false
        fun finish(value: Any?) {
            if (completed) return
            completed = true
            result.success(value)
        }

        actions.forEach { action ->
            val label = action["label"]?.toString().orEmpty()
            val value = action["value"]
            val isPrimary = action["isPrimary"] as? Boolean ?: false
            val isDestructive = action["isDestructive"] as? Boolean ?: false
            val button = Button(themedContext).apply {
                text = label
                isAllCaps = false
                textSize = 14f
                minWidth = 0
                minimumWidth = dpToPx(52)
                minHeight = 0
                minimumHeight = dpToPx(44)
                setPadding(dpToPx(12), dpToPx(8), dpToPx(12), dpToPx(8))
                when {
                    isPrimary -> {
                        background = GradientDrawable().apply {
                            shape = GradientDrawable.RECTANGLE
                            cornerRadius = dpToPx(22).toFloat()
                            setColor(accentColor)
                        }
                        setTextColor(Color.WHITE)
                    }
                    else -> {
                        background = GradientDrawable().apply {
                            shape = GradientDrawable.RECTANGLE
                            cornerRadius = dpToPx(22).toFloat()
                            setColor(Color.TRANSPARENT)
                        }
                        setTextColor(if (isDestructive) destructiveColor else accentColor)
                    }
                }
                setOnClickListener {
                    finish(value)
                    dialog.dismiss()
                }
            }
            actionsContainer.addView(button, LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply {
                marginStart = dpToPx(6)
            })
        }

        dialog.setOnDismissListener {
            finish(null)
            window.decorView.post { applyWindowTheme(readSavedThemeMode(), readSavedPureBlack()) }
        }
        dialog.setOnCancelListener { finish(null) }
        try {
            dialog.window?.setWindowAnimations(R.style.LooplyPaperSheetWindowAnimation)
            dialog.show()
            dialog.window?.setBackgroundDrawable(ColorDrawable(Color.TRANSPARENT))
            dialog.window?.let { dialogWindow ->
                val dimmedBar = if (dark) Color.rgb(18, 19, 21) else Color.rgb(205, 207, 211)
                dialogWindow.statusBarColor = dimmedBar
                dialogWindow.navigationBarColor = backgroundColor
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    dialogWindow.insetsController?.setSystemBarsAppearance(
                        if (dark) 0 else android.view.WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS or android.view.WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS,
                        android.view.WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS or android.view.WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS,
                    )
                } else {
                    @Suppress("DEPRECATION")
                    dialogWindow.decorView.systemUiVisibility = if (dark) 0 else
                        View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR or View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR
                }
            }
            dialog.window?.addFlags(android.view.WindowManager.LayoutParams.FLAG_DIM_BEHIND)
            dialog.window?.let { dialogWindow ->
                val attributes = dialogWindow.attributes
                attributes.dimAmount = .34f
                dialogWindow.attributes = attributes
            }
            dialog.window?.setGravity(Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL)
            dialog.window?.setLayout(minOf(dpToPx(560), resources.displayMetrics.widthPixels), ViewGroup.LayoutParams.WRAP_CONTENT)
            dialog.window?.setSoftInputMode(android.view.WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
        } catch (error: RuntimeException) {
            finish(null)
        }
    }

    private fun dpToPx(value: Int): Int =
        (value * resources.displayMetrics.density).roundToInt()

    private fun shareText(call: MethodCall, result: MethodChannel.Result) {
        val text = call.argument<String>("text")?.trim().orEmpty()
        if (text.isEmpty()) {
            result.error("empty_share_text", "Não existe conteúdo para partilhar.", null)
            return
        }
        val subject = call.argument<String>("subject")?.trim().takeUnless { it.isNullOrEmpty() }
            ?: text
        try {
            val sendIntent = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_TEXT, text)
                putExtra(Intent.EXTRA_SUBJECT, subject)
            }
            startActivity(Intent.createChooser(sendIntent, "Partilhar"))
            result.success(true)
        } catch (error: Exception) {
            result.error("share_failed", error.message ?: "Não foi possível partilhar.", null)
        }
    }

    private fun showNativePopup(call: MethodCall, result: MethodChannel.Result) {
        val items = call.argument<List<Map<String, Any?>>>("items")
        val anchor = call.argument<Map<String, Any>>("anchor")
        if (items.isNullOrEmpty() || anchor == null) {
            result.error("invalid_popup", "Os itens ou a âncora do menu são inválidos.", null)
            return
        }

        val content = findViewById<ViewGroup>(android.R.id.content)
        val flutterView = findFlutterView(content) ?: content
        val flutterLocation = IntArray(2)
        flutterView.getLocationOnScreen(flutterLocation)

        val density = resources.displayMetrics.density
        fun dp(value: Number): Int = (value.toDouble() * density).roundToInt()
        val anchorLeft = flutterLocation[0] + dp(anchor["left"] as? Number ?: 0)
        val anchorTop = flutterLocation[1] + dp(anchor["top"] as? Number ?: 0)
        val anchorRight = flutterLocation[0] + dp(anchor["right"] as? Number ?: 0)
        val anchorBottom = flutterLocation[1] + dp(anchor["bottom"] as? Number ?: 0)
        val anchorWidth = (anchorRight - anchorLeft).coerceAtLeast(dp(24))
        val anchorHeight = (anchorBottom - anchorTop).coerceAtLeast(dp(24))
        val contentLocation = IntArray(2)
        content.getLocationOnScreen(contentLocation)

        val dark = isAppDarkTheme()
        val themeRes = when {
            !dark -> R.style.LooplyPopupMenu_Light
            isAppPureBlackTheme() -> R.style.LooplyPopupMenu_Amoled
            else -> R.style.LooplyPopupMenu_Dark
        }
        val themedContext = ContextThemeWrapper(this, themeRes)

        // Âncora invisível posicionada exatamente sobre o botão que originou o
        // pedido, para que o PopupMenu nativo abra encostado ao mesmo sítio
        // onde o LooplyPopupMenuButton do Flutter estava.
        val anchorView = View(themedContext)
        val anchorParams = FrameLayoutParamsAt(
            anchorLeft - contentLocation[0],
            anchorTop - contentLocation[1],
            anchorWidth,
            anchorHeight,
        )
        content.addView(anchorView, anchorParams)

        val popupMenu = PopupMenu(themedContext, anchorView, Gravity.END)
        val menu = popupMenu.menu

        var completed = false
        fun finish(value: Any?) {
            if (completed) return
            completed = true
            content.removeView(anchorView)
            result.success(value)
        }

        items.forEachIndexed { index, item ->
            val menuItem = menu.add(0, index + 100, index + 1, item["label"]?.toString().orEmpty())
            val iconBytes = item["icon"] as? ByteArray
            if (iconBytes != null) {
                val bitmap = android.graphics.BitmapFactory.decodeByteArray(iconBytes, 0, iconBytes.size)
                if (bitmap != null) {
                    val drawable = android.graphics.drawable.BitmapDrawable(resources, bitmap)
                    menuItem.icon = drawable
                }
            }
        }
        // Os ícones dos itens de texto só aparecem no overflow menu quando
        // forçados via reflection em versões antigas de appcompat; em vez de
        // depender disso, o MenuBuilder expõe diretamente esta flag pública.
        try {
            (menu as? MenuBuilder)?.setOptionalIconsVisible(true)
        } catch (_: Exception) {
            // Caso a versão de appcompat não exponha o método, os itens
            // continuam a funcionar, apenas sem ícone à esquerda do texto.
        }

        popupMenu.setOnMenuItemClickListener { clicked ->
            if (clicked.itemId >= 100) {
                val index = clicked.itemId - 100
                val chosen = items.getOrNull(index)
                finish(chosen?.get("value"))
                true
            } else {
                false
            }
        }
        popupMenu.setOnDismissListener {
            finish(null)
        }

        try {
            popupMenu.show()
        } catch (error: RuntimeException) {
            finish(null)
        }
    }

    private var nativeDrawerWindow: PopupWindow? = null

    /** Drawer nativo exclusivo do browser, sem formas/cantos do Material. */
    private fun showNativeDrawer(call: MethodCall, result: MethodChannel.Result) {
        nativeDrawerWindow?.dismiss()
        val items = call.argument<List<Map<String, Any?>>>("items").orEmpty()
        val dark = isAppDarkTheme()
        val background = if (dark) Color.rgb(23, 24, 26) else Color.WHITE
        val textColor = if (dark) Color.rgb(230, 230, 232) else Color.rgb(32, 33, 36)
        val dividerColor = if (dark) Color.rgb(45, 47, 51) else Color.rgb(228, 229, 231)
        val density = resources.displayMetrics.density
        fun dp(value: Int): Int = (value * density).roundToInt()
        val root = findViewById<ViewGroup>(android.R.id.content)
        val screenHeight = root.height
        val drawerWidth = (resources.displayMetrics.widthPixels * 0.82f).roundToInt().coerceAtMost(dp(320))
        val container = android.widget.LinearLayout(this).apply {
            orientation = android.widget.LinearLayout.VERTICAL
            setBackgroundColor(background)
            setPadding(0, dp(24), 0, dp(24))
        }
        var resolved = false
        fun resolveOnce(value: Any?) {
            if (resolved) return
            resolved = true
            result.success(value)
        }
        items.forEachIndexed { index, item ->
            val label = item["label"]?.toString().orEmpty()
            val value = item["value"]?.toString().orEmpty()
            val row = android.widget.LinearLayout(this).apply {
                orientation = android.widget.LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                isClickable = true
                isFocusable = true
                setPadding(dp(20), dp(14), dp(20), dp(14))
                val outValue = android.util.TypedValue()
                theme.resolveAttribute(android.R.attr.selectableItemBackground, outValue, true)
                setBackgroundResource(outValue.resourceId)
            }
            val labelView = TextView(this).apply {
                text = label
                setTextColor(textColor)
                textSize = 15f
                typeface = Typeface.DEFAULT
            }
            row.addView(labelView)
            row.setOnClickListener {
                resolveOnce(value)
                nativeDrawerWindow?.dismiss()
            }
            container.addView(row)
            if (index != items.lastIndex) container.addView(View(this).apply {
                setBackgroundColor(dividerColor)
                layoutParams = android.widget.LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(1))
            })
        }
        val popup = PopupWindow(container, drawerWidth,
            if (screenHeight > 0) screenHeight else ViewGroup.LayoutParams.MATCH_PARENT, true).apply {
            setBackgroundDrawable(ColorDrawable(background))
            elevation = 0f
            isOutsideTouchable = true
            animationStyle = 0
        }
        nativeDrawerWindow = popup
        popup.setOnDismissListener {
            nativeDrawerWindow = null
            resolveOnce(null)
        }
        popup.showAtLocation(root, Gravity.START or Gravity.TOP, 0, 0)
    }

    private fun FrameLayoutParamsAt(x: Int, y: Int, width: Int, height: Int): ViewGroup.LayoutParams {
        return if (android.R.id.content != 0) {
            android.widget.FrameLayout.LayoutParams(width, height).apply {
                leftMargin = x
                topMargin = y
                gravity = Gravity.TOP or Gravity.START
            }
        } else {
            ViewGroup.LayoutParams(width, height)
        }
    }

    private fun isAppDarkTheme(): Boolean {
        val mode = readSavedThemeMode()
        return when (mode) {
            "dark" -> true
            "light" -> false
            else -> (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
                Configuration.UI_MODE_NIGHT_YES
        }
    }

    private fun isAppPureBlackTheme(): Boolean {
        return getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getBoolean("flutter.looply_theme_pure_dark", false)
    }

    private fun findFlutterView(view: View): FlutterView? {
        if (view is FlutterView) return view
        if (view is ViewGroup) {
            for (index in 0 until view.childCount) {
                findFlutterView(view.getChildAt(index))?.let { return it }
            }
        }
        return null
    }
}