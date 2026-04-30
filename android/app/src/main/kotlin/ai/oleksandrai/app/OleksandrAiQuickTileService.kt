package ai.oleksandrai.app

import android.content.Intent
import android.os.Build
import android.service.quicksettings.TileService

class OleksandrAiQuickTileService : TileService() {
  override fun onClick() {
    super.onClick()
    val launchIntent = Intent(this, MainActivity::class.java).apply {
      action = Intent.ACTION_VIEW
      putExtra("initial_route", "/chat")
      addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
    }
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
      startActivityAndCollapse(launchIntent)
    } else {
      @Suppress("DEPRECATION")
      startActivityAndCollapse(launchIntent)
    }
  }
}
