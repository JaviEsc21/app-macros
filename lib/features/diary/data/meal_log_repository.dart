import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/daily_targets.dart';
import '../../../core/models/dish.dart';
import '../../../core/models/food.dart';
import '../../../core/models/meal_entry.dart';
import '../../../core/services/dish_calculator.dart';

/// Error propio del repositorio del diario alimentario.
///
/// Lo lanza [MealLogRepository.getAll] ante errores de red/RLS. Los métodos
/// que toleran fallos (p.ej. [MealLogRepository.getLogsForDate], usado por el
/// diario) siguen devolviendo listas vacías sin lanzar.
class MealLogRepoException implements Exception {
  const MealLogRepoException(this.message);

  final String message;

  @override
  String toString() => 'MealLogRepoException($message)';
}

/// Repositorio del diario alimentario: CRUD sobre `meal_logs`.
///
/// RLS activo en `meal_logs` (`auth.uid() = user_id`), por lo que TODOS los
/// inserts/updates/deletes DEBEN incluir `user_id` explícitamente
/// (`auth.currentUser?.id`): el SDK de Supabase no lo inyecta.
///
/// Convención `quantity_g = 100 → 1 ración` (R2 del plan): al registrar un
/// platillo, los `logged_*` equivalen a los `total_*` del platillo
/// multiplicados por `quantity_g / 100` (el usuario puede pedir más/menos
/// de una ración, p.ej. `quantity_g = 50` → media ración).
class MealLogRepository {
  MealLogRepository({required SupabaseClient supabase}) : _supabase = supabase;

  final SupabaseClient _supabase;

  /// Obtiene todas las entradas del diario para una fecha (día calendario local).
  ///
  /// Para cada fila, resuelve el nombre del platillo/alimento con consultas
  /// `IN` agrupadas (evita N+1). Ordena por `logged_at` ascendente.
  Future<List<MealEntry>> getLogsForDate(DateTime date) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return [];

    try {
      final dateStr = _dateOnly(date);
      final results = await _supabase
          .from('meal_logs')
          .select()
          .eq('user_id', userId)
          .eq('logged_date', dateStr)
          .order('logged_at', ascending: true);

      if (results.isEmpty) return [];

      final names = await _loadNames(results);
      return results
          .map((r) => _rowToMealEntry(r, names.dishes, names.foods))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Obtiene TODAS las entradas del diario del usuario, sin filtro de fecha.
  ///
  /// Replica el patrón de [getLogsForDate] (resolución de nombres dish/food
  /// con `IN` agrupadas y orden por `logged_at` ascendente) pero sin el
  /// `.eq('logged_date', ...)`. Usada por la exportación de datos: lanza
  /// [MealLogRepoException] ante errores de red/RLS (no los silencia, para no
  /// producir un CSV de comidas vacío con éxito falso); devuelve `[]` solo si
  /// no hay sesión.
  Future<List<MealEntry>> getAll() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return [];

    try {
      final results = await _supabase
          .from('meal_logs')
          .select()
          .eq('user_id', userId)
          .order('logged_at', ascending: true);

      if (results.isEmpty) return [];

      final names = await _loadNames(results);
      return results
          .map((r) => _rowToMealEntry(r, names.dishes, names.foods))
          .toList();
    } on PostgrestException {
      throw const MealLogRepoException(
        'No se pudo cargar el historial de comidas',
      );
    } catch (_) {
      throw const MealLogRepoException(
        'No se pudo cargar el historial de comidas',
      );
    }
  }

  /// Resuelve los nombres de platillos y alimentos con consultas `IN`
  /// agrupadas (evita N+1) a partir de una lista de filas de `meal_logs`.
  Future<_ResolvedNames> _loadNames(List<Map<String, dynamic>> rows) async {
    final dishIds = rows
        .map((r) => r['dish_id'] as String?)
        .whereType<String>()
        .toSet()
        .toList();
    final foodIds = rows
        .map((r) => r['food_id'] as String?)
        .whereType<String>()
        .toSet()
        .toList();

    final dishes = <String, Dish>{};
    if (dishIds.isNotEmpty) {
      final dishRows = await _supabase
          .from('dishes')
          .select('id, name')
          .inFilter('id', dishIds);
      for (final row in dishRows) {
        dishes[row['id'] as String] = Dish(
          id: row['id'] as String,
          userId: '',
          name: row['name'] as String,
        );
      }
    }

    final foods = <String, Food>{};
    if (foodIds.isNotEmpty) {
      final foodRows = await _supabase
          .from('foods')
          .select('id, name')
          .inFilter('id', foodIds);
      for (final row in foodRows) {
        foods[row['id'] as String] = Food(
          id: row['id'] as String,
          name: row['name'] as String,
          source: FoodSource.user,
          caloriesKcal: 0,
        );
      }
    }

    return _ResolvedNames(dishes: dishes, foods: foods);
  }

