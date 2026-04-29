package ai.oleksandrai.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

abstract class BaseLaunchWidgetProvider : AppWidgetProvider() {
  abstract val title: String
  abstract val route: String
  abstract val widgetKey: String
  abstract val defaultSubtitle: String
  abstract val layoutId: Int

  override fun onUpdate(
    context: Context,
    appWidgetManager: AppWidgetManager,
    appWidgetIds: IntArray,
  ) {
    appWidgetIds.forEach { widgetId ->
      val views = RemoteViews(context.packageName, layoutId)
      views.setTextViewText(R.id.widget_title, title)
      val subtitle = WidgetPayloadStore.readSubtitle(context, widgetKey) ?: defaultSubtitle
      views.setTextViewText(R.id.widget_subtitle, subtitle)

      val launchIntent = Intent(context, MainActivity::class.java).apply {
        action = Intent.ACTION_VIEW
        putExtra("initial_route", route)
        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
      }
      val pendingIntent = PendingIntent.getActivity(
        context,
        widgetId,
        launchIntent,
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
      )
      views.setOnClickPendingIntent(R.id.widget_root, pendingIntent)
      appWidgetManager.updateAppWidget(widgetId, views)
    }
  }

  fun refreshAll(context: Context) {
    val manager = AppWidgetManager.getInstance(context)
    val ids = manager.getAppWidgetIds(ComponentName(context, this::class.java))
    onUpdate(context, manager, ids)
  }
}
