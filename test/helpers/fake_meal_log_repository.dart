import 'package:app_macros/core/models/daily_targets.dart';
import 'package:app_macros/core/models/food.dart';
import 'package:app_macros/core/models/meal_entry.dart';
import 'package:app_macros/features/diary/data/meal_log_repository.dart';

/// Repositorio fake del diario: sin Supabase ni red. Guarda las entradas por
/// fecha, registra las fechas consultadas y permite inyectar metas.
///
/// Se inyecta en `mealLogRepositoryProvider` con `overrideWithValue`.
class FakeMealLogRepository implements MealLogRepository {
  /// Entradas por día calendario local.
  Map<DateTime, List<MealEntry>> entriesByDate = {};

  /// Todas las entradas del usuario (para `getAll`, usado en exportación).
  List<MealEntry> allEntries = [];

  /// Si true, `getAll` lanza un error (para probar la exportación fallida).
  bool failGetAll = false;

  /// Metas diarias simuladas (`null` = usuario sin onboarding).
  DailyTargets? targets;

  /// Conteo de `updateDailyTargets` y últimas metas recibidas.
  int updateTargetsCount = 0;
  DailyTargets? lastUpdatedTargets;

  /// Si true, `updateDailyTargets` lanza (para probar el SnackBar de error).
  bool failUpdateTargets = false;

  /// Fechas en las que se pidió el diario (en orden de consulta).
  final List<DateTime> requestedDates = [];

  /// Conteo de `deleteLog` invocados.
  int deleteCount = 0;

  /// Conteo de `logFood` invocados.
  int logFoodCount = 0;

  /// Conteo de `logDish` invocados.
  int logDishCount = 0;

  @override
  Future<List<MealEntry>> getLogsForDate(DateTime date) async {
    requestedDates.add(date);
    return List.of(entriesByDate[date] ?? const []);
  }

  @override
  Future<List<MealEntry>> getAll() async {
    if (failGetAll) throw StateError('Error de red');
    return List.of(allEntries);
  }

  @override
  Future<DailyTargets?> getDailyTargets() async => targets;

  @override
  Future<void> updateDailyTargets(DailyTargets targets) async {
    if (failUpdateTargets) throw StateError('Error de red');
    updateTargetsCount++;
    lastUpdatedTargets = targets;
    this.targets = targets;
  }

  @override
  Future<void> deleteLog(String logId) async {
    deleteCount++;
    // Replica la BD real: la fila desaparece y el diario ya no la devuelve.
    for (final date in entriesByDate.keys) {
      entriesByDate[date]?.removeWhere((e) => e.id == logId);
    }
  }

  @override
  Future<void> logFood({
    required Food food,
    required MealType mealType,
    required double quantityG,
    required DateTime date,
  }) async {
    logFoodCount++;
  }

  @override
  Future<void> logDish({
    required String dishId,
    required double quantityG,
    required DateTime date,
    required MealType mealType,
  }) async {
    logDishCount++;
  }
}