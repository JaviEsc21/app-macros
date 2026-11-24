import 'package:app_macros/core/models/user_profile.dart';
import 'package:app_macros/features/settings/data/profile_repository.dart';

/// Repositorio fake del perfil: sin Supabase ni red.
///
/// Se inyecta en `profileRepositoryProvider` con `overrideWithValue`.
class FakeProfileRepository implements ProfileRepository {
  /// Perfil que devuelve `get()` (`null` = sin perfil/onboarding).
  UserProfile? profile;

  /// Conteo de `update` y últimos valores recibidos.
  int updateCount = 0;
  String? lastFullName;
  Sex? lastSex;
  DateTime? lastBirthDate;
  double? lastHeightCm;
  ActivityLevel? lastActivityLevel;
  Goal? lastGoal;
  double? lastWeightKg;
  double? lastTargetWeightKg;
  MacroSplit? lastMacroSplit;
  double? lastBodyFatPct;
  bool lastClearBodyFatPct = false;
  int? lastCalorieAdjustmentPct;

  /// Si true, todas las lecturas y escrituras fallan.
  bool failAll = false;

  /// Si true, solo falla `update` (permite probar el SnackBar de error al
  /// guardar con las lecturas funcionando).
  bool failUpdate = false;

  @override
  Future<Map<String, dynamic>?> getProfileRow() async {
    if (failAll) throw StateError('Error de red');
    return profile != null ? {'id': profile!.id} : null;
  }

  @override
  Future<UserProfile?> get() async {
    if (failAll) throw StateError('Error de red');
    return profile;
  }

  @override
  Future<void> update({
    String? fullName,
    Sex? sex,
    DateTime? birthDate,
    double? heightCm,
    ActivityLevel? activityLevel,
    Goal? goal,
    double? weightKg,
    double? targetWeightKg,
    double? bodyFatPct,
    bool clearBodyFatPct = false,
    int? calorieAdjustmentPct,
    MacroSplit? macroSplit,
  }) async {
    if (failAll || failUpdate) throw StateError('Error de red');
    updateCount++;
    lastFullName = fullName;
    lastSex = sex;
    lastBirthDate = birthDate;
    lastHeightCm = heightCm;
    lastActivityLevel = activityLevel;
    lastGoal = goal;
    lastWeightKg = weightKg;
    lastTargetWeightKg = targetWeightKg;
    lastMacroSplit = macroSplit;
    lastBodyFatPct = bodyFatPct;
    lastClearBodyFatPct = clearBodyFatPct;
    lastCalorieAdjustmentPct = calorieAdjustmentPct;
  }
}
