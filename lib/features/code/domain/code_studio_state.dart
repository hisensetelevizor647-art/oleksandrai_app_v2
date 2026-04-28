enum CodeStudioTab { chat, code }

class CodeStudioState {
  const CodeStudioState({
    required this.language,
    required this.activeTab,
    required this.generatedCode,
    this.downloadMeta,
  });

  final String language;
  final CodeStudioTab activeTab;
  final String generatedCode;
  final Map<String, dynamic>? downloadMeta;

  CodeStudioState copyWith({
    String? language,
    CodeStudioTab? activeTab,
    String? generatedCode,
    Map<String, dynamic>? downloadMeta,
  }) {
    return CodeStudioState(
      language: language ?? this.language,
      activeTab: activeTab ?? this.activeTab,
      generatedCode: generatedCode ?? this.generatedCode,
      downloadMeta: downloadMeta ?? this.downloadMeta,
    );
  }
}
