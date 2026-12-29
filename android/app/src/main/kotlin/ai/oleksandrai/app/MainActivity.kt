package ai.oleksandrai.app

import android.Manifest
import android.app.Activity
import android.app.StatusBarManager
import android.content.Context
import android.content.pm.PackageManager
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.appwidget.AppWidgetManager
import android.app.role.RoleManager
import android.content.ComponentName
import android.content.Intent
import android.graphics.drawable.Icon
import android.location.Location
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.ResultReceiver
import android.provider.Settings
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.NonNull
import androidx.core.content.ContextCompat
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.PermissionController
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.SleepSessionRecord
import androidx.health.connect.client.records.StepsRecord
import androidx.health.connect.client.request.AggregateRequest
import androidx.health.connect.client.time.TimeRangeFilter
import androidx.lifecycle.lifecycleScope
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.time.Instant
import java.time.temporal.ChronoUnit
import kotlin.math.roundToInt
import kotlinx.coroutines.launch

class MainActivity : FlutterFragmentActivity() {
  private lateinit var assistantChannel: MethodChannel
  private lateinit var healthChannel: MethodChannel
  private lateinit var widgetsChannel: MethodChannel
  private lateinit var appInstallerChannel: MethodChannel
  private lateinit var updaterChannel: MethodChannel
  private lateinit var healthPermissionLauncher: ActivityResultLauncher<Set<String>>
  private lateinit var screenshotLauncher: ActivityResultLauncher<Intent>
  private lateinit var locationPermissionLauncher: ActivityResultLauncher<Array<String>>
  private var pendingHealthPermissionResult: MethodChannel.Result? = null
  private var pendingScreenshotResult: MethodChannel.Result? = null
  private var pendingLocationResult: MethodChannel.Result? = null

  companion object {
    private const val ASSISTANT_CHANNEL = "ai.oleksandrai.app/assistant"
    private const val HEALTH_CHANNEL = "ai.oleksandrai.app/health"
    private const val WIDGETS_CHANNEL = "ai.oleksandrai.app/widgets"
    private const val APP_INSTALLER_CHANNEL = "ai.oleksandrai.app/installer"
    private const val UPDATER_CHANNEL = "ai.oleksandrai.app/updater"
    private const val HEALTH_CONNECT_PACKAGE = "com.google.android.apps.healthdata"
    private var pendingIntentPayload: Map<String, Any?>? = null
  }

  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    registerLaunchers()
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

        "openDefaultAssistantSettings" -> {
          result.success(openDefaultAssistantSettings())
        }

        "requestOverlayPermission" -> {
          result.success(requestOverlayPermission())
        }

        "openOverlayPrompt" -> {
          result.success(startOverlayAssistant())
        }

        "startOverlayAssistant" -> {
          result.success(startOverlayAssistant())
        }

        "stopOverlayAssistant" -> {
          stopOverlayAssistant()
          result.success(true)
        }

        "updateLiveStatus" -> {
          val args = call.arguments as? Map<*, *>
          result.success(updateLiveStatus(args))
        }

        "clearLiveStatus" -> {
          val args = call.arguments as? Map<*, *>
          val source = args?.get("source")?.toString().orEmpty()
          clearLiveStatus(source)
          result.success(true)
        }

        "captureScreenshotFlow" -> {
          startScreenshotCapture(result)
        }

        "readPendingIntentPayload" -> {
          result.success(pendingIntentPayload)
        }

        "handleProcessTextIntent" -> {
          val args = call.arguments as? Map<*, *>
          val text = args?.get("text")?.toString()
          pendingIntentPayload = mapOf(
            "type" to "process_text",
            "text" to text,
          )
          result.success(true)
        }

        "handleShareIntent" -> {
          val args = call.arguments as? Map<*, *>
          val text = args?.get("text")?.toString()
          val files = (args?.get("files") as? List<*>)?.mapNotNull { it?.toString() } ?: emptyList()
          pendingIntentPayload = mapOf(
            "type" to "share",
            "text" to text,
            "files" to files,
          )
          result.success(true)
        }

