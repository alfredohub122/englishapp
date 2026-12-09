package com.looply.browser.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaMetadata
import android.media.MediaPlayer
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.net.Uri
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.os.Handler
import android.os.Looper
import org.json.JSONArray
import org.json.JSONObject

/** Serviço de reprodução independente da Activity Flutter. Mantém os controlos
 * do Android MediaSession ativos em segundo plano e guarda o ponto de retoma. */
class MediaPlaybackService : Service() {
    companion object {
        const val ACTION_STATE = "com.looply.browser.app.MEDIA_STATE"
        const val ACTION_PLAY = "com.looply.browser.app.MEDIA_PLAY"
        const val ACTION_RESTORE = "com.looply.browser.app.MEDIA_RESTORE"
        const val ACTION_PAUSE = "com.looply.browser.app.MEDIA_PAUSE"
        const val ACTION_RESUME = "com.looply.browser.app.MEDIA_RESUME"
        const val ACTION_PREVIOUS = "com.looply.browser.app.MEDIA_PREVIOUS"
        const val ACTION_NEXT = "com.looply.browser.app.MEDIA_NEXT"
        const val ACTION_STOP = "com.looply.browser.app.MEDIA_STOP"
        const val ACTION_SEEK = "com.looply.browser.app.MEDIA_SEEK"
        private const val CHANNEL_ID = "browseit_media_playback"
        private const val NOTIFICATION_ID = 4101
        private const val PREFS = "browseit_media_playback_v1"

        fun command(context: android.content.Context, action: String, extras: Intent.() -> Unit = {}) {
            val savedUri = context.getSharedPreferences(PREFS, android.content.Context.MODE_PRIVATE)
                .getString("uri", "").orEmpty()
            val serviceRunning = activeService != null
            if (action == ACTION_RESTORE && activeService?.player != null) return
            val needsForeground = action == ACTION_PLAY ||
                (action == ACTION_RESTORE && savedUri.isNotBlank()) ||
                (action == ACTION_RESUME && !serviceRunning && savedUri.isNotBlank())
            if (action == ACTION_RESTORE && savedUri.isBlank()) return
            if (action == ACTION_RESUME && !serviceRunning && savedUri.isBlank()) return
            if (action in setOf(ACTION_PAUSE, ACTION_PREVIOUS, ACTION_NEXT, ACTION_SEEK, ACTION_STOP) && !serviceRunning) return

            val intent = Intent(context, MediaPlaybackService::class.java).setAction(action).apply(extras)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && needsForeground) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun restoreIfNeeded(context: android.content.Context) {
            val prefs = context.getSharedPreferences(PREFS, android.content.Context.MODE_PRIVATE)
            val savedUri = prefs.getString("uri", "").orEmpty()
            if (activeService == null && savedUri.isNotBlank()) {
                command(context, ACTION_RESTORE)
            }
        }

        fun state(context: android.content.Context): Map<String, Any> {
            val prefs = context.getSharedPreferences(PREFS, android.content.Context.MODE_PRIVATE)
            return hashMapOf(
                "duration" to (activeService?.durationMs ?: prefs.getInt("duration", 0)),
                "position" to (runCatching { activeService?.player?.currentPosition ?: prefs.getInt("position", 0) }.getOrDefault(prefs.getInt("position", 0))),
                "isPlaying" to (runCatching { activeService?.player?.isPlaying == true }.getOrDefault(false)),
                "trackId" to prefs.getString("trackId", "").orEmpty(),
                "uri" to prefs.getString("uri", "").orEmpty(),
                "title" to prefs.getString("title", "").orEmpty(),
                "artist" to prefs.getString("artist", "").orEmpty(),
                "album" to prefs.getString("album", "").orEmpty(),
            )
        }

        @Volatile private var isServicePlaying = false
        @Volatile private var activeService: MediaPlaybackService? = null
    }

    private data class Track(
        val id: String,
        val uri: String,
        val title: String,
        val artist: String,
        val album: String,
    )

