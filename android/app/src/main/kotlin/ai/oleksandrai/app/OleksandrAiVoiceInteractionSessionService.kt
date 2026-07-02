package ai.oleksandrai.app

import android.app.assist.AssistContent
import android.app.assist.AssistStructure
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.os.Build
import android.os.Bundle
import android.speech.RecognitionService
import android.speech.SpeechRecognizer
import android.service.voice.VoiceInteractionService
import android.service.voice.VoiceInteractionSession
import android.service.voice.VoiceInteractionSessionService
import android.view.View

class OleksandrAiVoiceInteractionService : VoiceInteractionService()

class OleksandrAiVoiceInteractionSessionService : VoiceInteractionSessionService() {
  override fun onNewSession(args: Bundle?): VoiceInteractionSession {
    return OleksandrAiVoiceInteractionSession(this)
  }
}

class OleksandrAiVoiceInteractionSession(
  private val appContext: Context,
) : VoiceInteractionSession(appContext) {
  private var hasAssistContext = false
  private var hasScreenshot = false

  override fun onShow(args: Bundle?, showFlags: Int) {
    super.onShow(args, showFlags)
    // Launch the overlay prompt service instead of showing the simple panel
    launchOverlayPromptService()
    finish()
  }

  override fun onCreateContentView(): View {
    // Return empty view since we're using OverlayPromptService
    return View(appContext)
  }

  override fun onHandleAssist(
    data: Bundle?,
    structure: AssistStructure?,
    content: AssistContent?,
  ) {
    super.onHandleAssist(data, structure, content)
    hasAssistContext = data != null || structure != null || content != null
  }

  override fun onHandleScreenshot(screenshot: Bitmap?) {
    super.onHandleScreenshot(screenshot)
    hasScreenshot = screenshot != null
  }

  private fun launchOverlayPromptService() {
    val intent = Intent(appContext, OverlayPromptService::class.java)
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      appContext.startForegroundService(intent)
    } else {
      appContext.startService(intent)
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
