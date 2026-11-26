package ai.oleksandrai.app

import android.app.assist.AssistContent
import android.app.assist.AssistStructure
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.os.Bundle
import android.speech.RecognitionService
import android.speech.SpeechRecognizer
import android.service.voice.VoiceInteractionService
import android.service.voice.VoiceInteractionSession
import android.service.voice.VoiceInteractionSessionService
import android.view.View
import android.view.WindowManager

class OleksandrAiVoiceInteractionService : VoiceInteractionService()

class OleksandrAiVoiceInteractionSessionService : VoiceInteractionSessionService() {
  override fun onNewSession(args: Bundle?): VoiceInteractionSession {
    return OleksandrAiVoiceInteractionSession(this)
  }
}

class OleksandrAiVoiceInteractionSession(
  private val appContext: Context,
) : VoiceInteractionSession(appContext) {
  private var overlayController: AssistantOverlayController? = null

  override fun onCreateContentView(): View {
    overlayController?.destroy()
    val controller = AssistantOverlayController(
      context = appContext,
      onDismiss = {
        hide()
        finish()
      },
    )
    overlayController = controller
    return controller.buildView()
  }

  override fun onShow(args: Bundle?, showFlags: Int) {
    super.onShow(args, showFlags)
    try {
      window?.window?.setSoftInputMode(
        WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE or
          WindowManager.LayoutParams.SOFT_INPUT_STATE_VISIBLE,
      )
    } catch (_: Throwable) {
    }
    overlayController?.focusPrompt()
  }

  override fun onHide() {
    overlayController?.hideKeyboard()
    super.onHide()
  }

  override fun onDestroy() {
    overlayController?.destroy()
    overlayController = null
    super.onDestroy()
  }

  override fun onHandleAssist(
    data: Bundle?,
    structure: AssistStructure?,
    content: AssistContent?,
  ) {
    super.onHandleAssist(data, structure, content)
  }

  override fun onHandleScreenshot(screenshot: Bitmap?) {
    super.onHandleScreenshot(screenshot)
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
