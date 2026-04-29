package ai.oleksandrai.app

class WeatherWidgetProvider : BaseLaunchWidgetProvider() {
  override val title: String = "Weather"
  override val route: String = "/widgets"
  override val widgetKey: String = "weather"
  override val defaultSubtitle: String = "Open widgets for details"
  override val layoutId: Int = R.layout.widget_card
}
