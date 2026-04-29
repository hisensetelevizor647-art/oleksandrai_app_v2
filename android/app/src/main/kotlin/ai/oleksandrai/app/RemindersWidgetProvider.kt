package ai.oleksandrai.app

class RemindersWidgetProvider : BaseLaunchWidgetProvider() {
  override val title: String = "Reminders"
  override val route: String = "/widgets"
  override val layoutId: Int = R.layout.widget_card
}