        "createPinnedChatShortcut" -> {
          val args = call.arguments as? Map<*, *>
          val threadId = args?.get("threadId")?.toString().orEmpty()
          val title = args?.get("title")?.toString().orEmpty()
          result.success(createPinnedChatShortcut(threadId, title))
        }

        "requestQuickSettingsTile" -> {
          result.success(requestQuickSettingsTile())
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
          result.success(isHealthConnectAvailable())
        }

        "requestPermissions" -> {
          requestHealthPermissions(result)
        }

        "readSteps" -> {
          readSteps(result)
        }

        "readSleep" -> {
          readSleepHours(result)
        }

        else -> result.notImplemented()
      }
    }

    widgetsChannel = MethodChannel(
      flutterEngine.dartExecutor.binaryMessenger,
      WIDGETS_CHANNEL,
    )
    widgetsChannel.setMethodCallHandler { call, result ->
      when (call.method) {
        "updateWidgetPayload" -> {
          val args = call.arguments as? Map<*, *>
          val chatSubtitle = args?.get("chat")?.toString()
          val weatherSubtitle = args?.get("weather")?.toString()
          val remindersSubtitle = args?.get("reminders")?.toString()
          val healthSubtitle = args?.get("health")?.toString()
          WidgetPayloadStore.writeSubtitles(
            context = this,
            chat = chatSubtitle,
            weather = weatherSubtitle,
            reminders = remindersSubtitle,
            health = healthSubtitle,
          )
          refreshAllWidgets()
          result.success(true)
        }

        "refreshWidgets" -> {
          refreshAllWidgets()
          result.success(true)
        }

        "getDeviceLocation" -> {
          getDeviceLocation(result)
        }

        else -> result.notImplemented()
      }
    }

    appInstallerChannel = MethodChannel(
      flutterEngine.dartExecutor.binaryMessenger,
      APP_INSTALLER_CHANNEL,
    )
    appInstallerChannel.setMethodCallHandler { call, result ->
      when (call.method) {
        "installApk" -> {
          val args = call.arguments as? Map<*, *>
          val apkPath = args?.get("apkPath")?.toString() ?: args?.get("path")?.toString()
          if (apkPath != null) {
            installApk(apkPath, result)
          } else {
            result.error("INVALID_ARGUMENT", "APK path is required", null)
          }
        }
        else -> result.notImplemented()
      }
    }

    updaterChannel = MethodChannel(
      flutterEngine.dartExecutor.binaryMessenger,
      UPDATER_CHANNEL,
    )
    updaterChannel.setMethodCallHandler { call, result ->
      when (call.method) {
        "installApk" -> {
          val args = call.arguments as? Map<*, *>
          val apkPath = args?.get("path")?.toString() ?: args?.get("apkPath")?.toString()
          if (!apkPath.isNullOrBlank()) {
            installApk(apkPath, result)
          } else {
            result.error("INVALID_ARGUMENT", "APK path is required", null)
          }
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

  private fun openDefaultAssistantSettings(): Boolean {
    val intents = listOf(
      Intent("android.settings.VOICE_INPUT_SETTINGS"),
      Intent(Settings.ACTION_MANAGE_DEFAULT_APPS_SETTINGS),
      Intent(Settings.ACTION_SETTINGS),
    )
    for (intent in intents) {
      try {
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(intent)
        return true
      } catch (_: Exception) {
      }
    }
    return false
  }

  private fun registerLaunchers() {
    healthPermissionLauncher = registerForActivityResult(
      PermissionController.createRequestPermissionResultContract(),
    ) { granted ->
      val completed = granted.containsAll(requiredHealthPermissions())
      pendingHealthPermissionResult?.success(completed)
      pendingHealthPermissionResult = null
    }

    screenshotLauncher = registerForActivityResult(
      ActivityResultContracts.StartActivityForResult(),
    ) { response ->
      val pending = pendingScreenshotResult ?: return@registerForActivityResult
      if (response.resultCode != Activity.RESULT_OK || response.data == null) {
        pending.success(
          mapOf(
            "captured" to false,
            "cancelled" to true,
          ),
        )
        pendingScreenshotResult = null
        return@registerForActivityResult
      }

      val serviceIntent = Intent(this, MediaProjectionCaptureService::class.java).apply {
        putExtra(
          MediaProjectionCaptureService.EXTRA_RESULT_CODE,
          response.resultCode,
        )
        putExtra(
          MediaProjectionCaptureService.EXTRA_RESULT_DATA,
          response.data,
        )
        putExtra(
          MediaProjectionCaptureService.EXTRA_RESULT_RECEIVER,
          buildScreenshotReceiver(),
        )
      }
      try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
          startForegroundService(serviceIntent)
        } else {
          startService(serviceIntent)
        }
      } catch (error: Throwable) {
        pending.error(
          "screenshot_service_start_failed",
          error.message ?: "Unable to start screenshot service.",
          null,
        )
        pendingScreenshotResult = null
      }
    }

    locationPermissionLauncher = registerForActivityResult(
      ActivityResultContracts.RequestMultiplePermissions(),
    ) { grants ->
      val pending = pendingLocationResult ?: return@registerForActivityResult
      val granted =
        grants[Manifest.permission.ACCESS_FINE_LOCATION] == true ||
          grants[Manifest.permission.ACCESS_COARSE_LOCATION] == true
      pendingLocationResult = null
      if (!granted) {
        pending.error(
          "location_permission_denied",
          "Location permission was not granted.",
          null,
        )
        return@registerForActivityResult
      }
      returnLastKnownLocation(pending)
    }
  }

  private fun buildScreenshotReceiver(): ResultReceiver {
    return object : ResultReceiver(Handler(Looper.getMainLooper())) {
      override fun onReceiveResult(resultCode: Int, resultData: Bundle?) {
        val pending = pendingScreenshotResult ?: return
        val captured = resultData?.getBoolean("captured", false) ?: false
        val cancelled = resultData?.getBoolean("cancelled", false) ?: false
        val path = resultData?.getString("path")
        val width = resultData?.getInt("width") ?: 0
        val height = resultData?.getInt("height") ?: 0
        val error = resultData?.getString("error")

        pending.success(
          mapOf(
            "captured" to captured,
            "cancelled" to cancelled,
            "path" to path,
            "width" to width,
            "height" to height,
            "error" to error,
          ),
        )
        pendingScreenshotResult = null
      }
    }
  }

  private fun startScreenshotCapture(result: MethodChannel.Result) {
    if (pendingScreenshotResult != null) {
      result.error(
        "screenshot_in_progress",
        "Screenshot capture is already running.",
        null,
      )
      return
    }

    val manager =
      getSystemService(android.media.projection.MediaProjectionManager::class.java)
        ?: run {
          result.error("screenshot_unavailable", "MediaProjection unavailable.", null)
          return
        }

    pendingScreenshotResult = result
    screenshotLauncher.launch(manager.createScreenCaptureIntent())
  }

  private fun isHealthConnectAvailable(): Boolean {
    return try {
      HealthConnectClient.getSdkStatus(this, HEALTH_CONNECT_PACKAGE) ==
        HealthConnectClient.SDK_AVAILABLE
    } catch (_: Throwable) {
      false
    }
  }

  private fun requiredHealthPermissions(): Set<String> {
    return setOf(
      HealthPermission.getReadPermission(StepsRecord::class),
      HealthPermission.getReadPermission(SleepSessionRecord::class),
    )
  }

  private fun healthClientOrNull(): HealthConnectClient? {
    if (!isHealthConnectAvailable()) {
      return null
    }
    return try {
      HealthConnectClient.getOrCreate(this, HEALTH_CONNECT_PACKAGE)
    } catch (_: Throwable) {
      null
    }
  }

  private fun requestHealthPermissions(result: MethodChannel.Result) {
    val client = healthClientOrNull()
    if (client == null) {
      result.success(false)
      return
    }

    lifecycleScope.launch {
      try {
        val granted = client.permissionController.getGrantedPermissions()
        val required = requiredHealthPermissions()
        if (granted.containsAll(required)) {
          result.success(true)
          return@launch
        }
        if (pendingHealthPermissionResult != null) {
          result.error(
            "health_permissions_in_progress",
            "Another health permissions request is already running.",
            null,
          )
          return@launch
        }
        pendingHealthPermissionResult = result
        healthPermissionLauncher.launch(required)
      } catch (error: Throwable) {
        result.error(
          "health_permissions_failed",
          error.message ?: "Health permission request failed.",
          null,
        )
      }
    }
  }

  private fun readSteps(result: MethodChannel.Result) {
    val client = healthClientOrNull()
    if (client == null) {
      result.success(null)
      return
    }

    lifecycleScope.launch {
      try {
        val granted = client.permissionController.getGrantedPermissions()
        val required = requiredHealthPermissions()
        if (!granted.containsAll(required)) {
          result.success(null)
          return@launch
        }

        val end = Instant.now()
        val start = end.minus(1, ChronoUnit.DAYS)
        val response = client.aggregate(
          AggregateRequest(
            metrics = setOf(StepsRecord.COUNT_TOTAL),
            timeRangeFilter = TimeRangeFilter.between(start, end),
          ),
        )
        val steps = response[StepsRecord.COUNT_TOTAL] ?: 0L
        result.success(steps.coerceAtMost(Int.MAX_VALUE.toLong()).toInt())
      } catch (error: Throwable) {
        result.error(
          "health_read_steps_failed",
          error.message ?: "Unable to read steps.",
          null,
        )
      }
    }
  }

  private fun readSleepHours(result: MethodChannel.Result) {
    val client = healthClientOrNull()
    if (client == null) {
      result.success(null)
      return
    }

    lifecycleScope.launch {
      try {
        val granted = client.permissionController.getGrantedPermissions()
        val required = requiredHealthPermissions()
        if (!granted.containsAll(required)) {
          result.success(null)
          return@launch
        }

        val end = Instant.now()
        val start = end.minus(1, ChronoUnit.DAYS)
        val response = client.aggregate(
          AggregateRequest(
            metrics = setOf(SleepSessionRecord.SLEEP_DURATION_TOTAL),
            timeRangeFilter = TimeRangeFilter.between(start, end),
          ),
        )
        val duration = response[SleepSessionRecord.SLEEP_DURATION_TOTAL]
        val hours = duration?.toMinutes()?.toDouble()?.div(60.0) ?: 0.0
        val rounded = (hours * 10.0).roundToInt() / 10.0
        result.success(rounded)
      } catch (error: Throwable) {
        result.error(
          "health_read_sleep_failed",
          error.message ?: "Unable to read sleep data.",
          null,
        )
      }
    }
  }

  private fun getDeviceLocation(result: MethodChannel.Result) {
    if (!hasLocationPermission()) {
      if (pendingLocationResult != null) {
        result.error(
          "location_request_in_progress",
          "Another location request is already running.",
          null,
        )
        return
      }
      pendingLocationResult = result
      locationPermissionLauncher.launch(
        arrayOf(
          Manifest.permission.ACCESS_FINE_LOCATION,
          Manifest.permission.ACCESS_COARSE_LOCATION,
        ),
      )
      return
    }
    returnLastKnownLocation(result)
  }

  private fun hasLocationPermission(): Boolean {
    return ContextCompat.checkSelfPermission(
      this,
      Manifest.permission.ACCESS_FINE_LOCATION,
    ) == PackageManager.PERMISSION_GRANTED ||
      ContextCompat.checkSelfPermission(
        this,
        Manifest.permission.ACCESS_COARSE_LOCATION,
      ) == PackageManager.PERMISSION_GRANTED
  }

  private fun returnLastKnownLocation(result: MethodChannel.Result) {
    val manager = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
      ?: run {
        result.error("location_unavailable", "Location manager unavailable.", null)
        return
      }

    val providers = listOf(
      LocationManager.GPS_PROVIDER,
      LocationManager.NETWORK_PROVIDER,
      LocationManager.PASSIVE_PROVIDER,
    )

    val location = providers
      .mapNotNull { provider -> lastKnownLocation(manager, provider) }
      .maxByOrNull { it.time }

    if (location == null) {
      result.error(
        "location_unavailable",
        "No last known device location is available yet.",
        null,
      )
      return
    }

    result.success(
      mapOf(
        "latitude" to location.latitude,
        "longitude" to location.longitude,
        "accuracy" to location.accuracy.toDouble(),
        "label" to "Device location",
      ),
    )
  }

  private fun lastKnownLocation(
    manager: LocationManager,
    provider: String,
  ): Location? {
    return try {
      manager.getLastKnownLocation(provider)
    } catch (_: SecurityException) {
      null
    } catch (_: IllegalArgumentException) {
      null
    }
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

  private fun startOverlayAssistant(): Boolean {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.canDrawOverlays(this)) {
      requestOverlayPermission()
      return false
    }
    val intent = Intent(this, OverlayPromptService::class.java)
    return try {
      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
        startForegroundService(intent)
      } else {
        startService(intent)
      }
      true
    } catch (_: Throwable) {
      false
    }
  }

  private fun stopOverlayAssistant() {
    try {
      stopService(Intent(this, OverlayPromptService::class.java))
    } catch (_: Throwable) {
      // Ignore if the overlay service is not running.
    }
  }

  private fun updateLiveStatus(args: Map<*, *>?): Boolean {
    if (args == null || !hasNotificationPermission()) {
      return false
    }
    val source = args["source"]?.toString().orEmpty().ifBlank { "app" }
    val mode = args["mode"]?.toString().orEmpty().ifBlank {
      LiveStatusService.MODE_AI_SPEAKING
    }
    val title = args["title"]?.toString().orEmpty().ifBlank { "OleksandrAi" }
    val subtitle = args["subtitle"]?.toString()
    val showChronometer = args["showChronometer"] as? Boolean ?: false

    return try {
      val intent = Intent(this, LiveStatusService::class.java).apply {
        action = LiveStatusService.ACTION_UPDATE
        putExtra(LiveStatusService.EXTRA_SOURCE, source)
        putExtra(LiveStatusService.EXTRA_MODE, mode)
        putExtra(LiveStatusService.EXTRA_TITLE, title)
        putExtra(LiveStatusService.EXTRA_SUBTITLE, subtitle)
        putExtra(LiveStatusService.EXTRA_SHOW_CHRONOMETER, showChronometer)
      }
      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
        startForegroundService(intent)
      } else {
        startService(intent)
      }
      true
    } catch (_: Throwable) {
      false
    }
  }

  private fun clearLiveStatus(source: String) {
    val intent = Intent(this, LiveStatusService::class.java).apply {
      action = LiveStatusService.ACTION_CLEAR
      putExtra(LiveStatusService.EXTRA_SOURCE, source)
    }
    try {
      startService(intent)
    } catch (_: Throwable) {
      // Ignore if service cannot be started in current state.
    }
  }

  private fun hasNotificationPermission(): Boolean {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
      return true
    }
    return ContextCompat.checkSelfPermission(
      this,
      android.Manifest.permission.POST_NOTIFICATIONS,
    ) == PackageManager.PERMISSION_GRANTED
  }

  private fun openMainApp() {
    val intent = packageManager.getLaunchIntentForPackage(packageName)
    intent?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    if (intent != null) {
      startActivity(intent)
    }
  }

  private fun createPinnedChatShortcut(threadId: String, title: String): Boolean {
    if (threadId.isBlank() || Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
      return false
    }
    return try {
      val manager = getSystemService(ShortcutManager::class.java) ?: return false
      if (!manager.isRequestPinShortcutSupported) {
        return false
      }
      val safeTitle = if (title.isBlank()) "Chat" else title.take(30)
      val intent = Intent(this, MainActivity::class.java).apply {
        action = Intent.ACTION_VIEW
        putExtra("initial_route", "/chat")
        putExtra("open_chat_thread_id", threadId)
        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
      }
      val shortcut = ShortcutInfo.Builder(this, "chat_$threadId")
        .setShortLabel(safeTitle)
        .setLongLabel("Open $safeTitle")
        .setIcon(Icon.createWithResource(this, R.mipmap.ic_launcher))
        .setIntent(intent)
        .build()
      manager.requestPinShortcut(shortcut, null)
    } catch (_: Throwable) {
      false
    }
  }

  private fun requestQuickSettingsTile(): Boolean {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
      return false
    }
    return try {
      val manager = getSystemService(StatusBarManager::class.java) ?: return false
      manager.requestAddTileService(
        ComponentName(this, OleksandrAiQuickTileService::class.java),
        "OleksandrAi",
        Icon.createWithResource(this, R.mipmap.ic_launcher),
        mainExecutor,
      ) { _ -> }
      true
    } catch (_: Throwable) {
      false
    }
  }

  private fun refreshAllWidgets() {
    val appWidgetManager = AppWidgetManager.getInstance(this)
    val providers = listOf(
      Pair(ChatLauncherWidgetProvider::class.java, ChatLauncherWidgetProvider()),
      Pair(WeatherWidgetProvider::class.java, WeatherWidgetProvider()),
      Pair(RemindersWidgetProvider::class.java, RemindersWidgetProvider()),
      Pair(HealthWidgetProvider::class.java, HealthWidgetProvider()),
    )

    providers.forEach { (clazz, provider) ->
      val ids = appWidgetManager.getAppWidgetIds(ComponentName(this, clazz))
      if (ids.isNotEmpty()) {
        provider.onUpdate(this, appWidgetManager, ids)
      }
    }
  }

  private fun captureIncomingIntent(intent: Intent?) {
    if (intent == null) {
      return
    }
    when (intent.action) {
      Intent.ACTION_VIEW -> {
        val overlayPrompt = intent.getStringExtra("overlay_prompt")
        if (!overlayPrompt.isNullOrBlank()) {
          pendingIntentPayload = mapOf(
            "type" to "open_chat_prompt",
            "text" to overlayPrompt,
          )
          return
        }
        val chatThreadId = intent.getStringExtra("open_chat_thread_id")
        if (!chatThreadId.isNullOrBlank()) {
          pendingIntentPayload = mapOf(
            "type" to "open_chat_thread",
            "threadId" to chatThreadId,
          )
          return
        }
        val deepLink = intent.data
        if (deepLink != null &&
          deepLink.scheme.equals("oleksandrai", ignoreCase = true) &&
          deepLink.host.equals("oauth", ignoreCase = true)
        ) {
          pendingIntentPayload = mapOf(
            "type" to "open_route",
            "route" to "/alexander",
            "oauthUri" to deepLink.toString(),
            "oauthConnectorId" to deepLink.getQueryParameter("connector"),
            "oauthToken" to (
              deepLink.getQueryParameter("access_token")
                ?: deepLink.getQueryParameter("token")
                ?: deepLink.getQueryParameter("code")
              ),
          )
          return
        }
        val route = intent.getStringExtra("initial_route")
        val startScreenshot = intent.getBooleanExtra("start_screenshot", false)
        if (!route.isNullOrBlank()) {
          pendingIntentPayload = mapOf(
            "type" to "open_route",
            "route" to route,
            "openVoicePanel" to false,
            "startScreenshot" to startScreenshot,
          )
        }
      }

      Intent.ACTION_ASSIST -> {
        pendingIntentPayload = mapOf(
          "type" to "open_chat_prompt",
          "text" to "",
        )
      }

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

  private fun installApk(apkPath: String, result: MethodChannel.Result) {
    try {
      val apkFile = java.io.File(apkPath)
      if (!apkFile.exists()) {
        result.error("FILE_NOT_FOUND", "APK file not found at $apkPath", null)
        return
      }

      val apkUri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
        androidx.core.content.FileProvider.getUriForFile(
          this,
          "${packageName}.fileprovider",
          apkFile
        )
      } else {
        Uri.fromFile(apkFile)
      }

      val intent = Intent(Intent.ACTION_VIEW).apply {
        setDataAndType(apkUri, "application/vnd.android.package-archive")
        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION
      }

      startActivity(intent)
      result.success(true)
    } catch (e: Exception) {
      result.error("INSTALL_ERROR", "Failed to install APK: ${e.message}", null)
    }
  }
}
