package ai.oleksandrai.app

import android.content.Context

object WidgetPayloadStore {
  private const val PREFS_NAME = "oa_widget_payload_v1"
  private const val KEY_CHAT = "chat_subtitle"
  private const val KEY_WEATHER = "weather_subtitle"
  private const val KEY_REMINDERS = "reminders_subtitle"
  private const val KEY_HEALTH = "health_subtitle"

  fun readSubtitle(context: Context, widgetKey: String): String? {
    val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    val key = when (widgetKey) {
      "chat" -> KEY_CHAT
      "weather" -> KEY_WEATHER
      "reminders" -> KEY_REMINDERS
      "health" -> KEY_HEALTH
      else -> null
    } ?: return null
    return prefs.getString(key, null)
  }

  fun writeSubtitles(
    context: Context,
    chat: String?,
    weather: String?,
    reminders: String?,
    health: String?,
  ) {
    val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    prefs.edit().apply {
      if (!chat.isNullOrBlank()) putString(KEY_CHAT, chat.trim())
      if (!weather.isNullOrBlank()) putString(KEY_WEATHER, weather.trim())
      if (!reminders.isNullOrBlank()) putString(KEY_REMINDERS, reminders.trim())
      if (!health.isNullOrBlank()) putString(KEY_HEALTH, health.trim())
      apply()
    }
  }
}
