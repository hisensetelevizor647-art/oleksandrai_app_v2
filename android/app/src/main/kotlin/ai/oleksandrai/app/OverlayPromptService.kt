package ai.oleksandrai.app

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.text.InputType
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import org.json.JSONArray
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.util.Locale
import java.util.concurrent.Executors
import kotlin.math.roundToInt

class OverlayPromptService : Service() {
  private lateinit var windowManager: WindowManager
  private var overlayView: View? = null
  private var layoutParams: WindowManager.LayoutParams? = null
  private var promptInput: EditText? = null
  private var responseContainer: LinearLayout? = null
  private var responseScrollView: ScrollView? = null
  private var responseTextView: TextView? = null
  private var isExpanded = false
  private val mainHandler = Handler(Looper.getMainLooper())
  private val executor = Executors.newSingleThreadExecutor()

  companion object {
    private const val CHANNEL_ID = "overlay_prompt_channel"
    private const val NOTIFICATION_ID = 1001
    private const val FALLBACK_GEMINI_KEY =
      "AQ.Ab8RN6Ka8JO9liMrUqtnlThj883uhgf_N1LUB-_WlvJV7dsDOg"
  }

  override fun onBind(intent: Intent?): IBinder? = null

  override fun onCreate() {
    super.onCreate()
    windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
    createNotificationChannel()
  }

