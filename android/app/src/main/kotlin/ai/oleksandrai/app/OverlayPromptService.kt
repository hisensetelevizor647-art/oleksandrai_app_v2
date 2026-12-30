package ai.oleksandrai.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.PixelFormat
import android.net.Uri
import android.os.Build
import android.os.IBinder
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.view.WindowManager

class OverlayPromptService : Service() {
  private lateinit var windowManager: WindowManager
  private var overlayView: View? = null
  private var overlayController: AssistantOverlayController? = null

  companion object {
    private const val CHANNEL_ID = "overlay_prompt_channel"
    private const val NOTIFICATION_ID = 1001
  }

  override fun onBind(intent: Intent?): IBinder? = null

  override fun onCreate() {
    super.onCreate()
    windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
    createNotificationChannel()
  }

  override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
    val notification = createNotification()
    try {
      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
        startForeground(
          NOTIFICATION_ID,
          notification,
          ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
        )
      } else {
        startForeground(NOTIFICATION_ID, notification)
      }
    } catch (_: Throwable) {
      // Fall back cleanly if the system rejects foreground promotion.
    }
    val startVoice =
      intent?.getBooleanExtra("start_voice", false) == true ||
        intent?.action == "ai.oleksandrai.app.OVERLAY_VOICE"
    showOverlay(startVoice = startVoice)
    return START_NOT_STICKY
  }

  private fun createNotificationChannel() {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      val channel = NotificationChannel(
        CHANNEL_ID,
        "OleksandrAi Assistant",
        NotificationManager.IMPORTANCE_LOW,
      ).apply {
        description = "Overlay assistant prompt for OleksandrAi"
      }
      val manager = getSystemService(NotificationManager::class.java)
      manager.createNotificationChannel(channel)
    }
  }

  private fun createNotification(): Notification {
    return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      Notification.Builder(this, CHANNEL_ID)
        .setContentTitle("OleksandrAi")
        .setContentText("Assistant overlay active")
        .setSmallIcon(android.R.drawable.ic_dialog_info)
        .setPriority(Notification.PRIORITY_LOW)
        .build()
    } else {
      @Suppress("DEPRECATION")
      Notification.Builder(this)
        .setContentTitle("OleksandrAi")
        .setContentText("Assistant overlay active")
        .setSmallIcon(android.R.drawable.ic_dialog_info)
        .setPriority(Notification.PRIORITY_LOW)
        .build()
    }
  }

  override fun onDestroy() {
    overlayController?.destroy()
    overlayController = null
    overlayView?.let { view ->
      try {
        windowManager.removeView(view)
      } catch (_: Throwable) {
      }
    }
    overlayView = null
    super.onDestroy()
  }

  private fun showOverlay(startVoice: Boolean = false) {
    if (!canDrawOverlays()) {
      openOverlayPermission()
      stopSelf()
      return
    }

    if (overlayView != null) {
      if (startVoice) {
        overlayController?.showVoiceMode()
      } else {
        overlayController?.showPromptMode()
      }
      return
    }

    val controller = AssistantOverlayController(
      context = this,
      onDismiss = { stopSelf() },
    )
    val view = controller.buildView(startVoice = startVoice)
    val params = WindowManager.LayoutParams(
      WindowManager.LayoutParams.MATCH_PARENT,
      WindowManager.LayoutParams.MATCH_PARENT,
      overlayType(),
      WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
        WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
      PixelFormat.TRANSLUCENT,
    ).apply {
      gravity = Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL
      softInputMode = if (startVoice) {
        WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE or
          WindowManager.LayoutParams.SOFT_INPUT_STATE_HIDDEN
      } else {
        WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE or
          WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_VISIBLE
      }
    }

    try {
      windowManager.addView(view, params)
      overlayController = controller
      overlayView = view
      if (!startVoice) {
        controller.focusPrompt()
      }
    } catch (_: Throwable) {
      controller.destroy()
      stopSelf()
    }
  }

  private fun canDrawOverlays(): Boolean {
    return Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(this)
  }

  private fun openOverlayPermission() {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
      return
    }
    val intent = Intent(
      Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
      Uri.parse("package:$packageName"),
    ).apply {
      addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
    try {
      startActivity(intent)
    } catch (_: Throwable) {
    }
  }

  private fun overlayType(): Int {
    return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
    } else {
      @Suppress("DEPRECATION")
      WindowManager.LayoutParams.TYPE_PHONE
    }
  }
}
