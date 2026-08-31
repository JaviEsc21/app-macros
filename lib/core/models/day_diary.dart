import 'meal_entry.dart';

/// El diario de un día: todas las entradas registradas en `meal_logs`
/// para una fecha calendario concreta.
class DayDiary {
  const DayDiary({required this.date, required this.entries});

  final DateTime date;
  final List<MealEntry> entries;

  /// Agrupa las entradas por [MealType] en el orden natural del día
  /// (desayuno → comida → cena → snack). Cada lista interna se ordena
  /// por fecha de registro (`logged_at`), de más antigua a más reciente.
  Map<MealType, List<MealEntry>> get byMealType {
    final groups = <MealType, List<MealEntry>>{};
    for (final type in MealType.values) {
      groups[type] = [];
    }
    // Ya vienen ordenadas por logged_at desde el repo; las sumamos en orden.
    for (final e in entries) {
      groups[e.mealType]!.add(e);
    }
    return groups;
  }

  /// Total de kcal consumidas en el día (suma de los snapshots `logged_*`).
  double get totalCaloriesKcal =>
      entries.fold(0, (s, e) => s + e.loggedCaloriesKcal);
  double get totalProteinG => entries.fold(0, (s, e) => s + e.loggedProteinG);
  double get totalCarbsG => entries.fold(0, (s, e) => s + e.loggedCarbsG);
  double get totalFatG => entries.fold(0, (s, e) => s + e.loggedFatG);
}
