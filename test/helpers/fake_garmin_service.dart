import 'package:app_macros/features/garmin/data/garmin_personal_api_service.dart';

/// Fake de [GarminPersonalApiService] para widget tests.
///
/// El servicio se inyecta como implementación fake: no hay red, ni
/// `FlutterSecureStorage`, ni Supabase reales.
class FakeGarminPersonalApiService implements GarminPersonalApiService {
  bool hasKey = false;
  String? savedKey;
  bool failSave = false;
  String saveErrorMessage = 'Garmin rechazó la clave.';

  int syncCount = 0;

  /// Efecto opcional al sincronizar (p.ej. escribir en un repo fake).
  Future<void> Function()? onSync;
  GarminCaloriesSyncResult syncResult = const GarminCaloriesSyncResult(
    imported: 0,
    skipped: 0,
    failed: 0,
  );
  bool failSync = false;

  int disconnectCount = 0;

  @override
  Future<bool> hasApiKey() async => hasKey;

  @override
  Future<void> saveApiKey(String apiKey) async {
    if (failSave) throw GarminPersonalApiException(saveErrorMessage);
    savedKey = apiKey;
    hasKey = true;
  }

  @override
  Future<void> disconnect() async {
    disconnectCount++;
    hasKey = false;
  }

  @override
  Future<GarminCaloriesSyncResult> syncActiveCalories({
    int days = GarminPersonalApiService.defaultSyncDays,
    DateTime? today,
  }) async {
    syncCount++;
    if (failSync) {
      throw const GarminPersonalApiException('No se pudo contactar a Garmin.');
    }
    await onSync?.call();
    return syncResult;
  }
}

