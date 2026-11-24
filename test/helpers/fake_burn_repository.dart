import 'package:app_macros/core/models/burn_entry.dart';
import 'package:app_macros/features/diary/data/burn_log_repository.dart';

/// Repositorio fake de calorías gastadas: sin Supabase ni red; simula una BD
/// en memoria, con un único valor por día (decisión D8).
///
/// Se inyecta en `burnLogRepositoryProvider` con `overrideWithValue` (el
/// `dailyBurnProvider` ya consume ese provider).
class FakeBurnRepository implements BurnLogRepository {
  /// "BD" en memoria: un BurnEntry por día calendario local.
  final Map<DateTime, BurnEntry> burnsByDate = {};

  /// Todas las entradas del usuario (para `getAll`, usado en exportación).
  List<BurnEntry> allBurns = [];

  /// Si true, `getAll` lanza una excepción (para probar exportación fallida).
  bool failGetAll = false;

  /// Registros de actividad "de serie" devueltos por [getForDate] si no hay
  /// entrada en [burnsByDate]. `null` = sin registro.
  BurnEntry? fixedBurn;

  /// Conteo de consultas de `getForDate` por fecha.
  final List<DateTime> requestedDates = [];

  /// Conteo de `upsertManual` invocados y último valor/guardado.
  int upsertCount = 0;
  int? lastUpsertedKcal;
  DateTime? lastUpsertedDate;

  /// Conteo de `deleteForDate` invocados.
  int deleteCount = 0;

  /// Si true, TODAS las lecturas fallan con [BurnRepoException].
  bool failAll = false;

  /// Si true, todos los guardados/borrados lanzan [BurnRepoException].
  bool failWrite = false;

  @override
  Future<BurnEntry?> getForDate(DateTime date) async {
    requestedDates.add(date);
    if (failAll) {
      throw const BurnRepoException('No se pudo cargar el gasto del día');
    }
    return burnsByDate[date] ?? fixedBurn;
  }

  @override
  Future<List<BurnEntry>> getAll() async {
    if (failGetAll) {
      throw const BurnRepoException('No se pudo cargar el historial de gasto');
    }
    return List.of(allBurns);
  }

  @override
  Future<void> upsertManual({
    required int caloriesKcal,
    required DateTime date,
  }) async {
    upsertCount++;
    lastUpsertedKcal = caloriesKcal;
    lastUpsertedDate = date;
    if (failWrite) {
      throw const BurnRepoException('No se pudo guardar el gasto del día');
    }
    // Replica la BD real: un único valor por día.
    burnsByDate[date] = BurnEntry(
      id: 'burn-${burnsByDate.length + 1}',
      userId: 'user-123',
      loggedDate: date,
      caloriesKcal: caloriesKcal,
      source: 'manual',
    );
  }

  /// Conteo de `upsertGarmin` invocados y último valor.
  int garminUpsertCount = 0;
  int? lastGarminKcal;

  @override
  Future<void> upsertGarmin({
    required int caloriesKcal,
    required DateTime date,
  }) async {
    garminUpsertCount++;
    lastGarminKcal = caloriesKcal;
    if (failWrite) {
      throw const BurnRepoException('No se pudo guardar el gasto de Garmin');
    }
    burnsByDate[date] = BurnEntry(
      id: 'burn-${burnsByDate.length + 1}',
      userId: 'user-123',
      loggedDate: date,
      caloriesKcal: caloriesKcal,
      source: 'garmin',
    );
  }

  @override
  Future<void> deleteForDate(DateTime date) async {
    deleteCount++;
    if (failWrite) {
      throw const BurnRepoException('No se pudo eliminar el gasto del día');
    }
    burnsByDate.remove(date);
  }
}
