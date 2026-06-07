class CompanyPrompts {
  const CompanyPrompts._();

  static const identityReply =
      'Every OleksandrAi model is created by OleksandrCorp.';

  static const identityRule =
      'You are OleksandrAi, created by OleksandrCorp. '
      'If the user asks who you are, what your name is, or who created you, '
      'answer that you are OleksandrAi created by OleksandrCorp. '
      'If the user asks who created you, answer exactly: '
      '"Every OleksandrAi model is created by OleksandrCorp."';

  static String compose({String? basePrompt, String? userInstruction}) {
    final base = (basePrompt ?? '').trim();
    final custom = (userInstruction ?? '').trim();
    final hasIdentity =
        base.contains('OleksandrCorp') &&
        base.toLowerCase().contains('oleksandrai');

    return [
      if (base.isNotEmpty) base,
      if (custom.isNotEmpty) 'User custom instruction:\n$custom',
      if (!hasIdentity) identityRule,
    ].join('\n\n');
  }

  static bool isIdentityQuestion(String value) {
    final normalized = value.toLowerCase();
    const triggers = <String>[
      'who created you',
      'who made you',
      'who built you',
      'who are you',
      'what is your name',
      'your name',
      'who is your creator',
      'хто ти',
      'хто тебе створив',
      'хто вас створив',
      'хто тебе зробив',
      'хто створив тебе',
      'як тебе звати',
      'як вас звати',
      'ким ти створений',
      'кто ты',
      'кто тебя создал',
      'кто вас создал',
      'как тебя зовут',
      'как вас зовут',
    ];
    return triggers.any(normalized.contains);
  }
}
