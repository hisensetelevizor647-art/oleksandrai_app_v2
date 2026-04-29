package ai.oleksandrai.app

import android.app.role.RoleManager
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import androidx.annotation.NonNull
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
  private lateinit var assistantChannel: MethodChannel
  private lateinit var healthChannel: MethodChannel

  companion object {
    private const val ASSISTANT_CHANNEL = "ai.oleksandrai.app/assistant"
    private const val HEALTH_CHANNEL = "ai.oleksandrai.app/health"
    private var pendingIntentPayload: Map<String, Any?>? = null
  }

  override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)

    assistantChannel = MethodChannel(
      flutterEngine.dartExecutor.binaryMessenger,
      ASSISTANT_CHANNEL,
    )
    assistantChannel.setMethodCallHandler { call, result ->
      when (call.method) {
        "requestAssistantRole" -> {
          result.success(requestAssistantRole())
        }

        "requestOverlayPermission" -> {
          result.success(requestOverlayPermission())
        }

        "openOverlayPrompt" -> {
          openMainApp()
          result.success(true)
        }

        "captureScreenshotFlow" -> {
          // Placeholder consent entry point. Full MediaProjection flow can be
          // extended here without breaking the Flutter contract.
          result.success(false)
        }

        "readPendingIntentPayload" -> {
          result.success(pendingIntentPayload)
        }

        "clearPendingIntentPayload" -> {
          pendingIntentPayload = null
          result.success(true)
        }

        else -> result.notImplemented()
      }
    }

    healthChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, HEALTH_CHANNEL)
    healthChannel.setMethodCallHandler { call, result ->
      when (call.method) {
        "checkAvailability" -> {
          val available = packageManager.getLaunchIntentForPackage(
            "com.google.android.apps.healthdata",
          ) != null
          result.success(available)
        }

        "requestPermissions" -> {
          result.success(false)
        }

        "readSteps" -> {
          result.success(null)
        }

        "readSleep" -> {
          result.success(null)
        }

        else -> result.notImplemented()
      }
    }

    captureIncomingIntent(intent)
  }

  override fun onNewIntent(intent: Intent) {
    super.onNewIntent(intent)
    setIntent(intent)
    captureIncomingIntent(intent)
  }

  private fun requestAssistantRole(): Boolean {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
      return false
    }
    val manager = getSystemService(RoleManager::class.java)
    if (manager != null && manager.isRoleAvailable(RoleManager.ROLE_ASSISTANT)) {
      if (!manager.isRoleHeld(RoleManager.ROLE_ASSISTANT)) {
        startActivity(manager.createRequestRoleIntent(RoleManager.ROLE_ASSISTANT))
      }
      return true
    }
    return false
  }

  private fun requestOverlayPermission(): Boolean {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
      return true
    }
    if (Settings.canDrawOverlays(this)) {
      return true
    }
    val intent = Intent(
      Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
      Uri.parse("package:$packageName"),
    )
    startActivity(intent)
    return false
  }

  private fun openMainApp() {
    val intent = packageManager.getLaunchIntentForPackage(packageName)
    intent?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    if (intent != null) {
      startActivity(intent)
    }
  }

  private fun captureIncomingIntent(intent: Intent?) {
    if (intent == null) {
      return
    }
    when (intent.action) {
      Intent.ACTION_PROCESS_TEXT -> {
        val text = intent.getCharSequenceExtra(Intent.EXTRA_PROCESS_TEXT)?.toString()
        pendingIntentPayload = mapOf(
          "type" to "process_text",
          "text" to text,
        )
      }

      Intent.ACTION_SEND -> {
        val sharedText = intent.getStringExtra(Intent.EXTRA_TEXT)
        val stream = intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
        pendingIntentPayload = mapOf(
          "type" to "share",
          "text" to sharedText,
          "files" to listOfNotNull(stream?.toString()),
        )
      }

      Intent.ACTION_SEND_MULTIPLE -> {
        val sharedText = intent.getStringExtra(Intent.EXTRA_TEXT)
        val streams = intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)
        pendingIntentPayload = mapOf(
          "type" to "share_multiple",
          "text" to sharedText,
          "files" to (streams?.map { it.toString() } ?: emptyList<String>()),
        )
      }
    }
  }
}
