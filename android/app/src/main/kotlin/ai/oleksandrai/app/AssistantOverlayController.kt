package ai.oleksandrai.app

import android.Manifest
import android.animation.ValueAnimator
import android.annotation.SuppressLint
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.speech.tts.TextToSpeech
import android.text.InputType
import android.text.TextUtils
import android.view.Gravity
import android.view.View
import android.view.animation.LinearInterpolator
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import androidx.core.content.ContextCompat
import org.json.JSONArray
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.util.Locale
import java.util.concurrent.Executors
import kotlin.math.PI
import kotlin.math.acos
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

class AssistantOverlayController(
  private val context: Context,
  private val onDismiss: () -> Unit,
) {
  private var rootView: FrameLayout? = null
  private var promptContainer: LinearLayout? = null
  private var voiceSheetContainer: LinearLayout? = null
  private var promptInput: EditText? = null
  private var responseContainer: LinearLayout? = null
  private var responseScrollView: ScrollView? = null
  private var responseTextView: TextView? = null
  private var voiceSphereView: DotSphereOverlayView? = null
  private var voiceStatusText: TextView? = null
  private var voiceSubtitleText: TextView? = null
  private var voiceMicButton: TextView? = null

  private val mainHandler = Handler(Looper.getMainLooper())
  private val executor = Executors.newSingleThreadExecutor()

  private var speechRecognizer: SpeechRecognizer? = null
  private var tts: TextToSpeech? = null
  private var ttsReady = false
  private var isVoiceMode = false
  private var isListening = false
  private var destroyed = false

  private fun isNightMode(): Boolean {
    val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
    val themeRaw = prefs.getString("flutter.theme", null)
    if (themeRaw == "dark") return true
    if (themeRaw == "light") return false
    val darkFlag = prefs.all["flutter.darkTheme"]
    if (darkFlag is Boolean) return darkFlag
    val nightMask = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
    return nightMask == Configuration.UI_MODE_NIGHT_YES
  }

  private fun resolveLanguage(): String {
    val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
    val saved = prefs.getString("flutter.language", null)?.trim()?.lowercase(Locale.ROOT)
    return if (saved == "uk" || saved == "en" || saved == "sk") saved else "uk"
  }

  private fun tr(key: String): String {
    val lang = resolveLanguage()
    return when (key) {
      "hint" -> when (lang) {
        "en" -> "Ask OleksandrAi..."
        "sk" -> "Opýtajte sa OleksandrAi..."
        else -> "Запитати OleksandrAi..."
      }
      "thinking" -> when (lang) {
        "en" -> "Thinking..."
        "sk" -> "Premýšľam..."
        else -> "Думаю..."
      }
      "listening" -> when (lang) {
        "en" -> "Listening..."
        "sk" -> "Počúvam..."
        else -> "Слухаю..."
      }
      "speaking" -> when (lang) {
        "en" -> "Speaking..."
        "sk" -> "Hovorím..."
        else -> "Говорю..."
      }
      "tap_mic" -> when (lang) {
        "en" -> "Tap mic to speak"
        "sk" -> "Klepnite na mikrofón"
        else -> "Натисніть мікрофон"
      }
      "open_chat" -> when (lang) {
        "en" -> "Open chat"
        "sk" -> "Otvoriť chat"
        else -> "У чат"
      }
      "full_voice" -> when (lang) {
        "en" -> "Full screen"
        "sk" -> "Celá obrazovka"
        else -> "На весь екран"
      }
      "copied" -> when (lang) {
        "en" -> "Copied"
        "sk" -> "Skopírované"
        else -> "Скопійовано"
      }
      "no_key" -> when (lang) {
        "en" -> "Open OleksandrAi once to finish setup."
        "sk" -> "Otvorte OleksandrAi pre dokončenie nastavenia."
        else -> "Відкрийте OleksandrAi для завершення налаштування."
      }
      "no_mic_perm" -> when (lang) {
        "en" -> "Allow microphone permission in OleksandrAi."
        "sk" -> "Povoľte mikrofón v aplikácii OleksandrAi."
        else -> "Надайте дозвіл на мікрофон у додатку OleksandrAi."
      }
      "voice_subtitle_default" -> when (lang) {
        "en" -> "Ask anything hands-free over any app"
        "sk" -> "Opýtajte sa čokoľvek ponad ľubovoľnú aplikáciu"
        else -> "Запитайте будь-що поверх інших додатків"
      }
      else -> key
    }
  }

  private fun resolveGeminiApiKey(): String {
    try {
      val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
      val rawKeys = prefs.getString("flutter.oa_api_keys_v1", null)
      if (!rawKeys.isNullOrBlank()) {
        val json = JSONObject(rawKeys)
        val saved = json.optString("gemini", "").trim()
        if (saved.isNotEmpty()) return saved
      }
    } catch (_: Throwable) {
    }
    return ""
  }

  @SuppressLint("ClickableViewAccessibility")
  fun buildView(startVoice: Boolean = false): View {
    val dark = isNightMode()
    val panelBg = if (dark) Color.parseColor("#18181B") else Color.parseColor("#FFFFFF")
    val sheetBg = if (dark) Color.parseColor("#09090B") else Color.parseColor("#FFFFFF")
    val panelBorder = if (dark) Color.parseColor("#27272A") else Color.parseColor("#E4E4E7")
    val textPrimary = if (dark) Color.WHITE else Color.parseColor("#09090B")
    val textMuted = if (dark) Color.parseColor("#A1A1AA") else Color.parseColor("#71717A")
    val chipBg = if (dark) Color.parseColor("#27272A") else Color.parseColor("#F4F4F5")
    val sendBg = if (dark) Color.WHITE else Color.parseColor("#18181B")
    val sendFg = if (dark) Color.parseColor("#09090B") else Color.WHITE

    val root = FrameLayout(context).apply {
      setBackgroundColor(Color.argb(122, 0, 0, 0))
      setOnClickListener { onDismiss() }
    }
    rootView = root

    // 1. Borderless Premium Floating PromptBar Container
    val contentContainer = LinearLayout(context).apply {
      orientation = LinearLayout.VERTICAL
      gravity = Gravity.BOTTOM
      setBackgroundColor(Color.TRANSPARENT)
      setPadding(dp(14), dp(36), dp(14), dp(20))
      setOnClickListener { /* Consume clicks inside cards */ }
    }
    promptContainer = contentContainer

    responseContainer = LinearLayout(context).apply {
      orientation = LinearLayout.VERTICAL
      background = roundedWithStroke(panelBg, panelBorder, dp(24).toFloat())
      elevation = dp(12).toFloat()
      setPadding(dp(16), dp(14), dp(16), dp(14))
      visibility = View.GONE
    }

    val responseHeader = LinearLayout(context).apply {
      orientation = LinearLayout.HORIZONTAL
      gravity = Gravity.CENTER_VERTICAL
    }
    responseHeader.addView(
      TextView(context).apply {
        text = "OleksandrAi"
        textSize = 15f
        setTypeface(null, Typeface.BOLD)
        setTextColor(textPrimary)
      },
      LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f),
    )

    val copyBtn = TextView(context).apply {
      text = "⎘"
      textSize = 15f
      setTextColor(textPrimary)
      gravity = Gravity.CENTER
      background = circleBg(chipBg)
      setOnClickListener {
        val txt = responseTextView?.text?.toString().orEmpty()
        if (txt.isNotBlank()) {
          val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
          cm.setPrimaryClip(ClipData.newPlainText("OleksandrAi", txt))
          Toast.makeText(context, tr("copied"), Toast.LENGTH_SHORT).show()
        }
      }
    }
    responseHeader.addView(
      copyBtn,
      LinearLayout.LayoutParams(dp(34), dp(34)).apply { rightMargin = dp(6) },
    )

    val openChatPill = TextView(context).apply {
      text = tr("open_chat")
      textSize = 12f
      setTypeface(null, Typeface.BOLD)
      setTextColor(sendFg)
      gravity = Gravity.CENTER
      background = rounded(sendBg, dp(999).toFloat())
      setPadding(dp(12), dp(6), dp(12), dp(6))
      setOnClickListener {
        openRoute("/chat")
        onDismiss()
      }
    }
    responseHeader.addView(
      openChatPill,
      LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, dp(34)).apply {
        rightMargin = dp(6)
      },
    )

    val collapseButton = TextView(context).apply {
      text = "✕"
      textSize = 14f
      setTextColor(textPrimary)
      gravity = Gravity.CENTER
      background = circleBg(chipBg)
      setOnClickListener { collapseOverlay() }
    }
    responseHeader.addView(collapseButton, LinearLayout.LayoutParams(dp(34), dp(34)))
    responseContainer?.addView(responseHeader)

    val maxResponseHeight = (context.resources.displayMetrics.heightPixels * 0.42f).roundToInt()
    responseScrollView = object : ScrollView(context) {
      override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val cappedHeightSpec = MeasureSpec.makeMeasureSpec(maxResponseHeight, MeasureSpec.AT_MOST)
        super.onMeasure(widthMeasureSpec, cappedHeightSpec)
      }
    }.apply {
      isVerticalScrollBarEnabled = true
    }
    responseTextView = TextView(context).apply {
      text = tr("thinking")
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
        LinearLayout.LayoutParams.WRAP_CONTENT,
      ).apply { topMargin = dp(10) },
    )

    contentContainer.addView(
      responseContainer,
      LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT,
        LinearLayout.LayoutParams.WRAP_CONTENT,
      ).apply { bottomMargin = dp(10) },
    )

    // Borderless 28dp rounded floating pill matching PromptBar
    val promptPanel = LinearLayout(context).apply {
      orientation = LinearLayout.VERTICAL
      background = roundedWithStroke(panelBg, panelBorder, dp(28).toFloat())
      elevation = dp(16).toFloat()
      setPadding(dp(16), dp(14), dp(12), dp(10))
    }

    promptInput = EditText(context).apply {
      hint = tr("hint")
      setHintTextColor(textMuted)
      setTextColor(textPrimary)
      textSize = 16f
      background = null
      setBackgroundColor(Color.TRANSPARENT)
      setPadding(dp(4), dp(2), dp(4), dp(8))
      minLines = 1
      maxLines = 4
      isSingleLine = false
      inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE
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
        LinearLayout.LayoutParams.WRAP_CONTENT,
      ),
    )

    val actionsRow = LinearLayout(context).apply {
      orientation = LinearLayout.HORIZONTAL
      gravity = Gravity.CENTER_VERTICAL
      setPadding(0, dp(2), 0, 0)
    }

    actionsRow.addView(createCircleAction("+", chipBg, textPrimary, 19f) {
      openRoute("/chat", startScreenshot = true)
      onDismiss()
    })
    actionsRow.addView(createCircleAction("●", chipBg, textPrimary, 13f) {
      showVoiceMode()
    })
    actionsRow.addView(createCircleAction("✕", chipBg, textPrimary, 14f) {
      onDismiss()
    })

    actionsRow.addView(View(context), LinearLayout.LayoutParams(0, 1, 1f))

    val submitButton = TextView(context).apply {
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
        LinearLayout.LayoutParams.WRAP_CONTENT,
      ),
    )

    contentContainer.addView(
      promptPanel,
      LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT,
        LinearLayout.LayoutParams.WRAP_CONTENT,
      ),
    )

    root.addView(
      contentContainer,
      FrameLayout.LayoutParams(
        FrameLayout.LayoutParams.MATCH_PARENT,
        FrameLayout.LayoutParams.WRAP_CONTENT,
        Gravity.BOTTOM,
      ),
    )

    // 2. Half-Screen Floating Voice Mode Overlay (bottom ~50% height, no outer rings)
    val sheetHeight = (context.resources.displayMetrics.heightPixels * 0.48f).roundToInt()
    val voiceSheet = LinearLayout(context).apply {
      orientation = LinearLayout.VERTICAL
      gravity = Gravity.CENTER_HORIZONTAL
      background = roundedTopWithStroke(sheetBg, panelBorder, dp(28).toFloat())
      elevation = dp(18).toFloat()
      setPadding(dp(20), dp(12), dp(20), dp(24))
      minimumHeight = sheetHeight
      visibility = View.GONE
      setOnClickListener { /* Consume clicks inside sheet */ }
    }
    voiceSheetContainer = voiceSheet

    // Handle bar
    voiceSheet.addView(
      View(context).apply {
        background = rounded(panelBorder, dp(999).toFloat())
      },
      LinearLayout.LayoutParams(dp(38), dp(4)).apply { bottomMargin = dp(14) },
    )

    // Top row: brand + Full-screen voice button + close
    val voiceHeader = LinearLayout(context).apply {
      orientation = LinearLayout.HORIZONTAL
      gravity = Gravity.CENTER_VERTICAL
    }
    voiceStatusText = TextView(context).apply {
      text = "OleksandrAi"
      textSize = 15f
      setTypeface(null, Typeface.BOLD)
      setTextColor(textPrimary)
    }
    voiceHeader.addView(
      voiceStatusText,
      LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f),
    )

    val fullVoiceBtn = TextView(context).apply {
      text = tr("full_voice")
      textSize = 12f
      setTypeface(null, Typeface.BOLD)
      setTextColor(textPrimary)
      gravity = Gravity.CENTER
      background = roundedWithStroke(chipBg, panelBorder, dp(999).toFloat())
      setPadding(dp(12), dp(6), dp(12), dp(6))
      setOnClickListener {
        stopVoiceSession()
        openRoute("/voice")
        onDismiss()
      }
    }
    voiceHeader.addView(
      fullVoiceBtn,
      LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, dp(34)).apply {
        rightMargin = dp(8)
      },
    )

    val voiceCloseTop = TextView(context).apply {
      text = "✕"
      textSize = 14f
      setTextColor(textPrimary)
      gravity = Gravity.CENTER
      background = circleBg(chipBg)
      setOnClickListener { onDismiss() }
    }
    voiceHeader.addView(voiceCloseTop, LinearLayout.LayoutParams(dp(34), dp(34)))
    voiceSheet.addView(
      voiceHeader,
      LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT,
        LinearLayout.LayoutParams.WRAP_CONTENT,
      ),
    )

    // Pure Dot-Sphere View (NO outer stroke rings)
    val sphereSize = dp(164)
    voiceSphereView = DotSphereOverlayView(context, dark)
    voiceSheet.addView(
      voiceSphereView,
      LinearLayout.LayoutParams(sphereSize, sphereSize).apply {
        topMargin = dp(10)
        bottomMargin = dp(8)
      },
    )

    // Live subtitle line
    voiceSubtitleText = TextView(context).apply {
      text = tr("voice_subtitle_default")
      textSize = 15f
      setTextColor(textMuted)
      gravity = Gravity.CENTER
      maxLines = 2
      ellipsize = TextUtils.TruncateAt.END
      setPadding(dp(8), 0, dp(8), 0)
    }
    voiceSheet.addView(
      voiceSubtitleText,
      LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT,
        LinearLayout.LayoutParams.WRAP_CONTENT,
      ).apply { bottomMargin = dp(18) },
    )

    // Bottom voice controls row
    val voiceControls = LinearLayout(context).apply {
      orientation = LinearLayout.HORIZONTAL
      gravity = Gravity.CENTER
    }

    val switchToTextBtn = TextView(context).apply {
      text = "⌨"
      textSize = 18f
      setTextColor(textPrimary)
      gravity = Gravity.CENTER
      background = circleBg(chipBg)
      setOnClickListener { showPromptMode() }
    }
    voiceControls.addView(
      switchToTextBtn,
      LinearLayout.LayoutParams(dp(48), dp(48)).apply { rightMargin = dp(18) },
    )

    voiceMicButton = TextView(context).apply {
      text = "●"
      textSize = 20f
      setTextColor(sendFg)
      gravity = Gravity.CENTER
      background = circleBg(sendBg)
      setOnClickListener { toggleVoiceListening() }
    }
    voiceControls.addView(
      voiceMicButton,
      LinearLayout.LayoutParams(dp(60), dp(60)).apply { rightMargin = dp(18) },
    )

    val voiceEndBtn = TextView(context).apply {
      text = "✕"
      textSize = 18f
      setTextColor(Color.WHITE)
      gravity = Gravity.CENTER
      background = circleBg(Color.parseColor("#DC2626"))
      setOnClickListener { onDismiss() }
    }
    voiceControls.addView(voiceEndBtn, LinearLayout.LayoutParams(dp(48), dp(48)))

    voiceSheet.addView(
      voiceControls,
      LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.WRAP_CONTENT,
        LinearLayout.LayoutParams.WRAP_CONTENT,
      ),
    )

    root.addView(
      voiceSheet,
      FrameLayout.LayoutParams(
        FrameLayout.LayoutParams.MATCH_PARENT,
        FrameLayout.LayoutParams.WRAP_CONTENT,
        Gravity.BOTTOM,
      ),
    )

    if (startVoice) {
      showVoiceMode()
    } else {
      showPromptMode()
    }

    return root
  }

  fun showPromptMode() {
    isVoiceMode = false
    stopVoiceSession()
    voiceSphereView?.stop()
    voiceSheetContainer?.visibility = View.GONE
    promptContainer?.visibility = View.VISIBLE
    focusPrompt()
  }

  fun showVoiceMode() {
    isVoiceMode = true
    hideKeyboard()
    promptContainer?.visibility = View.GONE
    voiceSheetContainer?.visibility = View.VISIBLE
    voiceSphereView?.start()
    voiceSphereView?.setMode(DotSphereOverlayView.Mode.IDLE)
    voiceStatusText?.text = tr("tap_mic")
    initTtsIfNeeded()
    startVoiceListening()
  }

  private fun initTtsIfNeeded() {
    if (tts != null) return
    tts = TextToSpeech(context) { status ->
      if (destroyed) return@TextToSpeech
      ttsReady = status == TextToSpeech.SUCCESS
      if (ttsReady) {
        val locale = when (resolveLanguage()) {
          "en" -> Locale.US
          "sk" -> Locale("sk", "SK")
          else -> Locale("uk", "UA")
        }
        tts?.language = locale
      }
    }
  }

  private fun toggleVoiceListening() {
    if (isListening) {
      stopVoiceListening()
    } else {
      tts?.stop()
      startVoiceListening()
    }
  }

  private fun startVoiceListening() {
    if (!isVoiceMode || destroyed) return
    val hasMic = ContextCompat.checkSelfPermission(
      context,
      Manifest.permission.RECORD_AUDIO,
    ) == PackageManager.PERMISSION_GRANTED
    if (!hasMic || !SpeechRecognizer.isRecognitionAvailable(context)) {
      voiceStatusText?.text = tr("tap_mic")
      voiceSubtitleText?.text = tr("no_mic_perm")
      voiceSphereView?.setMode(DotSphereOverlayView.Mode.IDLE)
      return
    }

    stopVoiceListening()
    try {
      val recognizer = SpeechRecognizer.createSpeechRecognizer(context)
      speechRecognizer = recognizer
      recognizer.setRecognitionListener(object : RecognitionListener {
        override fun onReadyForSpeech(params: Bundle?) {
          isListening = true
          voiceStatusText?.text = tr("listening")
          voiceSphereView?.setMode(DotSphereOverlayView.Mode.LISTENING)
          voiceMicButton?.background = circleBg(Color.parseColor("#2563EB"))
          voiceMicButton?.setTextColor(Color.WHITE)
        }

        override fun onBeginningOfSpeech() {}

        override fun onRmsChanged(rmsdB: Float) {
          val normalized = ((rmsdB + 2f) / 12f).coerceIn(0f, 1f)
          voiceSphereView?.setAudioLevel(normalized)
        }

        override fun onBufferReceived(buffer: ByteArray?) {}

        override fun onEndOfSpeech() {
          isListening = false
          resetMicButtonColor()
        }

        override fun onError(error: Int) {
          isListening = false
          resetMicButtonColor()
          if (isVoiceMode && !destroyed) {
            voiceStatusText?.text = tr("tap_mic")
            voiceSphereView?.setMode(DotSphereOverlayView.Mode.IDLE)
            voiceSphereView?.setAudioLevel(0f)
          }
        }

        override fun onResults(results: Bundle?) {
          isListening = false
          resetMicButtonColor()
          val spoken = results
            ?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
            ?.firstOrNull()
            ?.trim()
            .orEmpty()
          if (spoken.isNotEmpty()) {
            handleVoiceQuery(spoken)
          } else {
            voiceStatusText?.text = tr("tap_mic")
            voiceSphereView?.setMode(DotSphereOverlayView.Mode.IDLE)
          }
        }

        override fun onPartialResults(partialResults: Bundle?) {
          val partial = partialResults
            ?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
            ?.firstOrNull()
            ?.trim()
            .orEmpty()
          if (partial.isNotEmpty()) {
            voiceSubtitleText?.text = partial
          }
        }

        override fun onEvent(eventType: Int, params: Bundle?) {}
      })

      val langTag = when (resolveLanguage()) {
        "en" -> "en-US"
        "sk" -> "sk-SK"
        else -> "uk-UA"
      }
      val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
        putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
        putExtra(RecognizerIntent.EXTRA_LANGUAGE, langTag)
        putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
      }
      recognizer.startListening(intent)
    } catch (_: Throwable) {
      isListening = false
      resetMicButtonColor()
      voiceStatusText?.text = tr("tap_mic")
      voiceSphereView?.setMode(DotSphereOverlayView.Mode.IDLE)
    }
  }

  private fun handleVoiceQuery(query: String) {
    voiceSubtitleText?.text = query
    if (openRequestedApp(query)) {
      onDismiss()
      return
    }
    voiceStatusText?.text = tr("thinking")
    voiceSphereView?.setMode(DotSphereOverlayView.Mode.THINKING)
    voiceSphereView?.setAudioLevel(0.35f)

    val key = resolveGeminiApiKey()
    if (key.isEmpty()) {
      voiceStatusText?.text = tr("tap_mic")
      voiceSubtitleText?.text = tr("no_key")
      voiceSphereView?.setMode(DotSphereOverlayView.Mode.IDLE)
      return
    }

    executor.execute {
      val reply = fetchGeminiReply(query, key)
      mainHandler.post {
        if (destroyed || !isVoiceMode) return@post
        voiceSubtitleText?.text = reply
        voiceStatusText?.text = tr("speaking")
        voiceSphereView?.setMode(DotSphereOverlayView.Mode.SPEAKING)
        voiceSphereView?.setAudioLevel(0.75f)
        if (ttsReady) {
          val speakText = preprocessForTts(reply)
          tts?.speak(speakText, TextToSpeech.QUEUE_FLUSH, null, "oa_overlay_reply")
        }
        mainHandler.postDelayed({
          if (!destroyed && isVoiceMode && !isListening) {
            voiceStatusText?.text = tr("tap_mic")
            voiceSphereView?.setMode(DotSphereOverlayView.Mode.IDLE)
            voiceSphereView?.setAudioLevel(0f)
          }
        }, 4000)
      }
    }
  }

  private fun preprocessForTts(text: String): String {
    val lang = resolveLanguage()
    val brand = if (lang == "uk" || lang == "sk") "Олександр Ей Ай" else "Oleksandr A I"
    return text
      .replace(Regex("OleksandrAi", RegexOption.IGNORE_CASE), brand)
      .replace(Regex("[*_#`]+"), "")
      .trim()
  }

  private fun resetMicButtonColor() {
    val dark = isNightMode()
    val sendBg = if (dark) Color.WHITE else Color.parseColor("#18181B")
    val sendFg = if (dark) Color.parseColor("#09090B") else Color.WHITE
    voiceMicButton?.background = circleBg(sendBg)
    voiceMicButton?.setTextColor(sendFg)
  }

  private fun stopVoiceListening() {
    isListening = false
    resetMicButtonColor()
    try {
      speechRecognizer?.stopListening()
      speechRecognizer?.cancel()
      speechRecognizer?.destroy()
    } catch (_: Throwable) {
    }
    speechRecognizer = null
  }

  private fun stopVoiceSession() {
    stopVoiceListening()
    try {
      tts?.stop()
    } catch (_: Throwable) {
    }
  }

  private fun createCircleAction(
    label: String,
    bgColor: Int,
    fgColor: Int,
    sizeSp: Float,
    onClick: () -> Unit,
  ): TextView {
    return TextView(context).apply {
      text = label
      textSize = sizeSp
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
    responseContainer?.visibility = View.GONE
    promptInput?.text?.clear()
    focusPrompt()
  }

  private fun expandOverlay() {
    responseContainer?.visibility = View.VISIBLE
  }

  private fun submitPrompt() {
    val raw = promptInput?.text?.toString()?.trim().orEmpty()
    if (raw.isEmpty()) {
      showVoiceMode()
      return
    }
    if (openRequestedApp(raw)) {
      promptInput?.text?.clear()
      hideKeyboard()
      onDismiss()
      return
    }
    showResponseInOverlay(raw)
    promptInput?.text?.clear()
    hideKeyboard()
  }

  private fun showResponseInOverlay(prompt: String) {
    expandOverlay()
    val key = resolveGeminiApiKey()
    if (key.isEmpty()) {
      responseTextView?.text = tr("no_key")
      return
    }
    responseTextView?.text = tr("thinking")

    executor.execute {
      val reply = fetchGeminiReply(prompt, key)
      mainHandler.post {
        if (destroyed) return@post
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
    return "Не вдалося отримати відповідь ($lastError)."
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
    val apps = context.packageManager.queryIntentActivities(queryIntent, 0)
    val match = apps.firstOrNull { info ->
      val label = normalize(info.loadLabel(context.packageManager).toString())
      val packageName = normalize(info.activityInfo.packageName)
      label == target ||
        label.contains(target) ||
        target.contains(label) ||
        packageName.contains(target)
    } ?: return false

    val launchIntent =
      context.packageManager.getLaunchIntentForPackage(match.activityInfo.packageName)
        ?: Intent(Intent.ACTION_MAIN).apply {
          addCategory(Intent.CATEGORY_LAUNCHER)
          setClassName(match.activityInfo.packageName, match.activityInfo.name)
        }
    return try {
      launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
      context.startActivity(launchIntent)
      true
    } catch (_: Throwable) {
      false
    }
  }

  private fun openRoute(route: String, startScreenshot: Boolean = false) {
    val intent = Intent(context, MainActivity::class.java).apply {
      action = Intent.ACTION_VIEW
      putExtra("initial_route", route)
      if (startScreenshot) {
        putExtra("start_screenshot", true)
      }
      addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
    }
    try {
      context.startActivity(intent)
    } catch (_: Throwable) {
    }
  }

  fun focusPrompt() {
    val input = promptInput ?: return
    mainHandler.postDelayed(
      {
        if (destroyed || isVoiceMode) return@postDelayed
        input.requestFocus()
        val imm = context.getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
        imm?.showSoftInput(input, InputMethodManager.SHOW_IMPLICIT)
      },
      180,
    )
  }

  fun hideKeyboard() {
    val input = promptInput ?: return
    val imm = context.getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
    imm?.hideSoftInputFromWindow(input.windowToken, 0)
  }

  fun destroy() {
    destroyed = true
    stopVoiceSession()
    voiceSphereView?.stop()
    try {
      tts?.shutdown()
    } catch (_: Throwable) {
    }
    tts = null
    hideKeyboard()
    mainHandler.removeCallbacksAndMessages(null)
    executor.shutdownNow()
    rootView = null
    promptContainer = null
    voiceSheetContainer = null
    promptInput = null
    responseContainer = null
    responseScrollView = null
    responseTextView = null
    voiceSphereView = null
    voiceStatusText = null
    voiceSubtitleText = null
    voiceMicButton = null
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

  private fun roundedTopWithStroke(color: Int, strokeColor: Int, radius: Float): GradientDrawable {
    return GradientDrawable().apply {
      shape = GradientDrawable.RECTANGLE
      setColor(color)
      cornerRadii = floatArrayOf(radius, radius, radius, radius, 0f, 0f, 0f, 0f)
      setStroke(dp(1), strokeColor)
    }
  }

  private fun circleBg(color: Int): GradientDrawable {
    return GradientDrawable().apply {
      shape = GradientDrawable.OVAL
      setColor(color)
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
    return (value * context.resources.displayMetrics.density).roundToInt()
  }
}

/**
 * Pure floating 3D Fibonacci Dot-Sphere view with NO outer stroke rings.
 */
private class DotSphereOverlayView(
  context: Context,
  private val isDark: Boolean,
) : View(context) {
  enum class Mode { IDLE, LISTENING, THINKING, SPEAKING }

  private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
  private val dotCount = 112
  private val points = ArrayList<FloatArray>(dotCount)
  private var phase = 0f
  private var audioLevel = 0f
  private var mode = Mode.IDLE
  private var animator: ValueAnimator? = null

  init {
    val goldenAngle = PI * (3.0 - sqrt(5.0))
    for (i in 0 until dotCount) {
      val y = 1.0 - (i.toDouble() / (dotCount - 1)) * 2.0
      val r = sqrt((1.0 - y * y).coerceAtLeast(0.0))
      val theta = goldenAngle * i
      points.add(
        floatArrayOf(
          (cos(theta) * r).toFloat(),
          y.toFloat(),
          (sin(theta) * r).toFloat(),
        ),
      )
    }
  }

  fun setMode(next: Mode) {
    mode = next
  }

  fun setAudioLevel(level: Float) {
    audioLevel = level.coerceIn(0f, 1f)
  }

  fun start() {
    if (animator != null) return
    animator = ValueAnimator.ofFloat(0f, (PI * 2.0).toFloat()).apply {
      duration = 4200L
      repeatCount = ValueAnimator.INFINITE
      interpolator = LinearInterpolator()
      addUpdateListener { anim ->
        phase = anim.animatedValue as Float
        invalidate()
      }
      start()
    }
  }

  fun stop() {
    animator?.cancel()
    animator = null
  }

  override fun onDetachedFromWindow() {
    stop()
    super.onDetachedFromWindow()
  }

  override fun onDraw(canvas: Canvas) {
    super.onDraw(canvas)
    val cx = width * 0.5f
    val cy = height * 0.5f
    val baseRadius = (minOf(width, height) * 0.34f)
    val speedFactor = when (mode) {
      Mode.THINKING -> 1.8f
      Mode.SPEAKING -> 1.4f
      Mode.LISTENING -> 1.15f
      Mode.IDLE -> 0.8f
    }
    val rotY = phase * speedFactor
    val rotX = sin(phase * 0.7f) * 0.28f
    val cosY = cos(rotY)
    val sinY = sin(rotY)
    val cosX = cos(rotX)
    val sinX = sin(rotX)

    val accentColor = when (mode) {
      Mode.LISTENING -> Color.parseColor("#2563EB")
      Mode.THINKING -> Color.parseColor("#7C3AED")
      Mode.SPEAKING -> Color.parseColor("#0EA5E9")
      Mode.IDLE -> if (isDark) Color.WHITE else Color.parseColor("#18181B")
    }

    val morphAmp = when (mode) {
      Mode.SPEAKING -> 0.14f + audioLevel * 0.16f
      Mode.LISTENING -> 0.05f + audioLevel * 0.14f
      Mode.THINKING -> 0.09f
      Mode.IDLE -> 0.03f
    }

    for (p in points) {
      val wave = sin((p[1] * 4.5f + phase * 3f).toDouble()).toFloat() *
        cos((p[0] * 3.5f - phase * 2f).toDouble()).toFloat()
      val scale = 1f + wave * morphAmp
      val x0 = p[0] * scale
      val y0 = p[1] * scale
      val z0 = p[2] * scale

      val x1 = x0 * cosY - z0 * sinY
      val z1 = x0 * sinY + z0 * cosY
      val y2 = y0 * cosX - z1 * sinX
      val z2 = y0 * sinX + z1 * cosX

      val depth = ((z2 + 1.4f) / 2.8f).coerceIn(0f, 1f)
      val perspective = 2.6f / (2.6f - z2)
      val sx = cx + x1 * baseRadius * perspective
      val sy = cy + y2 * baseRadius * perspective
      val dotRadius = (1.6f + depth * 3.2f) * (1f + audioLevel * 0.25f) *
        resources.displayMetrics.density * 0.45f
      val alpha = (48 + (depth * 207f).roundToInt()).coerceIn(36, 255)

      paint.color = Color.argb(
        alpha,
        Color.red(accentColor),
        Color.green(accentColor),
        Color.blue(accentColor),
      )
      canvas.drawCircle(sx, sy, dotRadius, paint)
    }
  }
}
