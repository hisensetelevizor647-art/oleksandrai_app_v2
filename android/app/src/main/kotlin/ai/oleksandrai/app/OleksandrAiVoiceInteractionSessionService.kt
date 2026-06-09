package ai.oleksandrai.app

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.service.voice.VoiceInteractionService
import android.service.voice.VoiceInteractionSession
import android.service.voice.VoiceInteractionSessionService

class OleksandrAiVoiceInteractionService : VoiceInteractionService()

class OleksandrAiVoiceInteractionSessionService : VoiceInteractionSessionService() {
  override fun onNewSession(args: Bundle?): VoiceInteractionSession {
    return OleksandrAiVoiceInteractionSession(this)
  }
}

class OleksandrAiVoiceInteractionSession(
  private val appContext: Context,
) : VoiceInteractionSession(appContext) {
  override fun onShow(args: Bundle?, showFlags: Int) {
    super.onShow(args, showFlags)
    val intent = Intent(appContext, MainActivity::class.java).apply {
      action = Intent.ACTION_VIEW
      putExtra("initial_route", "/chat")
      addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
    }
    appContext.startActivity(intent)
    finish()
  }
}
