import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/burn_entry.dart';

/// Error propio del repositorio de calorías gastadas.
///
/// [retryable] indica si la operación falló por un problema transitorio
/// (red, PostgREST 5xx…) y tiene sentido reintentar. Los errores de la lógica
/// del SDK (RLS, constraints) se consideran no reintentables.
class BurnRepoException implements Exception {
  const BurnRepoException(
    this.message, {
    this.retryable = true,
  });

  final String message;
  final bool retryable;

  @override
  String toString() => 'BurnRepoException($message)';
}

/// Repositorio de calorías gastadas del día: CRUD sobre `burn_logs`.
///
/// Decisión D8: un solo valor total por día y usuario, editable vía upsert.
/// RLS activo en `burn_logs` (`auth.uid() = user_id`), así que TODOS los
/// inserts/upserts/deletes DEBEN incluir `user_id` explícitamente
/// (`auth.currentUser?.id`): el SDK de Supabase no lo inyecta.
///
/// La fuente inicial es `'manual'`. Los campos `garmin_summary_id`/`source`
/// quedan preparados para cuando Garmin reabra — el webhook NO se implementa.
class BurnLogRepository {
  BurnLogRepository({required SupabaseClient supabase}) : _supabase = supabase;

  final SupabaseClient _supabase;

  /// El valor total de kcal gastadas del día ([date] calendario local), o
  /// `null` si el usuario aún no registró actividad para esa fecha.
  Future<BurnEntry?> getForDate(DateTime date) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return null;

    try {
      final row = await _supabase
          .from('burn_logs')
          .select()
          .eq('user_id', userId)
          .eq('logged_date', _dateOnly(date))
          .maybeSingle();
      if (row == null) return null;
      return BurnEntry.fromJson(row);
    } on PostgrestException {
      throw const BurnRepoException('No se pudo cargar el gasto del día');
    } catch (_) {
      throw const BurnRepoException('No se pudo cargar el gasto del día');
    }
  }

  /// Todas las entradas de gasto del usuario, ordenadas por fecha ascendente.
  ///
  /// Usada por la exportación de datos. Lanza [BurnRepoException] ante errores
  /// de red/RLS; devuelve `[]` si no hay sesión.
  Future<List<BurnEntry>> getAll() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return [];

    try {
      final rows = await _supabase
          .from('burn_logs')
          .select()
          .eq('user_id', userId)
          .order('logged_date', ascending: true);
      return rows.map(BurnEntry.fromJson).toList();
    } on PostgrestException {
      throw const BurnRepoException('No se pudo cargar el historial de gasto');
    } catch (_) {
      throw const BurnRepoException('No se pudo cargar el historial de gasto');
    }
  }

  /// Registra (upsert) el total de kcal gastadas para [date] con fuente manual.
  ///
  /// `UNIQUE (user_id, logged_date)` de `burn_logs` lo convierte en un
  /// "uno por día y usuario": si ya existe un registro para esa fecha, se
  /// actualiza en vez de duplicar.
  Future<void> upsertManual({
    required int caloriesKcal,
    required DateTime date,
  }) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) throw StateError('No autenticado');

    try {
      await _supabase.from('burn_logs').upsert({
        'user_id': userId,
        'logged_date': _dateOnly(date),
        'calories_kcal': caloriesKcal,
        'source': 'manual',
        'garmin_summary_id': null,
      }, onConflict: 'user_id,logged_date');
    } on PostgrestException {
      throw const BurnRepoException('No se pudo guardar el gasto del día');
    } catch (_) {
      throw const BurnRepoException('No se pudo guardar el gasto del día');
    }
  }

  /// Registra (upsert) las calorías activas importadas de Garmin para [date].
  /// Reemplaza el valor del día (también uno manual): Garmin es la fuente
  /// medida. `garmin_summary_id` = 'daily-YYYY-MM-DD' (idempotente).
  Future<void> upsertGarmin({
    required int caloriesKcal,
    required DateTime date,
  }) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) throw StateError('No autenticado');

    final day = _dateOnly(date);
    try {
      await _supabase.from('burn_logs').upsert({
        'user_id': userId,
        'logged_date': day,
        'calories_kcal': caloriesKcal,
        'source': 'garmin',
        'garmin_summary_id': 'daily-$day',
      }, onConflict: 'user_id,logged_date');
    } on PostgrestException {
      throw const BurnRepoException('No se pudo guardar el gasto de Garmin');
    } catch (_) {
      throw const BurnRepoException('No se pudo guardar el gasto de Garmin');
    }
  }

  /// Elimina el registro de kcal gastadas para [date] (si existe).
  Future<void> deleteForDate(DateTime date) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    try {
      await _supabase
          .from('burn_logs')
          .delete()
          .eq('user_id', userId)
          .eq('logged_date', _dateOnly(date));
    } on PostgrestException {
      throw const BurnRepoException('No se pudo eliminar el gasto del día');
    } catch (_) {
      throw const BurnRepoException('No se pudo eliminar el gasto del día');
    }
  }

  /// Formatea una fecha al día calendario local ('YYYY-MM-DD').
  String _dateOnly(DateTime date) =>
      date.toIso8601String().split('T').first;
}