  override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
    startForeground(NOTIFICATION_ID, createNotification())
    showOverlay()
    return START_NOT_STICKY
  }

  private fun createNotificationChannel() {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      val channel = NotificationChannel(
        CHANNEL_ID,
        "OleksandrAi Assistant",
        NotificationManager.IMPORTANCE_LOW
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
    hideKeyboard()
    executor.shutdownNow()
    overlayView?.let { view ->
      try {
        windowManager.removeView(view)
      } catch (_: Throwable) {
      }
    }
    overlayView = null
    promptInput = null
    responseContainer = null
    responseScrollView = null
    responseTextView = null
    super.onDestroy()
  }

  private fun isNightMode(): Boolean {
    val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
    val themeRaw = prefs.getString("flutter.theme", null)
    if (themeRaw == "dark") return true
    if (themeRaw == "light") return false
    val darkFlag = prefs.all["flutter.darkTheme"]
    if (darkFlag is Boolean) return darkFlag
    val nightMask = resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
    return nightMask == Configuration.UI_MODE_NIGHT_YES
  }

  private fun resolveGeminiApiKey(): String {
    try {
      val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
      val rawKeys = prefs.getString("flutter.oa_api_keys_v1", null)
      if (!rawKeys.isNullOrBlank()) {
        val json = JSONObject(rawKeys)
        val saved = json.optString("gemini", "").trim()
        if (saved.isNotEmpty()) return saved
      }
    } catch (_: Throwable) {
    }
    return FALLBACK_GEMINI_KEY
  }

  private fun showOverlay() {
    if (!canDrawOverlays()) {
      openOverlayPermission()
      stopSelf()
      return
    }

    if (overlayView != null) {
      focusPrompt()
      return
    }

    val view = buildOverlayView()
    val params = WindowManager.LayoutParams(
      WindowManager.LayoutParams.MATCH_PARENT,
      WindowManager.LayoutParams.MATCH_PARENT,
      overlayType(),
      WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
        WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
      PixelFormat.TRANSLUCENT,
    ).apply {
      gravity = Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL
      softInputMode =
        WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE or
          WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_VISIBLE
    }

    try {
      windowManager.addView(view, params)
      overlayView = view
      layoutParams = params
      focusPrompt()
    } catch (_: Throwable) {
      stopSelf()
    }
  }

  @SuppressLint("ClickableViewAccessibility")
  private fun buildOverlayView(): View {
    val dark = isNightMode()
    val panelBg = if (dark) Color.parseColor("#18181C") else Color.parseColor("#FFFFFF")
    val panelBorder = if (dark) Color.parseColor("#33FFFFFF") else Color.parseColor("#22000000")
    val textPrimary = if (dark) Color.WHITE else Color.parseColor("#18181B")
    val textMuted = if (dark) Color.parseColor("#A1A1AA") else Color.parseColor("#71717A")
    val chipBg = if (dark) Color.parseColor("#27272E") else Color.parseColor("#F4F4F5")
    val sendBg = if (dark) Color.WHITE else Color.parseColor("#18181B")
    val sendFg = if (dark) Color.BLACK else Color.WHITE

    val root = FrameLayout(this).apply {
      setBackgroundColor(Color.argb(96, 0, 0, 0))
      setOnClickListener { stopSelf() }
    }

    val contentContainer = LinearLayout(this).apply {
      orientation = LinearLayout.VERTICAL
      gravity = Gravity.BOTTOM
      setBackgroundColor(Color.TRANSPARENT)
      setPadding(dp(14), dp(40), dp(14), dp(18))
      setOnClickListener { /* Consume clicks on overlay cards */ }
    }

    // Floating response card directly above the prompt bar
    responseContainer = LinearLayout(this).apply {
      orientation = LinearLayout.VERTICAL
      background = roundedWithStroke(panelBg, panelBorder, dp(24).toFloat())
      elevation = dp(10).toFloat()
      setPadding(dp(16), dp(14), dp(16), dp(14))
      visibility = View.GONE
    }

    val responseHeader = LinearLayout(this).apply {
      orientation = LinearLayout.HORIZONTAL
      gravity = Gravity.CENTER_VERTICAL
    }
    responseHeader.addView(
      TextView(this).apply {
        text = "OleksandrAi"
        textSize = 15f
        setTypeface(null, Typeface.BOLD)
        setTextColor(textPrimary)
      },
      LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
    )

    val copyBtn = TextView(this).apply {
      text = "⎘"
      textSize = 16f
      setTextColor(textPrimary)
      gravity = Gravity.CENTER
      background = circleBg(chipBg)
      setOnClickListener {
        val txt = responseTextView?.text?.toString().orEmpty()
        if (txt.isNotBlank()) {
          val cm = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
          cm.setPrimaryClip(ClipData.newPlainText("OleksandrAi", txt))
          Toast.makeText(this@OverlayPromptService, "Скопійовано", Toast.LENGTH_SHORT).show()
        }
      }
    }
    responseHeader.addView(copyBtn, LinearLayout.LayoutParams(dp(34), dp(34)).apply {
      rightMargin = dp(6)
    })

    val openChatPill = TextView(this).apply {
      text = "У чат"
      textSize = 12f
      setTypeface(null, Typeface.BOLD)
      setTextColor(sendFg)
      gravity = Gravity.CENTER
      background = rounded(sendBg, dp(999).toFloat())
      setPadding(dp(12), dp(6), dp(12), dp(6))
      setOnClickListener {
        openRoute("/chat")
        stopSelf()
      }
    }
    responseHeader.addView(openChatPill, LinearLayout.LayoutParams(
      LinearLayout.LayoutParams.WRAP_CONTENT,
      dp(34)
    ).apply {
      rightMargin = dp(6)
    })

    val collapseButton = TextView(this).apply {
      text = "✕"
      textSize = 15f
      setTextColor(textPrimary)
      gravity = Gravity.CENTER
      background = circleBg(chipBg)
      setOnClickListener { collapseOverlay() }
    }
    responseHeader.addView(collapseButton, LinearLayout.LayoutParams(dp(34), dp(34)))
    responseContainer?.addView(responseHeader)

    responseScrollView = ScrollView(this).apply {
      isVerticalScrollBarEnabled = true
    }
    responseTextView = TextView(this).apply {
      text = "Думаю..."
      textSize = 15f
      setTextColor(textPrimary)
      setTextIsSelectable(true)
      setLineSpacing(dp(4).toFloat(), 1.0f)
    }
    responseScrollView?.addView(responseTextView)
    responseContainer?.addView(
      responseScrollView,
      LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT,
        LinearLayout.LayoutParams.WRAP_CONTENT
      ).apply {
        topMargin = dp(10)
      }
    )

    contentContainer.addView(
      responseContainer,
      LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT,
        0,
        1f
      ).apply {
        bottomMargin = dp(10)
      }
    )

    // Chat-style two-row capsule prompt bar (26dp radius)
    val promptPanel = LinearLayout(this).apply {
      orientation = LinearLayout.VERTICAL
      background = roundedWithStroke(panelBg, panelBorder, dp(26).toFloat())
      elevation = dp(14).toFloat()
      setPadding(dp(14), dp(12), dp(12), dp(10))
    }

    promptInput = EditText(this).apply {
      hint = "Запитати OleksandrAi..."
      setHintTextColor(textMuted)
      setTextColor(textPrimary)
      textSize = 16f
      setBackgroundColor(Color.TRANSPARENT)
      setPadding(dp(4), dp(2), dp(4), dp(6))
      minLines = 1
      maxLines = 4
      isSingleLine = false
      inputType =
        InputType.TYPE_CLASS_TEXT or
          InputType.TYPE_TEXT_FLAG_MULTI_LINE
      imeOptions = EditorInfo.IME_ACTION_SEND
      setOnEditorActionListener { _, actionId, _ ->
        if (actionId == EditorInfo.IME_ACTION_SEND) {
          submitPrompt()
          true
        } else {
          false
        }
      }
    }
    promptPanel.addView(
      promptInput,
      LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT,
        LinearLayout.LayoutParams.WRAP_CONTENT
      )
    )

    val actionsRow = LinearLayout(this).apply {
      orientation = LinearLayout.HORIZONTAL
      gravity = Gravity.CENTER_VERTICAL
      setPadding(0, dp(6), 0, 0)
    }

    actionsRow.addView(createCircleAction("⛶", chipBg, textPrimary) {
      openRoute("/voice", startScreenshot = true)
      stopSelf()
    })
    actionsRow.addView(createCircleAction("🎙", chipBg, textPrimary) {
      openRoute("/voice")
      stopSelf()
    })
    actionsRow.addView(createCircleAction("✕", chipBg, textPrimary) {
      stopSelf()
    })

    actionsRow.addView(View(this), LinearLayout.LayoutParams(0, 1, 1f))

    val submitButton = TextView(this).apply {
      text = "↑"
      textSize = 18f
      setTypeface(null, Typeface.BOLD)
      setTextColor(sendFg)
      gravity = Gravity.CENTER
      background = circleBg(sendBg)
      setOnClickListener { submitPrompt() }
    }
    actionsRow.addView(submitButton, LinearLayout.LayoutParams(dp(40), dp(40)))

    promptPanel.addView(
      actionsRow,
      LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT,
        LinearLayout.LayoutParams.WRAP_CONTENT
      )
    )

    contentContainer.addView(
      promptPanel,
      LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT,
        LinearLayout.LayoutParams.WRAP_CONTENT
      )
    )

    root.addView(
      contentContainer,
      FrameLayout.LayoutParams(
        FrameLayout.LayoutParams.MATCH_PARENT,
        FrameLayout.LayoutParams.MATCH_PARENT
      )
    )

    return root
  }

  private fun createCircleAction(
    label: String,
    bgColor: Int,
    fgColor: Int,
    onClick: () -> Unit,
  ): TextView {
    return TextView(this).apply {
      text = label
      textSize = 15f
      setTextColor(fgColor)
      gravity = Gravity.CENTER
      background = circleBg(bgColor)
      val params = LinearLayout.LayoutParams(dp(38), dp(38))
      params.rightMargin = dp(8)
      layoutParams = params
      setOnClickListener { onClick() }
    }
  }

  private fun collapseOverlay() {
    isExpanded = false
    responseContainer?.visibility = View.GONE
    promptInput?.text?.clear()
    focusPrompt()
  }

  private fun expandOverlay() {
    isExpanded = true
    responseContainer?.visibility = View.VISIBLE
  }

  private fun submitPrompt() {
    val raw = promptInput?.text?.toString()?.trim().orEmpty()
    if (raw.isEmpty()) {
      openRoute("/voice")
      stopSelf()
      return
    }
    if (openRequestedApp(raw)) {
      promptInput?.text?.clear()
      hideKeyboard()
      stopSelf()
      return
    }
    showResponseInOverlay(raw)
    promptInput?.text?.clear()
    hideKeyboard()
  }

  private fun showResponseInOverlay(prompt: String) {
    expandOverlay()
    responseTextView?.text = "OleksandrAi думає..."

    val key = resolveGeminiApiKey()
    executor.execute {
      val reply = fetchGeminiReply(prompt, key)
      mainHandler.post {
        responseTextView?.text = reply
        responseScrollView?.post { responseScrollView?.fullScroll(View.FOCUS_UP) }
      }
    }
  }

  private fun fetchGeminiReply(prompt: String, apiKey: String): String {
    val models = listOf("gemini-2.5-flash", "gemini-2.0-flash")
    var lastError = ""
    for (model in models) {
      var conn: HttpURLConnection? = null
      try {
        val url = URL("https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$apiKey")
        conn = (url.openConnection() as HttpURLConnection).apply {
          requestMethod = "POST"
          connectTimeout = 15000
          readTimeout = 25000
          doOutput = true
          setRequestProperty("Content-Type", "application/json; charset=UTF-8")
        }
        val payload = JSONObject().apply {
          put("systemInstruction", JSONObject().apply {
            put("parts", JSONArray().put(JSONObject().put("text", "You are OleksandrAi mobile overlay assistant. Reply clearly and concisely in the user's language.")))
          })
          put("contents", JSONArray().put(JSONObject().apply {
            put("parts", JSONArray().put(JSONObject().put("text", prompt)))
          }))
          put("generationConfig", JSONObject().apply {
            put("temperature", 0.5)
            put("maxOutputTokens", 1024)
          })
        }
        OutputStreamWriter(conn.outputStream, Charsets.UTF_8).use { writer ->
          writer.write(payload.toString())
          writer.flush()
        }
        val code = conn.responseCode
        val stream = if (code in 200..299) conn.inputStream else conn.errorStream
        val body = BufferedReader(InputStreamReader(stream, Charsets.UTF_8)).use { it.readText() }
        if (code in 200..299) {
          val parsed = JSONObject(body)
          val text = parsed
            .optJSONArray("candidates")
            ?.optJSONObject(0)
            ?.optJSONObject("content")
            ?.optJSONArray("parts")
            ?.optJSONObject(0)
            ?.optString("text", "")
            ?.trim()
            .orEmpty()
          if (text.isNotEmpty()) return text
        }
        lastError = "HTTP $code"
      } catch (t: Throwable) {
        lastError = t.message ?: t.javaClass.simpleName
      } finally {
        conn?.disconnect()
      }
    }
    return "Не вдалося отримати відповідь ($lastError). Перевірте інтернет або API ключ."
  }

  private fun openRequestedApp(command: String): Boolean {
    val normalizedCommand = normalize(command)
    val prefixes = listOf(
      "open app ",
      "open ",
      "launch ",
      "відкрий ",
      "відкрити ",
      "запусти ",
      "открой ",
      "открыть ",
    )
    val target = prefixes
      .firstNotNullOfOrNull { prefix ->
        normalizedCommand.removePrefix(prefix).takeIf {
          normalizedCommand.startsWith(prefix) && it.isNotBlank()
        }
      }
      ?.trim()
      ?: return false

    val queryIntent = Intent(Intent.ACTION_MAIN).apply {
      addCategory(Intent.CATEGORY_LAUNCHER)
    }
    @Suppress("DEPRECATION")
    val apps = packageManager.queryIntentActivities(queryIntent, 0)
    val match = apps.firstOrNull { info ->
      val label = normalize(info.loadLabel(packageManager).toString())
      val packageName = normalize(info.activityInfo.packageName)
      label == target ||
        label.contains(target) ||
        target.contains(label) ||
        packageName.contains(target)
    } ?: return false

    val launchIntent =
      packageManager.getLaunchIntentForPackage(match.activityInfo.packageName)
        ?: Intent(Intent.ACTION_MAIN).apply {
          addCategory(Intent.CATEGORY_LAUNCHER)
          setClassName(match.activityInfo.packageName, match.activityInfo.name)
        }
    return try {
      launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
      startActivity(launchIntent)
      true
    } catch (_: Throwable) {
      false
    }
  }

  private fun openRoute(route: String, startScreenshot: Boolean = false) {
    val intent = Intent(this, MainActivity::class.java).apply {
      action = Intent.ACTION_VIEW
      putExtra("initial_route", route)
      if (startScreenshot) {
        putExtra("start_screenshot", true)
      }
      addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
    }
    startActivity(intent)
  }

  private fun rounded(color: Int, radius: Float): GradientDrawable {
    return GradientDrawable().apply {
      shape = GradientDrawable.RECTANGLE
      setColor(color)
      cornerRadius = radius
    }
  }

  private fun roundedWithStroke(color: Int, strokeColor: Int, radius: Float): GradientDrawable {
    return GradientDrawable().apply {
      shape = GradientDrawable.RECTANGLE
      setColor(color)
      cornerRadius = radius
      setStroke(dp(1), strokeColor)
    }
  }

  private fun circleBg(color: Int): GradientDrawable {
    return GradientDrawable().apply {
      shape = GradientDrawable.OVAL
      setColor(color)
    }
  }

  private fun focusPrompt() {
    val input = promptInput ?: return
    Handler(Looper.getMainLooper()).postDelayed(
      {
        input.requestFocus()
        val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager
        imm.showSoftInput(input, InputMethodManager.SHOW_IMPLICIT)
      },
      180,
    )
  }

  private fun hideKeyboard() {
    val input = promptInput ?: return
    val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager
    imm.hideSoftInputFromWindow(input.windowToken, 0)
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
    startActivity(intent)
  }

  private fun overlayType(): Int {
    return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
    } else {
      @Suppress("DEPRECATION")
      WindowManager.LayoutParams.TYPE_PHONE
    }
  }

  private fun normalize(value: String): String {
    return value
      .lowercase(Locale.ROOT)
      .replace('і', 'i')
      .replace('ї', 'i')
      .replace('є', 'e')
      .replace('ё', 'е')
      .trim()
  }

  private fun dp(value: Int): Int {
    return (value * resources.displayMetrics.density).roundToInt()
  }
}
