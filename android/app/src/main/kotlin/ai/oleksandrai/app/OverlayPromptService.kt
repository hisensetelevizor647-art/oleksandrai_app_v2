package ai.oleksandrai.app

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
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
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.widget.Button
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.ImageButton
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import java.util.Locale
import kotlin.math.roundToInt

class OverlayPromptService : Service() {
  private lateinit var windowManager: WindowManager
  private var overlayView: View? = null
  private var layoutParams: WindowManager.LayoutParams? = null
  private var promptInput: EditText? = null
  private var responseContainer: LinearLayout? = null
  private var responseScrollView: ScrollView? = null
  private var isExpanded = false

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
    startForeground(NOTIFICATION_ID, createNotification())
    showOverlay()
    return START_NOT_STICKY
  }

  private fun createNotificationChannel() {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      val channel = NotificationChannel(
        CHANNEL_ID,
        "OleksandrAi Overlay",
        NotificationManager.IMPORTANCE_LOW
      ).apply {
        description = "Overlay prompt service for OleksandrAi assistant"
      }
      val manager = getSystemService(NotificationManager::class.java)
      manager.createNotificationChannel(channel)
    }
  }

  private fun createNotification(): Notification {
    return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      Notification.Builder(this, CHANNEL_ID)
        .setContentTitle("OleksandrAi")
        .setContentText("Overlay prompt active")
        .setSmallIcon(android.R.drawable.ic_dialog_info)
        .setPriority(Notification.PRIORITY_LOW)
        .build()
    } else {
      @Suppress("DEPRECATION")
      Notification.Builder(this)
        .setContentTitle("OleksandrAi")
        .setContentText("Overlay prompt active")
        .setSmallIcon(android.R.drawable.ic_dialog_info)
        .setPriority(Notification.PRIORITY_LOW)
        .build()
    }
  }

  override fun onDestroy() {
    hideKeyboard()
    overlayView?.let { view ->
      try {
        windowManager.removeView(view)
      } catch (_: Throwable) {
        // The view can already be detached when Android tears down the service.
      }
    }
    overlayView = null
    promptInput = null
    responseContainer = null
    responseScrollView = null
    super.onDestroy()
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
    val root = FrameLayout(this).apply {
      setBackgroundColor(Color.TRANSPARENT)
    }

    // Dim background when expanded
    val dimBackground = View(this).apply {
      setBackgroundColor(Color.argb(128, 0, 0, 0))
      visibility = View.GONE
      setOnClickListener { collapseOverlay() }
    }
    root.addView(dimBackground, FrameLayout.LayoutParams(
      FrameLayout.LayoutParams.MATCH_PARENT,
      FrameLayout.LayoutParams.MATCH_PARENT
    ))

    // Main content container
    val contentContainer = LinearLayout(this).apply {
      orientation = LinearLayout.VERTICAL
      gravity = Gravity.BOTTOM
      setBackgroundColor(Color.TRANSPARENT)
    }

    // Response area (hidden by default)
    responseContainer = LinearLayout(this).apply {
      orientation = LinearLayout.VERTICAL
      background = rounded(Color.WHITE, dp(24).toFloat())
      elevation = dp(8).toFloat()
      setPadding(dp(20), dp(20), dp(20), dp(20))
      visibility = View.GONE
    }

    // Response header
    val responseHeader = LinearLayout(this).apply {
      orientation = LinearLayout.HORIZONTAL
      gravity = Gravity.CENTER_VERTICAL
    }
    responseHeader.addView(
      TextView(this).apply {
        text = "Відповідь OleksandrAi"
        textSize = 18f
        setTypeface(null, Typeface.BOLD)
        setTextColor(Color.BLACK)
      },
      LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
    )
    val collapseButton = TextView(this).apply {
      text = "✕"
      textSize = 24f
      setTextColor(Color.GRAY)
      setPadding(dp(16), dp(8), dp(16), dp(8))
      setOnClickListener { collapseOverlay() }
    }
    responseHeader.addView(collapseButton)
    responseContainer?.addView(responseHeader)

    // Response content
    responseScrollView = ScrollView(this).apply {
      isVerticalScrollBarEnabled = true
    }
    val responseText = TextView(this).apply {
      text = "Ваш запит обробляється..."
      textSize = 16f
      setTextColor(Color.parseColor("#333333"))
      setLineSpacing(dp(4).toFloat(), 1.0f)
    }
    responseScrollView?.addView(responseText)
    responseContainer?.addView(
      responseScrollView,
      LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT,
        0,
        1f
      ).apply {
        topMargin = dp(16)
      }
    )

    // Open full app button
    val openAppButton = Button(this).apply {
      text = "Відкрити повноцінний додаток"
      setTextColor(Color.WHITE)
      setBackgroundColor(Color.parseColor("#6200EE"))
      setPadding(dp(20), dp(12), dp(20), dp(12))
      setOnClickListener { openRoute("/chat") }
    }
    responseContainer?.addView(
      openAppButton,
      LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT,
        LinearLayout.LayoutParams.WRAP_CONTENT
      ).apply {
        topMargin = dp(16)
      }
    )

    contentContainer.addView(
      responseContainer,
      LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT,
        0,
        1f
      ).apply {
        leftMargin = dp(16)
        rightMargin = dp(16)
        bottomMargin = dp(8)
      }
    )

    // Prompt panel (always visible at bottom)
    val promptPanel = LinearLayout(this).apply {
      orientation = LinearLayout.VERTICAL
      background = rounded(Color.WHITE, dp(28).toFloat())
      elevation = dp(12).toFloat()
      setPadding(dp(20), dp(16), dp(20), dp(16))
    }

    // Prompt input
    promptInput = EditText(this).apply {
      hint = "Запитати OleksandrAi..."
      setHintTextColor(Color.parseColor("#9E9E9E"))
      setTextColor(Color.BLACK)
      textSize = 18f
      background = rounded(Color.parseColor("#F5F5F5"), dp(20).toFloat())
      setPadding(dp(16), dp(12), dp(16), dp(12))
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

    // Action buttons row
    val actionsRow = LinearLayout(this).apply {
      orientation = LinearLayout.HORIZONTAL
      gravity = Gravity.CENTER_VERTICAL
      setPadding(0, dp(12), 0, 0)
    }

    // Screenshot button
    val screenshotButton = createActionButton("📷") {
      openRoute("/voice", startScreenshot = true)
    }
    actionsRow.addView(screenshotButton)

    // Camera button
    val cameraButton = createActionButton("�") {
      openRoute("/voice")
    }
    actionsRow.addView(cameraButton)

    // Voice button
    val voiceButton = createActionButton("🎙️") {
      openRoute("/voice")
    }
    actionsRow.addView(voiceButton)

    // Spacer
    actionsRow.addView(
      View(this),
      LinearLayout.LayoutParams(0, 1, 1f)
    )

    // Submit button
    val submitButton = Button(this).apply {
      text = "Надіслати"
      setTextColor(Color.WHITE)
      setBackgroundColor(Color.parseColor("#6200EE"))
      setPadding(dp(24), dp(12), dp(24), dp(12))
      textSize = 16f
      setTypeface(null, Typeface.BOLD)
      setOnClickListener { submitPrompt() }
    }
    actionsRow.addView(submitButton)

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
      ).apply {
        leftMargin = dp(16)
        rightMargin = dp(16)
        bottomMargin = dp(24)
      }
    )

    root.addView(contentContainer, FrameLayout.LayoutParams(
      FrameLayout.LayoutParams.MATCH_PARENT,
      FrameLayout.LayoutParams.MATCH_PARENT
    ))

    return root
  }

  private fun createActionButton(emoji: String, onClick: () -> Unit): ImageButton {
    return ImageButton(this).apply {
      text = emoji
      setBackgroundColor(Color.parseColor("#F5F5F5"))
      setPadding(dp(12), dp(12), dp(12), dp(12))
      scaleType = android.widget.ImageView.ScaleType.CENTER
      val params = LinearLayout.LayoutParams(dp(48), dp(48))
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
      return
    }
    if (openRequestedApp(raw)) {
      promptInput?.text?.clear()
      hideKeyboard()
      return
    }
    // Show response in overlay instead of redirecting to main app
    showResponseInOverlay(raw)
    promptInput?.text?.clear()
    hideKeyboard()
  }

  private fun showResponseInOverlay(prompt: String) {
    expandOverlay()
    val responseText = responseScrollView?.getChildAt(0) as? TextView
    responseText?.text = "Обробка запиту: $prompt\n\nВідповідь OleksandrAi буде відображена тут після інтеграції з API."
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

  private fun openChatPrompt(text: String) {
    val intent = Intent(this, MainActivity::class.java).apply {
      action = Intent.ACTION_VIEW
      putExtra("initial_route", "/chat")
      putExtra("overlay_prompt", text)
      addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
    }
    startActivity(intent)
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
