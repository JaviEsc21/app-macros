import '../models/user_profile.dart';
import '../models/daily_targets.dart';

/// Motor de cálculo Mifflin-St Jeor para BMR/TDEE + macros por g/kg.
/// Implementado en Dart (client-side, decisión D4).
class MifflinStJeor {
  MifflinStJeor._();

  /// Calcula el BMR (Basal Metabolic Rate) usando Mifflin-St Jeor.
  /// Fórmula:
  ///   Hombres: 10 × peso(kg) + 6.25 × altura(cm) − 5 × edad + 5
  ///   Mujeres: 10 × peso(kg) + 6.25 × altura(cm) − 5 × edad − 161
  static double calculateBMR({
    required Sex sex,
    required double weightKg,
    required double heightCm,
    required int age,
  }) {
    final base = 10 * weightKg + 6.25 * heightCm - 5 * age;
    return sex == Sex.male ? base + 5 : base - 161;
  }

  /// Calcula el TDEE (Total Daily Energy Expenditure) = BMR × factor actividad.
  static double calculateTDEE(double bmr, ActivityLevel level) {
    return bmr * level.factor;
  }

  /// Calcula las calorías objetivo según el objetivo del usuario.
  static int calculateTargetKcal(double tdee, Goal goal) {
    return switch (goal) {
      Goal.lose => (tdee - 500).round(),
      Goal.maintain => tdee.round(),
      Goal.gain => (tdee + 300).round(),
    };
  }

  /// Calcula gramos de macronutrientes basándose en g/kg de peso corporal.
  ///
  /// Flujo:
  ///  1. Proteína = weightKg × proteinGPerKg
  ///  2. Grasa    = weightKg × fatGPerKg
  ///  3. Carbos   = (targetKcal − proteinKcal − fatKcal) / 4
  static ({double proteinG, double carbsG, double fatG})
      calculateMacroGrams({
    required int targetKcal,
    required double weightKg,
    required MacroSplit split,
  }) {
    final proteinG = weightKg * split.proteinGPerKg;
    final fatG = weightKg * split.fatGPerKg;

    final proteinKcal = proteinG * 4;
    final fatKcal = fatG * 9;
    final carbsKcal = targetKcal - proteinKcal - fatKcal;

    // Los carbs no pueden ser negativos (proteína/grasa demasiado altas)
    final carbsG = carbsKcal > 0 ? carbsKcal / 4 : 0;

    return (
      proteinG: double.parse(proteinG.toStringAsFixed(1)),
      carbsG: double.parse(carbsG.toStringAsFixed(1)),
      fatG: double.parse(fatG.toStringAsFixed(1)),
    );
  }

  /// Pipeline completo: dados datos físicos + objetivo + macros en g/kg,
  /// retorna las DailyTargets listas para persistir.
  static DailyTargets calculateAll({
    required Sex sex,
    required double weightKg,
    required double heightCm,
    required int age,
    required ActivityLevel activityLevel,
    required Goal goal,
    required MacroSplit split,
  }) {
    final bmr = calculateBMR(
      sex: sex,
      weightKg: weightKg,
      heightCm: heightCm,
      age: age,
    );
    final tdee = calculateTDEE(bmr, activityLevel);
    final targetKcal = calculateTargetKcal(tdee, goal);
    final macros = calculateMacroGrams(
      targetKcal: targetKcal,
      weightKg: weightKg,
      split: split,
    );

    return DailyTargets(
      targetCaloriesKcal: targetKcal,
      targetProteinG: macros.proteinG,
      targetCarbsG: macros.carbsG,
      targetFatG: macros.fatG,
      bmrKcal: bmr.round(),
      tdeeKcal: tdee.round(),
    );
  }
}
