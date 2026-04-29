package ai.oleksandrai.app

class WeatherWidgetProvider : BaseLaunchWidgetProvider() {
  override val title: String = "Weather"
  override val route: String = "/widgets"
  override val layoutId: Int = R.layout.widget_card
}
