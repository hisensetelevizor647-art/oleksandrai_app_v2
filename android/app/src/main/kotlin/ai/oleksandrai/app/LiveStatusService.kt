package ai.oleksandrai.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.support.v4.media.session.MediaSessionCompat
import android.support.v4.media.session.PlaybackStateCompat
import androidx.core.app.NotificationCompat
import androidx.media.app.NotificationCompat as MediaNotificationCompat

class LiveStatusService : Service() {
  companion object {
    const val ACTION_UPDATE = "ai.oleksandrai.app.live_status.UPDATE"
    const val ACTION_CLEAR = "ai.oleksandrai.app.live_status.CLEAR"

    const val EXTRA_SOURCE = "source"
    const val EXTRA_MODE = "mode"
    const val EXTRA_TITLE = "title"
    const val EXTRA_SUBTITLE = "subtitle"
    const val EXTRA_SHOW_CHRONOMETER = "show_chronometer"

    const val MODE_VOICE_RECORDING = "voice_recording"
    const val MODE_AI_SPEAKING = "ai_speaking"
    const val MODE_BROWSER_AUDIO = "browser_audio"

    private const val CHANNEL_ID = "oleksandrai_live_status"
    private const val CHANNEL_NAME = "OleksandrAi Live"
    private const val NOTIFICATION_ID = 4088
  }

  private var mediaSession: MediaSessionCompat? = null
  private var activeSource: String? = null

  override fun onBind(intent: Intent?): IBinder? = null

  override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
    when (intent?.action) {
      ACTION_CLEAR -> {
        val source = intent.getStringExtra(EXTRA_SOURCE)
        handleClear(source)
      }

      ACTION_UPDATE -> {
        handleUpdate(intent)
      }

      else -> {
        stopAndRelease()
      }
    }
    return START_NOT_STICKY
  }

  override fun onDestroy() {
    releaseMediaSession()
    super.onDestroy()
  }

  private fun handleUpdate(intent: Intent) {
    val source = intent.getStringExtra(EXTRA_SOURCE)?.trim().orEmpty().ifEmpty { "app" }
    val mode = intent.getStringExtra(EXTRA_MODE)?.trim().orEmpty().ifEmpty { MODE_AI_SPEAKING }
    val title = intent.getStringExtra(EXTRA_TITLE)?.trim().orEmpty().ifEmpty { "OleksandrAi" }
    val subtitleFromIntent = intent.getStringExtra(EXTRA_SUBTITLE)?.trim().orEmpty()
    val subtitle = if (subtitleFromIntent.isNotEmpty()) {
      subtitleFromIntent
    } else {
      defaultSubtitle(mode)
    }
    val showChronometer = intent.getBooleanExtra(
      EXTRA_SHOW_CHRONOMETER,
      mode == MODE_VOICE_RECORDING,
    )

    createChannelIfNeeded()
    val notification = buildNotification(
      mode = mode,
      title = title,
      subtitle = subtitle,
      showChronometer = showChronometer,
    )

    activeSource = source
    startAsForeground(mode, notification)
  }

  private fun handleClear(source: String?) {
    val normalizedSource = source?.trim().orEmpty()
    if (normalizedSource.isNotEmpty() && activeSource != normalizedSource) {
      return
    }
    stopAndRelease()
  }

  private fun startAsForeground(mode: String, notification: Notification) {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
      val type = if (mode == MODE_VOICE_RECORDING) {
        ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
      } else {
        ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
      }
      startForeground(NOTIFICATION_ID, notification, type)
      return
    }
    startForeground(NOTIFICATION_ID, notification)
  }

  private fun buildNotification(
    mode: String,
    title: String,
    subtitle: String,
    showChronometer: Boolean,
  ): Notification {
    val openIntent = packageManager.getLaunchIntentForPackage(packageName)?.apply {
      addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
    }
    val openPendingIntent = PendingIntent.getActivity(
      this,
      1017,
      openIntent,
      PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    val builder = NotificationCompat.Builder(this, CHANNEL_ID)
      .setSmallIcon(R.mipmap.ic_launcher)
      .setContentTitle(title)
      .setContentText(subtitle)
      .setContentIntent(openPendingIntent)
      .setOngoing(true)
      .setOnlyAlertOnce(true)
      .setSilent(true)
      .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
      .setCategory(
        if (mode == MODE_VOICE_RECORDING) {
          NotificationCompat.CATEGORY_SERVICE
        } else {
          NotificationCompat.CATEGORY_TRANSPORT
        },
      )
      .setPriority(NotificationCompat.PRIORITY_LOW)

    if (showChronometer) {
      builder
        .setWhen(System.currentTimeMillis())
        .setUsesChronometer(true)
    }

    if (mode == MODE_VOICE_RECORDING) {
      releaseMediaSession()
      return builder.build()
    }

    val session = ensureMediaSession()
    val state = PlaybackStateCompat.Builder()
      .setActions(
        PlaybackStateCompat.ACTION_PLAY_PAUSE or
          PlaybackStateCompat.ACTION_STOP or
          PlaybackStateCompat.ACTION_PLAY or
          PlaybackStateCompat.ACTION_PAUSE,
      )
      .setState(
        PlaybackStateCompat.STATE_PLAYING,
        PlaybackStateCompat.PLAYBACK_POSITION_UNKNOWN,
        1.0f,
      )
      .build()
    session.setPlaybackState(state)
    session.isActive = true

    builder.setStyle(
      MediaNotificationCompat.MediaStyle().setMediaSession(session.sessionToken),
    )

    return builder.build()
  }

  private fun defaultSubtitle(mode: String): String {
    return when (mode) {
      MODE_VOICE_RECORDING -> "Listening to your prompt"
      MODE_BROWSER_AUDIO -> "Browser audio is playing"
      MODE_AI_SPEAKING -> "AI voice output in progress"
      else -> "Live status active"
    }
  }

  private fun createChannelIfNeeded() {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
      return
    }
    val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
    val channel = NotificationChannel(
      CHANNEL_ID,
      CHANNEL_NAME,
      NotificationManager.IMPORTANCE_LOW,
    ).apply {
      setShowBadge(false)
      description = "Voice recording and audio playback live activity"
      lockscreenVisibility = Notification.VISIBILITY_PUBLIC
    }
    manager.createNotificationChannel(channel)
  }

  private fun ensureMediaSession(): MediaSessionCompat {
    val existing = mediaSession
    if (existing != null) {
      return existing
    }
    val created = MediaSessionCompat(this, "OleksandrAiLiveSession")
    mediaSession = created
    return created
  }

  private fun releaseMediaSession() {
    mediaSession?.isActive = false
    mediaSession?.release()
    mediaSession = null
  }

  private fun stopAndRelease() {
    activeSource = null
    releaseMediaSession()
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
      stopForeground(STOP_FOREGROUND_REMOVE)
    } else {
      @Suppress("DEPRECATION")
      stopForeground(true)
    }
    stopSelf()
  }
}
