import '../../../core/models/meal_entry.dart';

/// Infiere el tipo de comida por la hora del día. El usuario no elige tipo
/// (no hay secciones), pero la BD exige `meal_type` NOT NULL con CHECK, así
/// que se asigna automáticamente: 05–10 desayuno, 10–15 comida, 15–23 cena,
/// el resto snack.
MealType inferredMealTypeFor(DateTime time) {
  final hour = time.hour;
  if (hour >= 5 && hour < 10) return MealType.breakfast;
  if (hour >= 10 && hour < 15) return MealType.lunch;
  if (hour >= 15 && hour < 23) return MealType.dinner;
  return MealType.snack;
}
