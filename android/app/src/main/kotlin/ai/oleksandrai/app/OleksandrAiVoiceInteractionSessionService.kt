package ai.oleksandrai.app

import android.app.assist.AssistContent
import android.app.assist.AssistStructure
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.speech.RecognitionService
import android.speech.SpeechRecognizer
import android.service.voice.VoiceInteractionService
import android.service.voice.VoiceInteractionSession
import android.service.voice.VoiceInteractionSessionService
import android.text.InputType
import android.view.Gravity
import android.view.View
import android.view.inputmethod.InputMethodManager
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.TextView

class OleksandrAiVoiceInteractionService : VoiceInteractionService()

class OleksandrAiVoiceInteractionSessionService : VoiceInteractionSessionService() {
  override fun onNewSession(args: Bundle?): VoiceInteractionSession {
    return OleksandrAiVoiceInteractionSession(this)
  }
}

class OleksandrAiVoiceInteractionSession(
  private val appContext: Context,
) : VoiceInteractionSession(appContext) {
  private var promptInput: EditText? = null
  private var contextStatus: TextView? = null
  private var hasAssistContext = false
  private var hasScreenshot = false

  override fun onShow(args: Bundle?, showFlags: Int) {
    super.onShow(args, showFlags)
    promptInput?.requestFocus()
    promptInput?.post {
      val input = promptInput ?: return@post
      val inputManager = appContext.getSystemService(
        Context.INPUT_METHOD_SERVICE,
      ) as? InputMethodManager
      inputManager?.showSoftInput(input, InputMethodManager.SHOW_IMPLICIT)
    }
  }

  override fun onCreateContentView(): View {
    val panel = LinearLayout(appContext).apply {
      orientation = LinearLayout.VERTICAL
      setPadding(28, 16, 28, 24)
      gravity = Gravity.CENTER_HORIZONTAL
      background = roundedBackground(Color.WHITE, 36f)
      elevation = 18f
    }

    panel.addView(
      View(appContext).apply {
        background = roundedBackground(Color.rgb(154, 154, 154), 999f)
      },
      LinearLayout.LayoutParams(56, 6).apply {
        bottomMargin = 18
      },
    )

    contextStatus = TextView(appContext).apply {
      text = "OleksandrAi assistant"
      textSize = 15f
      setTextColor(Color.rgb(70, 70, 76))
      gravity = Gravity.CENTER
    }
    panel.addView(
      contextStatus,
      LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT,
        LinearLayout.LayoutParams.WRAP_CONTENT,
      ).apply {
        bottomMargin = 14
      },
    )

    promptInput = EditText(appContext).apply {
      hint = "Ask OleksandrAi"
      textSize = 22f
      minLines = 1
      maxLines = 4
      setSingleLine(false)
      inputType = InputType.TYPE_CLASS_TEXT or
        InputType.TYPE_TEXT_FLAG_MULTI_LINE or
        InputType.TYPE_TEXT_FLAG_CAP_SENTENCES
      setTextColor(Color.rgb(28, 28, 31))
      setHintTextColor(Color.rgb(118, 118, 124))
      background = null
    }
    panel.addView(
      promptInput,
      LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT,
        LinearLayout.LayoutParams.WRAP_CONTENT,
      ).apply {
        bottomMargin = 20
      },
    )

    // Expandable Menu
    val expandableMenu = LinearLayout(appContext).apply {
      orientation = LinearLayout.HORIZONTAL
      gravity = Gravity.CENTER_VERTICAL
      visibility = View.GONE
      setPadding(0, 6, 0, 14)
    }

    val menuItems = listOf(
      Pair("📷 Camera") { openMainAssistant(null, "/voice") },
      Pair("🖥️ Screen Analysis") { openMainAssistant(null, "/voice", startScreenshot = true) },
      Pair("💬 Chat") { openMainAssistant(null, "/chat") }
    )

    for ((label, onClick) in menuItems) {
      val itemBtn = TextView(appContext).apply {
        text = label
        textSize = 15f
        setTextColor(Color.rgb(33, 35, 38))
        setPadding(26, 16, 26, 16)
        background = roundedBackground(Color.rgb(238, 240, 245), 24f)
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
          rightMargin = 16
        }
      )
    }
    panel.addView(expandableMenu)

    val actions = LinearLayout(appContext).apply {
      orientation = LinearLayout.HORIZONTAL
      gravity = Gravity.CENTER_VERTICAL
    }

    var menuOpen = false
    actions.addView(
      assistantActionButton("+") {
        menuOpen = !menuOpen
        expandableMenu.visibility = if (menuOpen) View.VISIBLE else View.GONE
      },
    )
    actions.addView(View(appContext), LinearLayout.LayoutParams(0, 1, 1f))
    actions.addView(
      assistantActionButton("🎙") {
        openMainAssistant(null, "/voice")
      },
    )
    actions.addView(
      assistantActionButton("send") {
        openMainAssistant(promptInput?.text?.toString()?.trim())
      },
    )
    panel.addView(
      actions,
      LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT,
        LinearLayout.LayoutParams.WRAP_CONTENT,
      ),
    )

    updateContextStatus()
    return panel
  }

  override fun onHandleAssist(
    data: Bundle?,
    structure: AssistStructure?,
    content: AssistContent?,
  ) {
    super.onHandleAssist(data, structure, content)
    hasAssistContext = data != null || structure != null || content != null
    updateContextStatus()
  }

  override fun onHandleScreenshot(screenshot: Bitmap?) {
    super.onHandleScreenshot(screenshot)
    hasScreenshot = screenshot != null
    updateContextStatus()
  }

  private fun updateContextStatus() {
    contextStatus?.text = when {
      hasAssistContext && hasScreenshot -> "Screen context and screenshot ready"
      hasAssistContext -> "Screen context ready"
      hasScreenshot -> "Screenshot ready"
      else -> "OleksandrAi assistant"
    }
  }

  private fun openMainAssistant(prompt: String?, route: String? = null, startScreenshot: Boolean = false) {
    val intent = Intent(appContext, MainActivity::class.java).apply {
      action = Intent.ACTION_VIEW
      if (!route.isNullOrBlank()) {
        putExtra("initial_route", route)
      } else if (prompt.isNullOrBlank()) {
        putExtra("initial_route", "/chat")
      } else {
        putExtra("overlay_prompt", prompt)
      }
      if (startScreenshot) {
        putExtra("start_screenshot", true)
      }
      addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
    }
    appContext.startActivity(intent)
    finish()
  }

  private fun assistantActionButton(label: String, onClick: () -> Unit): TextView {
    return TextView(appContext).apply {
      text = label
      textSize = if (label.length > 1) 14f else 30f
      typeface = Typeface.DEFAULT_BOLD
      gravity = Gravity.CENTER
      setTextColor(Color.BLACK)
      minWidth = 68
      minHeight = 58
      background = roundedBackground(Color.rgb(244, 245, 248), 999f)
      setOnClickListener { onClick() }
    }
  }

  private fun roundedBackground(color: Int, radius: Float): GradientDrawable {
    return GradientDrawable().apply {
      shape = GradientDrawable.RECTANGLE
      setColor(color)
      cornerRadius = radius
    }
  }
}

class OleksandrAiRecognitionService : RecognitionService() {
  override fun onStartListening(recognizerIntent: Intent?, listener: Callback?) {
    listener?.error(SpeechRecognizer.ERROR_CLIENT)
  }

  override fun onCancel(listener: Callback?) = Unit

  override fun onStopListening(listener: Callback?) {
    listener?.endOfSpeech()
    listener?.error(SpeechRecognizer.ERROR_CLIENT)
  }
}
