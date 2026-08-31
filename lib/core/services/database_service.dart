import '../../main.dart';

/// Servicio para operaciones CRUD en la BD.
/// Se usará cuando conectemos las pantallas con datos reales.
class DatabaseService {
  final _client = supabase;

  // ─── Profiles ───

  /// Crear perfil tras onboarding.
  Future<void> createProfile({
    required String userId,
    required String email,
    String? fullName,
    required String sex,
    required DateTime birthDate,
    required double heightCm,
    required String activityLevel,
    required String goal,
    double? targetWeightKg,
    required Map<String, double> macroSplit,
  }) async {
    await _client.from('profiles').upsert({
      'id': userId,
      'email': email,
      'full_name': fullName,
      'sex': sex,
      'birth_date': birthDate.toIso8601String().split('T').first,
      'height_cm': heightCm,
      'activity_level': activityLevel,
      'goal': goal,
      'target_weight_kg': targetWeightKg,
      'macro_split': macroSplit,
    });
  }

  /// Obtener perfil del usuario actual.
  Future<Map<String, dynamic>?> getProfile(String userId) async {
    final response = await _client
        .from('profiles')
        .select()
        .eq('id', userId)
        .maybeSingle();
    return response;
  }

  // ─── Daily Targets ───

  /// Guardar metas diarias calculadas en Flutter.
  Future<void> saveDailyTargets({
    required String userId,
    required int targetCaloriesKcal,
    required double targetProteinG,
    required double targetCarbsG,
    required double targetFatG,
    required int bmrKcal,
    required int tdeeKcal,
  }) async {
    await _client.from('daily_targets').upsert({
      'user_id': userId,
      'target_calories_kcal': targetCaloriesKcal,
      'target_protein_g': targetProteinG,
      'target_carbs_g': targetCarbsG,
      'target_fat_g': targetFatG,
      'bmr_kcal': bmrKcal,
      'tdee_kcal': tdeeKcal,
    });
  }

  /// Obtener metas diarias del usuario.
  Future<Map<String, dynamic>?> getDailyTargets(String userId) async {
    final response = await _client
        .from('daily_targets')
        .select()
        .eq('user_id', userId)
        .maybeSingle();
    return response;
  }
}
