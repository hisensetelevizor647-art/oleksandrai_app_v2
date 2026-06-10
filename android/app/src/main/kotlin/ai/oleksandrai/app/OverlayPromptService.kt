package ai.oleksandrai.app

import android.annotation.SuppressLint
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
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import java.util.Locale
import kotlin.math.roundToInt

class OverlayPromptService : Service() {
  private lateinit var windowManager: WindowManager
  private var overlayView: View? = null
  private var layoutParams: WindowManager.LayoutParams? = null
  private var promptInput: EditText? = null

  override fun onBind(intent: Intent?): IBinder? = null

  override fun onCreate() {
    super.onCreate()
    windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
  }

  override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
    showOverlay()
    return START_STICKY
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
      WindowManager.LayoutParams.WRAP_CONTENT,
      overlayType(),
      WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
        WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
      PixelFormat.TRANSLUCENT,
    ).apply {
      gravity = Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL
      y = dp(14)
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
    val root = LinearLayout(this).apply {
      orientation = LinearLayout.VERTICAL
      gravity = Gravity.CENTER_HORIZONTAL
      setPadding(dp(16), 0, dp(16), dp(8))
    }

    val liveChip = LinearLayout(this).apply {
      orientation = LinearLayout.HORIZONTAL
      gravity = Gravity.CENTER_VERTICAL
      background = rounded(Color.rgb(249, 249, 253), dp(28).toFloat())
      elevation = dp(5).toFloat()
      setPadding(dp(18), dp(10), dp(18), dp(10))
      setOnClickListener { openRoute("/voice", startScreenshot = true) }
    }
    liveChip.addView(
      TextView(this).apply {
        text = "⎘"
        textSize = 20f
        setTextColor(Color.rgb(23, 27, 31))
        gravity = Gravity.CENTER
      },
      LinearLayout.LayoutParams(dp(30), dp(30)),
    )
    liveChip.addView(
      TextView(this).apply {
        text = "Поділитись екраном у режимі Live"
        textSize = 17f
        setTextColor(Color.rgb(33, 35, 38))
        includeFontPadding = false
      },
      LinearLayout.LayoutParams(
        0,
        LinearLayout.LayoutParams.WRAP_CONTENT,
        1f,
      ).apply {
        leftMargin = dp(8)
      },
    )
    root.addView(
      liveChip,
      LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT,
        LinearLayout.LayoutParams.WRAP_CONTENT,
      ).apply {
        leftMargin = dp(12)
        rightMargin = dp(96)
        bottomMargin = dp(12)
      },
    )

    val card = LinearLayout(this).apply {
      orientation = LinearLayout.VERTICAL
      background = rounded(Color.rgb(250, 250, 255), dp(32).toFloat())
      elevation = dp(7).toFloat()
      setPadding(dp(22), dp(8), dp(22), dp(16))
    }

    val dragHandle = View(this).apply {
      background = rounded(Color.rgb(132, 132, 138), dp(2).toFloat())
    }
    card.addView(
      dragHandle,
      LinearLayout.LayoutParams(dp(56), dp(4)).apply {
        gravity = Gravity.CENTER_HORIZONTAL
        bottomMargin = dp(8)
      },
    )

    promptInput = EditText(this).apply {
      hint = "Запитати OleksandrAi"
      setHintTextColor(Color.rgb(106, 108, 116))
      setTextColor(Color.rgb(24, 26, 30))
      textSize = 22f
      background = null
      minLines = 1
      maxLines = 4
      isSingleLine = false
      inputType =
        InputType.TYPE_CLASS_TEXT or
          InputType.TYPE_TEXT_FLAG_MULTI_LINE or
          InputType.TYPE_TEXT_FLAG_CAP_SENTENCES
      imeOptions = EditorInfo.IME_ACTION_SEND
      setPadding(0, dp(2), 0, dp(10))
      setOnEditorActionListener { _, actionId, _ ->
        if (actionId == EditorInfo.IME_ACTION_SEND) {
          submitPrompt()
          true
        } else {
          false
        }
      }
    }
    card.addView(
      promptInput,
      LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT,
        LinearLayout.LayoutParams.WRAP_CONTENT,
      ),
    )

    // Expandable menu
    val expandableMenu = LinearLayout(this).apply {
      orientation = LinearLayout.HORIZONTAL
      gravity = Gravity.CENTER_VERTICAL
      visibility = View.GONE
      setPadding(0, dp(6), 0, dp(10))
    }

    val menuItems = listOf(
      Pair("📷 Камера") { openRoute("/voice") },
      Pair("🖥️ Аналіз екрану") { openRoute("/voice", startScreenshot = true) },
      Pair("💬 Чат") { openRoute("/chat") }
    )

    for ((label, onClick) in menuItems) {
      val itemBtn = TextView(this).apply {
        text = label
        textSize = 15f
        setTextColor(Color.rgb(33, 35, 38))
        setPadding(dp(14), dp(8), dp(14), dp(8))
        background = rounded(Color.rgb(238, 240, 245), dp(18).toFloat())
        setOnClickListener {
          onClick()
          expandableMenu.visibility = View.GONE
        }
      }
      expandableMenu.addView(
        itemBtn,
        LinearLayout.LayoutParams(
          LinearLayout.LayoutParams.WRAP_CONTENT,
          LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply {
          rightMargin = dp(8)
        }
      )
    }
    card.addView(expandableMenu)

    val actions = LinearLayout(this).apply {
      orientation = LinearLayout.HORIZONTAL
      gravity = Gravity.CENTER_VERTICAL
    }

    var menuOpen = false
    val plusButton = actionTextButton("+", 32f) {
      menuOpen = !menuOpen
      expandableMenu.visibility = if (menuOpen) View.VISIBLE else View.GONE
    }
    actions.addView(
      plusButton,
      LinearLayout.LayoutParams(dp(52), dp(52)),
    )
    actions.addView(
      View(this),
      LinearLayout.LayoutParams(0, 1, 1f),
    )
    actions.addView(
      actionTextButton("🎙", 30f) { openRoute("/voice") },
      LinearLayout.LayoutParams(dp(52), dp(52)).apply {
        rightMargin = dp(10)
      },
    )
    actions.addView(
      actionTextButton("|||", 26f) { submitPrompt() },
      LinearLayout.LayoutParams(dp(58), dp(52)),
    )
    card.addView(
      actions,
      LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT,
        LinearLayout.LayoutParams.WRAP_CONTENT,
      ),
    )

    root.addView(
      card,
      LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT,
        LinearLayout.LayoutParams.WRAP_CONTENT,
      ),
    )

    val toolbar = LinearLayout(this).apply {
      orientation = LinearLayout.HORIZONTAL
      gravity = Gravity.CENTER
      setPadding(0, dp(12), 0, 0)
    }
    toolbar.addView(toolbarButton("☺") { focusPrompt() })
    toolbar.addView(toolbarButton("A⇄") { openRoute("/translator") })
    toolbar.addView(toolbarButton("▣") { openRoute("/widgets") })
    toolbar.addView(toolbarButton("⚙") { openRoute("/settings") })
    toolbar.addView(toolbarButton("…") { stopSelf() })
    root.addView(
      toolbar,
      LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT,
        LinearLayout.LayoutParams.WRAP_CONTENT,
      ),
    )

    attachDragHandler(dragHandle)
    return root
  }

  @SuppressLint("ClickableViewAccessibility")
  private fun attachDragHandler(handle: View) {
    handle.setOnTouchListener(
      object : View.OnTouchListener {
        private var downX = 0f
        private var downY = 0f
        private var startX = 0
        private var startY = 0

        override fun onTouch(view: View, event: MotionEvent): Boolean {
          val params = layoutParams ?: return false
          when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
              downX = event.rawX
              downY = event.rawY
              startX = params.x
              startY = params.y
              return true
            }

            MotionEvent.ACTION_MOVE -> {
              params.x = startX + (event.rawX - downX).roundToInt()
              params.y = (startY - (event.rawY - downY).roundToInt()).coerceAtLeast(0)
              overlayView?.let {
                try {
                  windowManager.updateViewLayout(it, params)
                } catch (_: Throwable) {
                  return false
                }
              }
              return true
            }
          }
          return false
        }
      },
    )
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
    openChatPrompt(raw)
    stopSelf()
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

  private fun actionTextButton(label: String, size: Float, onClick: () -> Unit): TextView {
    return TextView(this).apply {
      text = label
      textSize = size
      typeface = Typeface.DEFAULT
      setTextColor(Color.rgb(17, 20, 24))
      gravity = Gravity.CENTER
      includeFontPadding = false
      setOnClickListener { onClick() }
    }
  }

  private fun toolbarButton(label: String, onClick: () -> Unit): TextView {
    return TextView(this).apply {
      text = label
      textSize = 22f
      setTextColor(Color.rgb(27, 30, 35))
      gravity = Gravity.CENTER
      includeFontPadding = false
      background = rounded(Color.rgb(239, 240, 244), dp(24).toFloat())
      elevation = dp(2).toFloat()
      setOnClickListener { onClick() }
    }.also { button ->
      button.layoutParams = LinearLayout.LayoutParams(dp(48), dp(48)).apply {
        leftMargin = dp(10)
        rightMargin = dp(10)
      }
    }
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
