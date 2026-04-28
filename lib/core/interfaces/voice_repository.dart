abstract interface class VoiceRepository {
  Future<String> createVoiceReply(String prompt);
}
