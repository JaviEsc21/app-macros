import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/weight_entry.dart';

/// Error propio del repositorio de peso.
///
/// [retryable] indica si la operación falló por un problema transitorio
/// (red, PostgREST 5xx…) y tiene sentido reintentar. Los errores de la lógica
/// del SDK (RLS, constraints) se consideran no reintentables.
class WeightRepoException implements Exception {
  const WeightRepoException(this.message, {this.retryable = true});

  final String message;
  final bool retryable;

  @override
  String toString() => 'WeightRepoException($message)';
}

/// Repositorio de peso: CRUD sobre `weight_logs` (manual + Garmin).
///
/// RLS activo en `weight_logs` (`auth.uid() = user_id`), así que TODOS los
/// inserts/deletes DEBEN incluir `user_id` explícitamente
/// (`auth.currentUser?.id`): el SDK de Supabase no lo inyecta.
///
/// La autenticación y descarga de Garmin viven en `GarminPersonalApiService`;
/// aquí se persisten los pesajes ya normalizados, manuales o importados.
class WeightRepository {
  WeightRepository({required SupabaseClient supabase}) : _supabase = supabase;

  final SupabaseClient _supabase;

  /// Registros de peso de los últimos 30 días completos (ventana de la
  /// gráfica), del más reciente al más antiguo.
  ///
  /// Se filtra por `logged_at >= (hoy − 29 días)` en la query (H11): así la
  /// ventana se mantiene completa aunque haya más de 31 registros. El `limit`
  /// alto es solo una red de seguridad; los resultados ya vienen ordenados
  /// DESC por [WeightEntry.loggedAt].
  Future<List<WeightEntry>> getLast30Days() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return [];

    try {
      final since = DateTime.now()
          .subtract(const Duration(days: 29))
          .toUtc()
          .toIso8601String();
      final rows = await _supabase
          .from('weight_logs')
          .select()
          .eq('user_id', userId)
          .gte('logged_at', since)
          .order('logged_at', ascending: false)
          .limit(200);
      return rows.map(WeightEntry.fromJson).toList();
    } on PostgrestException {
      throw const WeightRepoException('No se pudo cargar el historial de peso');
    } catch (_) {
      throw const WeightRepoException('No se pudo cargar el historial de peso');
    }
  }

  /// Todas las entradas del usuario. Método de respaldo para consumidores que
  /// necesiten el historial completo (p.ej. exportación); la gráfica de 30 días
  /// usa [getLast30Days] para latencia mínima.
  Future<List<WeightEntry>> getAll() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return [];

    try {
      final rows = await _supabase
          .from('weight_logs')
          .select()
          .eq('user_id', userId)
          .order('logged_at', ascending: false);
      return rows.map(WeightEntry.fromJson).toList();
    } on PostgrestException {
      throw const WeightRepoException('No se pudo cargar el historial de peso');
    } catch (_) {
      throw const WeightRepoException('No se pudo cargar el historial de peso');
    }
  }

  /// El registro de peso más reciente, o `null` si el usuario aún no tiene
  /// ningún pesaje.
  Future<WeightEntry?> getLatest() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return null;

    try {
      final row = await _supabase
          .from('weight_logs')
          .select()
          .eq('user_id', userId)
          .order('logged_at', ascending: false)
          .limit(1)
          .maybeSingle();
      if (row == null) return null;
      return WeightEntry.fromJson(row);
    } on PostgrestException {
      throw const WeightRepoException('No se pudo cargar el peso actual');
    } catch (_) {
      throw const WeightRepoException('No se pudo cargar el peso actual');
    }
  }

  /// Registra un peso manual con [when] como `logged_at` (momento de captura).
  Future<void> addManual(double weightKg, DateTime when) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) throw StateError('No autenticado');

    try {
      await _supabase.from('weight_logs').insert({
        'user_id': userId,
        'weight_kg': weightKg,
        'source': 'manual',
        'logged_at': when.toUtc().toIso8601String(),
      });
    } on PostgrestException {
      throw const WeightRepoException('No se pudo guardar el peso');
    } catch (_) {
      throw const WeightRepoException('No se pudo guardar el peso');
    }
  }

  /// Inserta o actualiza un pesaje importado por la API Personal de Garmin.
  /// `garmin_summary_id` hace que las sincronizaciones repetidas sean seguras.
  Future<void> upsertGarminWeight({
    required double weightKg,
    required DateTime loggedAt,
    required String summaryId,
  }) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) throw StateError('No autenticado');

    try {
      await _supabase.from('weight_logs').upsert({
        'user_id': userId,
        'weight_kg': weightKg,
        'source': 'garmin',
        'garmin_summary_id': summaryId,
        'garmin_timestamp': loggedAt.toUtc().toIso8601String(),
        'logged_at': loggedAt.toUtc().toIso8601String(),
      }, onConflict: 'user_id,garmin_summary_id');
    } on PostgrestException {
      throw const WeightRepoException('No se pudo guardar un peso de Garmin');
    } catch (_) {
      throw const WeightRepoException('No se pudo guardar un peso de Garmin');
    }
  }

  /// Elimina un registro de peso (solo si pertenece al usuario, RLS).
  Future<void> deleteEntry(String id) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    try {
      await _supabase
          .from('weight_logs')
          .delete()
          .eq('id', id)
          .eq('user_id', userId);
    } on PostgrestException {
      throw const WeightRepoException('No se pudo eliminar el registro');
    } catch (_) {
      throw const WeightRepoException('No se pudo eliminar el registro');
    }
  }
}
