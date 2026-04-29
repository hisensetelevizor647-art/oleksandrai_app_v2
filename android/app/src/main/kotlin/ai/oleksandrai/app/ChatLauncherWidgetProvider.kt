package ai.oleksandrai.app

class ChatLauncherWidgetProvider : BaseLaunchWidgetProvider() {
  override val title: String = "OleksandrAi Chat"
  override val route: String = "/chat"
  override val layoutId: Int = R.layout.widget_card
}
