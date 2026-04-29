class ChatHistoryLaneItem {
  const ChatHistoryLaneItem({
    required this.id,
    required this.preview,
    required this.timestampIso,
    required this.role,
  });

  final String id;
  final String preview;
  final String timestampIso;
  final String role;
}