  /// Registra un alimento directo en el diario.
  ///
  /// Calcula el snapshot `logged_*` con [DishCalculator.macrosForFood]
  /// (misma fórmula del trigger SQL: `(grams / serving) * macro`, ROUND a 2).
  Future<void> logFood({
    required Food food,
    required MealType mealType,
    required double quantityG,
    required DateTime date,
  }) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) throw StateError('No autenticado');

    final totals = DishCalculator.macrosForFood(food: food, grams: quantityG);

    await _supabase.from('meal_logs').insert({
      'user_id': userId,
      'food_id': food.id,
      'dish_id': null, // XOR: alimento directo → dish NULL
      'meal_type': mealType.name,
      'quantity_g': quantityG,
      'logged_calories_kcal': totals.calories,
      'logged_protein_g': totals.protein,
      'logged_carbs_g': totals.carbs,
      'logged_fat_g': totals.fat,
      'logged_date': _dateOnly(date),
    });
  }

  /// Registra un platillo en el diario.
  ///
  /// Convención R2: `factor = quantity_g / 100`. Los `logged_*` = `total_*`
  /// del platillo × factor (redondeado a 2 decimales). `dish_id` se guarda,
  /// `food_id` se deja NULL (XOR).
  Future<void> logDish({
    required String dishId,
    required double quantityG,
    required DateTime date,
    required MealType mealType,
  }) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) throw StateError('No autenticado');

    final dish = await _supabase
        .from('dishes')
        .select('*')
        .eq('id', dishId)
        .single();
    if (dish.isEmpty) throw StateError('Platillo no encontrado');

    final factor = quantityG / 100;

    await _supabase.from('meal_logs').insert({
      'user_id': userId,
      'dish_id': dishId,
      'food_id': null, // XOR: platillo → food NULL
      'meal_type': mealType.name,
      'quantity_g': quantityG,
      'logged_calories_kcal': DishCalculator.round2(
        _num(dish['total_calories_kcal']) * factor,
      ),
      'logged_protein_g': DishCalculator.round2(
        _num(dish['total_protein_g']) * factor,
      ),
      'logged_carbs_g': DishCalculator.round2(
        _num(dish['total_carbs_g']) * factor,
      ),
      'logged_fat_g': DishCalculator.round2(_num(dish['total_fat_g']) * factor),
      'logged_date': _dateOnly(date),
    });
  }

  /// Elimina una entrada del diario (solo si pertenece al usuario, RLS).
  Future<void> deleteLog(String logId) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;
    await _supabase
        .from('meal_logs')
        .delete()
        .eq('id', logId)
        .eq('user_id', userId);
  }

  /// Obtiene las metas diarias del usuario, o `null` si aún no existen
  /// (el usuario no ha completado el onboarding).
  Future<DailyTargets?> getDailyTargets() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return null;

    try {
      final row = await _supabase
          .from('daily_targets')
          .select()
          .eq('user_id', userId)
          .maybeSingle();
      if (row == null) return null;

      return DailyTargets(
        targetCaloriesKcal: row['target_calories_kcal'] as int? ?? 0,
        targetProteinG: (row['target_protein_g'] as num?)?.toDouble() ?? 0,
        targetCarbsG: (row['target_carbs_g'] as num?)?.toDouble() ?? 0,
        targetFatG: (row['target_fat_g'] as num?)?.toDouble() ?? 0,
        bmrKcal: row['bmr_kcal'] as int? ?? 0,
        tdeeKcal: row['tdee_kcal'] as int? ?? 0,
      );
    } catch (_) {
      return null;
    }
  }

  /// Actualiza (upsert) las metas diarias del usuario. Envío inverso de
  /// [getDailyTargets]. Si no hay sesión lanza [StateError]; los errores de
  /// red/RLS se relanzan tal cual (el llamador decide cómo mostrarlos).
  Future<void> updateDailyTargets(DailyTargets targets) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) throw StateError('No autenticado');

    await _supabase.from('daily_targets').upsert({
      'user_id': userId,
      'target_calories_kcal': targets.targetCaloriesKcal,
      'target_protein_g': targets.targetProteinG,
      'target_carbs_g': targets.targetCarbsG,
      'target_fat_g': targets.targetFatG,
      'bmr_kcal': targets.bmrKcal,
      'tdee_kcal': targets.tdeeKcal,
    });
  }

  // ─── Parsing / helpers ───

  MealEntry _rowToMealEntry(
    Map<String, dynamic> row,
    Map<String, Dish> dishes,
    Map<String, Food> foods,
  ) {
    final dishId = row['dish_id'] as String?;
    final foodId = row['food_id'] as String?;
    return MealEntry(
      id: row['id'] as String,
      mealType: MealType.fromDb(row['meal_type'] as String?),
      dishId: dishId,
      foodId: foodId,
      quantityG: (row['quantity_g'] as num?)?.toDouble() ?? 100,
      loggedCaloriesKcal:
          (row['logged_calories_kcal'] as num?)?.toDouble() ?? 0,
      loggedProteinG: (row['logged_protein_g'] as num?)?.toDouble() ?? 0,
      loggedCarbsG: (row['logged_carbs_g'] as num?)?.toDouble() ?? 0,
      loggedFatG: (row['logged_fat_g'] as num?)?.toDouble() ?? 0,
      loggedDate:
          DateTime.tryParse(row['logged_date'] as String? ?? '') ??
          DateTime.now(),
      dish: dishId != null ? dishes[dishId] : null,
      food: foodId != null ? foods[foodId] : null,
    );
  }

  /// Formatea una fecha al día calendario local ('YYYY-MM-DD').
  String _dateOnly(DateTime date) => date.toIso8601String().split('T').first;

  double _num(dynamic v) => (v as num?)?.toDouble() ?? 0;
}

/// Nombres resueltos (platillos y alimentos) para un conjunto de filas.
class _ResolvedNames {
  const _ResolvedNames({required this.dishes, required this.foods});

  final Map<String, Dish> dishes;
  final Map<String, Food> foods;
}