    private var player: MediaPlayer? = null
    private var session: MediaSession? = null
    private var queue: List<Track> = emptyList()
    private var queueIndex = 0
    private var current: Track? = null
    private var savedPosition = 0
    private var durationMs = 0
    private var prepared = false
    private var shouldAutoplayWhenReady = false
    private val prefs by lazy { getSharedPreferences(PREFS, android.content.Context.MODE_PRIVATE) }
    private val progressHandler = Handler(Looper.getMainLooper())
    private val progressSaver = object : Runnable {
        override fun run() {
            if (player?.isPlaying == true) {
                savePosition()
                persistState(true)
                progressHandler.postDelayed(this, 1000L)
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        activeService = this
        createNotificationChannel()
        session = MediaSession(this, "BrowseItMediaSession").apply {
            setFlags(MediaSession.FLAG_HANDLES_MEDIA_BUTTONS or MediaSession.FLAG_HANDLES_TRANSPORT_CONTROLS)
            setCallback(object : MediaSession.Callback() {
                override fun onPlay() = resumePlayback()
                override fun onPause() = pausePlayback()
                override fun onSkipToNext() = skip(1)
                override fun onSkipToPrevious() = skip(-1)
                override fun onSeekTo(pos: Long) = seek(pos.toInt())
                override fun onStop() = stopPlayback()
            })
            isActive = true
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val requestedAction = intent?.action
        if (player == null && requestedAction in setOf(ACTION_PAUSE, ACTION_RESUME, ACTION_PREVIOUS, ACTION_NEXT, ACTION_SEEK) &&
            prefs.getString("uri", "").orEmpty().isNotBlank()) {
            restorePausedTrack()
        }
        when (requestedAction) {
            ACTION_PLAY -> {
                queue = parseQueue(intent.getStringExtra("queue"))
                val track = Track(
                    id = intent.getStringExtra("trackId").orEmpty(),
                    uri = intent.getStringExtra("uri").orEmpty(),
                    title = intent.getStringExtra("title").orEmpty().ifBlank { "A reproduzir" },
                    artist = intent.getStringExtra("artist").orEmpty(),
                    album = intent.getStringExtra("album").orEmpty(),
                )
                queueIndex = queue.indexOfFirst { it.id == track.id }.takeIf { it >= 0 } ?: 0
                if (queue.isEmpty()) queue = listOf(track) else if (queue.none { it.id == track.id }) queue = listOf(track) + queue
                val resumePosition = if (prefs.getString("trackId", "") == track.id && prefs.getString("uri", "") == track.uri) {
                    prefs.getInt("position", 0)
                } else 0
                playTrack(track, resumePosition, true)
            }
            ACTION_RESTORE -> restorePausedTrack()
            ACTION_PAUSE -> pausePlayback()
            ACTION_RESUME -> resumePlayback()
            ACTION_PREVIOUS -> skip(-1)
            ACTION_NEXT -> skip(1)
            ACTION_SEEK -> seek(intent.getIntExtra("position", 0))
            ACTION_STOP -> stopPlayback()
            else -> if (player == null && prefs.getString("uri", "").orEmpty().isNotBlank()) restorePausedTrack()
        }
        return START_NOT_STICKY
    }

    private fun parseQueue(raw: String?): List<Track> {
        if (raw.isNullOrBlank()) return emptyList()
        return try {
            val array = JSONArray(raw)
            buildList {
                for (i in 0 until array.length()) {
                    val item = array.optJSONObject(i) ?: continue
                    val uri = item.optString("uri")
                    if (uri.isBlank()) continue
                    add(Track(item.optString("id"), uri, item.optString("title"), item.optString("artist"), item.optString("album")))
                }
            }
        } catch (_: Exception) { emptyList() }
    }

    private fun restorePausedTrack(autoplay: Boolean = false) {
        val uri = prefs.getString("uri", "").orEmpty()
        if (uri.isBlank()) return
        val track = Track(
            prefs.getString("trackId", "").orEmpty(), uri,
            prefs.getString("title", "A reproduzir").orEmpty(),
            prefs.getString("artist", "").orEmpty(),
            prefs.getString("album", "").orEmpty(),
        )
        queue = parseQueue(prefs.getString("queue", null)).ifEmpty { listOf(track) }
        queueIndex = queue.indexOfFirst { it.id == track.id }.coerceAtLeast(0)
        playTrack(track, prefs.getInt("position", 0), autoplay)
    }

    private fun playTrack(track: Track, resumeAt: Int, autoplay: Boolean) {
        releasePlayer()
        current = track
        savedPosition = resumeAt.coerceAtLeast(0)
        durationMs = 0
        prepared = false
        shouldAutoplayWhenReady = autoplay
        persistState(isPlaying = false)
        startForeground(NOTIFICATION_ID, buildNotification(false))
        val mediaPlayer = MediaPlayer()
        player = mediaPlayer
        try {
            mediaPlayer.setAudioAttributes(AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                .build())
            mediaPlayer.setWakeMode(applicationContext, PowerManager.PARTIAL_WAKE_LOCK)
            session?.isActive = true
            mediaPlayer.setDataSource(this, Uri.parse(track.uri))
            mediaPlayer.setOnPreparedListener { ready ->
                prepared = true
                durationMs = ready.duration
                if (savedPosition > 0) ready.seekTo(savedPosition.coerceIn(0, maxOf(0, ready.duration - 1000)))
                if (shouldAutoplayWhenReady) {
                    ready.start()
                    startProgressSaver()
                }
                updatePlaybackState()
                updateNotification()
                persistState(isPlaying = ready.isPlaying)
                broadcastState()
            }
            mediaPlayer.setOnCompletionListener {
                if (queueIndex < queue.lastIndex) skip(1) else {
                    savedPosition = 0
                    persistState(false)
                    updatePlaybackState()
                    updateNotification()
                    broadcastState()
                }
            }
            mediaPlayer.setOnErrorListener { _, _, _ ->
                savePosition()
                pausePlayback()
                true
            }
            mediaPlayer.prepareAsync()
            updateMetadata()
        } catch (_: Exception) {
            savePosition()
            stopPlayback()
        }
    }

    private fun pausePlayback() {
        shouldAutoplayWhenReady = false
        try { if (player?.isPlaying == true) player?.pause() } catch (_: Exception) {}
        stopProgressSaver()
        savePosition()
        persistState(false)
        updatePlaybackState()
        updateNotification()
        broadcastState()
    }

    private fun resumePlayback() {
        try {
            val active = player
            if (active == null) {
                restorePausedTrack(autoplay = true)
                return
            }
            if (!prepared) {
                shouldAutoplayWhenReady = true
                return
            }
            if (!active.isPlaying) active.start()
            startProgressSaver()
        } catch (_: Exception) { }
        persistState(player?.isPlaying == true)
        updatePlaybackState()
        updateNotification()
        broadcastState()
    }

    private fun seek(position: Int) {
        val p = position.coerceAtLeast(0)
        try { if (prepared) player?.seekTo(p) else savedPosition = p } catch (_: Exception) {}
        savePosition()
        persistState(player?.isPlaying == true)
        updatePlaybackState()
        broadcastState()
    }

    private fun skip(direction: Int) {
        if (queue.isEmpty()) return
        val nextIndex = (queueIndex + direction).coerceIn(0, queue.lastIndex)
        if (nextIndex == queueIndex) {
            if (direction < 0) seek(0)
            return
        }
        queueIndex = nextIndex
        playTrack(queue[queueIndex], 0, true)
    }

    private fun stopPlayback() {
        shouldAutoplayWhenReady = false
        stopProgressSaver()
        savePosition()
        releasePlayer()
        isServicePlaying = false
        persistState(false)
        session?.isActive = false
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
        broadcastState()
    }

    private fun startProgressSaver() {
        progressHandler.removeCallbacks(progressSaver)
        progressHandler.postDelayed(progressSaver, 1000L)
    }

    private fun stopProgressSaver() {
        progressHandler.removeCallbacks(progressSaver)
    }

    private fun savePosition() {
        savedPosition = try { player?.currentPosition ?: savedPosition } catch (_: Exception) { savedPosition }
        prefs.edit().putInt("position", savedPosition).putInt("duration", durationMs).apply()
    }

    private fun persistState(isPlaying: Boolean) {
        isServicePlaying = isPlaying
        val track = current
        prefs.edit()
            .putString("trackId", track?.id.orEmpty())
            .putString("uri", track?.uri.orEmpty())
            .putString("title", track?.title.orEmpty())
            .putString("artist", track?.artist.orEmpty())
            .putString("album", track?.album.orEmpty())
            .putInt("position", savedPosition)
            .putInt("duration", durationMs)
            .putBoolean("isPlaying", isPlaying)
            .putString("queue", JSONArray().apply {
                queue.forEach { item -> put(JSONObject().apply {
                    put("id", item.id); put("uri", item.uri); put("title", item.title); put("artist", item.artist); put("album", item.album)
                }) }
            }.toString())
            .apply()
    }

    private fun releasePlayer() {
        stopProgressSaver()
        val old = player
        player = null
        prepared = false
        try { old?.stop() } catch (_: Exception) {}
        try { old?.release() } catch (_: Exception) {}
    }

    private fun updateMetadata() {
        val track = current ?: return
        session?.setMetadata(MediaMetadata.Builder()
            .putString(MediaMetadata.METADATA_KEY_TITLE, track.title)
            .putString(MediaMetadata.METADATA_KEY_ARTIST, track.artist)
            .putString(MediaMetadata.METADATA_KEY_ALBUM, track.album)
            .putLong(MediaMetadata.METADATA_KEY_DURATION, durationMs.toLong())
            .build())
    }

    private fun updatePlaybackState() {
        val playing = try { player?.isPlaying == true } catch (_: Exception) { false }
        val position = try { player?.currentPosition ?: savedPosition } catch (_: Exception) { savedPosition }
        val actions = PlaybackState.ACTION_PLAY or PlaybackState.ACTION_PAUSE or PlaybackState.ACTION_PLAY_PAUSE or
            PlaybackState.ACTION_SKIP_TO_NEXT or PlaybackState.ACTION_SKIP_TO_PREVIOUS or PlaybackState.ACTION_SEEK_TO or PlaybackState.ACTION_STOP
        session?.setPlaybackState(PlaybackState.Builder()
            .setActions(actions)
            .setState(if (playing) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED, position.toLong(), if (playing) 1f else 0f)
            .build())
        isServicePlaying = playing
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(NotificationChannel(CHANNEL_ID, "Reprodução de música", NotificationManager.IMPORTANCE_LOW).apply {
                description = "Controlos do leitor de música do BrowseIt"
                setShowBadge(false)
            })
        }
    }

    private fun actionPendingIntent(action: String, code: Int): PendingIntent {
        val intent = Intent(this, MediaPlaybackService::class.java).setAction(action)
        return PendingIntent.getService(this, code, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    private fun buildNotification(playing: Boolean): Notification {
        val track = current
        val openApp = PendingIntent.getActivity(this, 100, Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val builder = Notification.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setContentTitle(track?.title ?: "BrowseIt Music")
            .setContentText(track?.artist?.ifBlank { "A reproduzir música" } ?: "Leitor de música")
            .setContentIntent(openApp)
            .setOnlyAlertOnce(true)
            .setOngoing(playing)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .addAction(Notification.Action.Builder(android.R.drawable.ic_media_previous, "Anterior", actionPendingIntent(ACTION_PREVIOUS, 101)).build())
            .addAction(Notification.Action.Builder(
                if (playing) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play,
                if (playing) "Pausar" else "Reproduzir",
                actionPendingIntent(if (playing) ACTION_PAUSE else ACTION_RESUME, 102),
            ).build())
            .addAction(Notification.Action.Builder(android.R.drawable.ic_media_next, "Seguinte", actionPendingIntent(ACTION_NEXT, 103)).build())
            .setStyle(Notification.MediaStyle()
                .setMediaSession(session?.sessionToken)
                .setShowActionsInCompactView(0, 1, 2))
        return builder.build()
    }

    private fun updateNotification() {
        val playing = try { player?.isPlaying == true } catch (_: Exception) { false }
        updateMetadata()
        val manager = getSystemService(NotificationManager::class.java)
        manager.notify(NOTIFICATION_ID, buildNotification(playing))
    }

    private fun broadcastState() {
        val position = try { player?.currentPosition ?: savedPosition } catch (_: Exception) { savedPosition }
        val isPlaying = try { player?.isPlaying == true } catch (_: Exception) { false }
        val track = current
        sendBroadcast(Intent(ACTION_STATE).setPackage(packageName)
            .putExtra("position", position)
            .putExtra("isPlaying", isPlaying)
            .putExtra("trackId", track?.id.orEmpty())
            .putExtra("title", track?.title.orEmpty())
            .putExtra("artist", track?.artist.orEmpty()))
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        // Ao dispensar a tarefa no ecrã de recentes, guardar o ponto e parar o áudio.
        pausePlayback()
        releasePlayer()
        isServicePlaying = false
        persistState(false)
        session?.isActive = false
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        savePosition()
        persistState(false)
        releasePlayer()
        session?.release()
        session = null
        isServicePlaying = false
        if (activeService === this) activeService = null
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
