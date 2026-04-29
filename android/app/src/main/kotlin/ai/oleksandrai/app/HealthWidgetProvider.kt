package ai.oleksandrai.app

class HealthWidgetProvider : BaseLaunchWidgetProvider() {
  override val title: String = "Workout / Health"
  override val route: String = "/widgets"
  override val layoutId: Int = R.layout.widget_card
}
