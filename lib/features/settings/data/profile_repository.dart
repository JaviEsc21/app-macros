import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/user_profile.dart';

/// Repositorio del perfil de usuario: lectura/escritura sobre `profiles`.
///
/// RLS activo en `profiles` (`auth.uid() = id`), por lo que TODOS los
/// upserts DEBEN incluir `id` explícitamente (`auth.currentUser?.id`): el
/// SDK de Supabase no lo inyecta.
class ProfileRepository {
  ProfileRepository({required SupabaseClient supabase}) {
    _supabase = supabase;
  }

  late final SupabaseClient _supabase;

  /// Fila `profiles` del usuario actual, o `null` si no tiene perfil.
  Future<Map<String, dynamic>?> getProfileRow() async {
    final uid = _supabase.auth.currentUser?.id;
    if (uid == null) return null;

    return _supabase.from('profiles').select().eq('id', uid).maybeSingle();
  }

  /// Perfil del usuario (`UserProfile`), o `null` si no hay fila.
  Future<UserProfile?> get() async {
    final row = await getProfileRow();
    if (row == null) return null;
    return UserProfile.fromJson(row);
  }

  /// Actualiza solo los campos no-null del perfil del usuario actual.
  /// `birth_date` se guarda en 'YYYY-MM-DD' (sin hora).
  Future<void> update({
    String? fullName,
    Sex? sex,
    DateTime? birthDate,
    double? heightCm,
    ActivityLevel? activityLevel,
    Goal? goal,
    double? targetWeightKg,
    MacroSplit? macroSplit,
  }) async {
    final uid = _supabase.auth.currentUser?.id;
    if (uid == null) throw StateError('No autenticado');

    final data = <String, dynamic>{'id': uid};
    if (fullName != null) data['full_name'] = fullName;
    if (sex != null) data['sex'] = sex.name;
    if (birthDate != null) {
      data['birth_date'] = birthDate.toIso8601String().split('T').first;
    }
    if (heightCm != null) data['height_cm'] = heightCm;
    if (activityLevel != null) data['activity_level'] = activityLevel.name;
    if (goal != null) data['goal'] = goal.name;
    if (targetWeightKg != null) data['target_weight_kg'] = targetWeightKg;
    if (macroSplit != null) data['macro_split'] = macroSplit.toMap();

    await _supabase.from('profiles').upsert(data);
  }
}
