class ChatTitleHelper {
  ChatTitleHelper._();

  static const _fillers = [
    // Ukrainian
    'привіт,', 'привіт', 'добрий день,', 'добрий день', 'доброго дня,', 'доброго дня',
    'добрий вечір,', 'добрий вечір', 'доброго ранку,', 'доброго ранку', 'вітаю,', 'вітаю',
    'будь ласка,', 'будь ласка', 'будь-ласка', 'допоможи мені з', 'допоможи мені', 'допоможи',
    'скажи мені,', 'скажи мені', 'скажи,', 'скажи',
    'напиши мені,', 'напиши мені', 'напиши,', 'напиши',
    'підкажи,', 'підкажи', 'поясни мені,', 'поясни мені', 'поясни,', 'поясни',
    'розкажи про', 'розкажи,', 'розкажи',
    'що таке',

    // English
    'hello,', 'hello', 'hi,', 'hi', 'hey,', 'hey', 'please,', 'please',
    'can you help me with', 'can you help me', 'can you',
    'help me with', 'help me', 'tell me about', 'tell me',
    'write me a', 'write me', 'write a', 'write an', 'write',
    'explain to me', 'explain',
    'how to', 'how can i', 'how do i', 'what is', 'what are',
  ];

  static String deriveSmartTitle(String rawPrompt, {String defaultFallback = 'Новий чат'}) {
    var text = rawPrompt.trim();
    if (text.isEmpty) {
      return defaultFallback;
    }

    // Strip code blocks or quotes
    text = text.replaceAll(RegExp(r'```[\s\S]*?```'), ' ');
    text = text.replaceAll(RegExp(r'`[^`]*`'), ' ');
    text = text.replaceAll(RegExp(r'[#*_~>]+'), ' ');
    text = text.replaceFirst(RegExp(r'^[-—–\s]+'), '');

    // Take first line/sentence
    final newlineIdx = text.indexOf('\n');
    if (newlineIdx > 0) {
      text = text.substring(0, newlineIdx).trim();
    }

    // Remove common greetings and filler words at the beginning with word boundary check
    var lower = text.toLowerCase();
    bool changed = true;
    while (changed) {
      changed = false;
      for (final filler in _fillers) {
        if (lower.startsWith(filler)) {
          final remainder = lower.substring(filler.length);
          // Ensure it's a boundary (followed by punctuation or whitespace or end)
          if (remainder.isEmpty || RegExp(r'^[\s,.:;!?–—\-]').hasMatch(remainder)) {
            text = text.substring(filler.length).trim();
            text = text.replaceFirst(RegExp(r'^[:,\-–—!?.\s]+'), '').trim();
            lower = text.toLowerCase();
            changed = true;
            break;
          }
        }
      }
    }

    // Trim trailing punctuation like "?" or "!" or "."
    text = text.replaceFirst(RegExp(r'[?!.:,\s]+$'), '').trim();

    if (text.length < 3) {
      // If stripping left almost nothing, fallback to first few words of original prompt
      final words = rawPrompt.trim().split(RegExp(r'\s+')).take(5).join(' ');
      text = words;
    }

    // Cap at 45 characters on word boundary
    if (text.length > 45) {
      final sub = text.substring(0, 45);
      final lastSpace = sub.lastIndexOf(' ');
      if (lastSpace > 20) {
        text = sub.substring(0, lastSpace).trim();
      } else {
        text = sub.trim();
      }
    }

    if (text.isEmpty) {
      return defaultFallback;
    }

    // Capitalize first letter
    return text[0].toUpperCase() + text.substring(1);
  }
}
