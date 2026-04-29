abstract interface class HealthConnectRepository {
  Future<bool> checkAvailability();
  Future<bool> requestPermissions();
  Future<int?> readSteps();
  Future<double?> readSleep();
}
