package ai.oleksandrai.app

class ChatLauncherWidgetProvider : BaseLaunchWidgetProvider() {
  override val title: String = "OleksandrAi Chat"
  override val route: String = "/chat"
  override val widgetKey: String = "chat"
  override val defaultSubtitle: String = "Tap to open chat"
  override val layoutId: Int = R.layout.widget_card
}
