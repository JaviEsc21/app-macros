import 'package:app_macros/core/models/weight_entry.dart';
import 'package:app_macros/features/weight/data/weight_repository.dart';

/// Repositorio fake de peso: sin Supabase ni red; simula una BD en memoria.
///
/// Se inyecta en `weightRepositoryProvider` con `overrideWithValue` (los
/// providers `latestWeightProvider` y `weightHistoryProvider` ya consumen ese
/// provider, así que ambos quedan controlados por este fake).
class FakeWeightRepository implements WeightRepository {
  /// "BD" en memoria: los registros devueltos por las consultas.
  List<WeightEntry> entries = [];

  /// Conteo de consultas de historial (para asserts de reintento).
  int getLast30DaysCount = 0;

  /// Conteo de altas manuales y último valor registrado.
  int addManualCount = 0;
  double? lastAddedWeightKg;
  DateTime? lastAddedWhen;

  /// Conteo de borrados.
  int deleteCount = 0;

  /// Conteo y último valor de los pesajes importados desde Garmin.
  int upsertGarminCount = 0;
  double? lastGarminWeightKg;
  DateTime? lastGarminLoggedAt;
  String? lastGarminSummaryId;

  /// Si true, la importación de Garmin falla con [WeightRepoException].
  bool failUpsertGarmin = false;

  /// Si true, TODAS las lecturas fallan con [WeightRepoException].
  bool failAll = false;

  /// Si true, solo falla el historial (`getLast30Days`/`getAll`). Permite
  /// probar el "Reintentar" de la gráfica con el peso actual OK.
  bool failHistory = false;

  @override
  Future<List<WeightEntry>> getLast30Days() async {
    getLast30DaysCount++;
    if (failAll || failHistory) {
      throw const WeightRepoException('No se pudo cargar el historial de peso');
    }
    return List.of(entries);
  }

  @override
  Future<List<WeightEntry>> getAll() async {
    if (failAll || failHistory) {
      throw const WeightRepoException('No se pudo cargar el historial de peso');
    }
    return List.of(entries);
  }

  @override
  Future<WeightEntry?> getLatest() async {
    if (failAll) {
      throw const WeightRepoException('No se pudo cargar el peso actual');
    }
    if (entries.isEmpty) return null;
    final sorted = [...entries]
      ..sort((a, b) => b.loggedAt.compareTo(a.loggedAt));
    return sorted.first;
  }

  @override
  Future<void> addManual(double weightKg, DateTime when) async {
    addManualCount++;
    lastAddedWeightKg = weightKg;
    lastAddedWhen = when;
  }

  @override
  Future<void> upsertGarminWeight({
    required double weightKg,
    required DateTime loggedAt,
    required String summaryId,
  }) async {
    if (failUpsertGarmin) {
      throw const WeightRepoException('No se pudo guardar un peso de Garmin');
    }
    upsertGarminCount++;
    lastGarminWeightKg = weightKg;
    lastGarminLoggedAt = loggedAt;
    lastGarminSummaryId = summaryId;
  }

  @override
  Future<void> deleteEntry(String entryId) async {
    deleteCount++;
    // Replica la BD real: la fila desaparece y ya no vuelve a listarse.
    entries.removeWhere((e) => e.id == entryId);
  }
}