package ai.oleksandrai.app

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.service.quicksettings.TileService

class OleksandrAiQuickTileService : TileService() {
  override fun onClick() {
    super.onClick()
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(this)) {
      try {
        startService(Intent(this, OverlayPromptService::class.java))
      } catch (_: Throwable) {
        openChat()
      }
      return
    }
    val permissionIntent = Intent(
      Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
      Uri.parse("package:$packageName"),
    ).apply {
      addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
    startAndCollapse(permissionIntent)
  }

  private fun openChat() {
    val launchIntent = Intent(this, MainActivity::class.java).apply {
      action = Intent.ACTION_VIEW
      putExtra("initial_route", "/chat")
      addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
    }
    startAndCollapse(launchIntent)
  }

  private fun startAndCollapse(intent: Intent) {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
      startActivityAndCollapse(intent)
    } else {
      @Suppress("DEPRECATION")
      startActivityAndCollapse(intent)
    }
  }
}
