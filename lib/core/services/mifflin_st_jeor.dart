import '../models/user_profile.dart';
import '../models/daily_targets.dart';

/// Fórmula usada para el metabolismo basal.
enum BmrFormula {
  mifflinStJeor('Mifflin-St Jeor'),
  katchMcArdle('Katch-McArdle');

  const BmrFormula(this.label);
  final String label;
}

/// Desglose del cálculo energético, para mostrar en UI.
typedef EnergyBreakdown = ({
  BmrFormula formula,
  double bmr,
  double tdee,
  int maintenanceKcal,
  int adjustmentPct,
  int targetKcal,
  double? leanMassKg,
});

/// Motor de cálculo BMR/TDEE + macros por g/kg (client-side, decisión D4).
///
/// * Sin % de grasa: BMR con Mifflin-St Jeor y g/kg sobre el peso total.
/// * Con % de grasa: BMR con Katch-McArdle (370 + 21.6 × masa magra) y g/kg
///   sobre la masa magra — mucho más preciso con % de grasa alto, donde el
///   peso total infla tanto el BMR como la proteína/grasa.
/// * El objetivo aplica un ajuste en % del TDEE (no kcal fijas), así escala
///   con el tamaño de cada persona.
class MifflinStJeor {
  MifflinStJeor._();

  /// BMR con Mifflin-St Jeor.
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

  /// BMR con Katch-McArdle: 370 + 21.6 × masa magra (kg).
  static double calculateBMRKatchMcArdle(double leanMassKg) =>
      370 + 21.6 * leanMassKg;

  /// Masa magra = peso × (1 − %grasa/100).
  static double leanMassKg(double weightKg, double bodyFatPct) =>
      weightKg * (1 - bodyFatPct / 100);

  /// Masa sobre la que se aplican los g/kg: masa magra si hay % de grasa,
  /// peso total si no.
  static double macroReferenceMassKg(double weightKg, double? bodyFatPct) =>
      bodyFatPct == null ? weightKg : leanMassKg(weightKg, bodyFatPct);

  /// TDEE = BMR × factor de actividad.
  static double calculateTDEE(double bmr, ActivityLevel level) {
    return bmr * level.factor;
  }

  /// Calorías objetivo = TDEE × (1 + ajuste%/100). Si no se pasa
  /// [adjustmentPct], se usa el default del objetivo.
  static int calculateTargetKcal(
    double tdee,
    Goal goal, {
    int? adjustmentPct,
  }) {
    final pct = adjustmentPct ?? goal.defaultAdjustmentPct;
    return (tdee * (1 + pct / 100)).round();
  }

  /// Gramos de macros a partir de g/kg sobre [referenceMassKg].
  ///
  ///  1. Proteína = masa × proteinGPerKg
  ///  2. Grasa    = masa × fatGPerKg
  ///  3. Carbos   = (targetKcal − proteinKcal − fatKcal) / 4 (mínimo 0)
  static ({double proteinG, double carbsG, double fatG}) calculateMacroGrams({
    required int targetKcal,
    required double referenceMassKg,
    required MacroSplit split,
  }) {
    final proteinG = referenceMassKg * split.proteinGPerKg;
    final fatG = referenceMassKg * split.fatGPerKg;

    final carbsKcal = targetKcal - proteinG * 4 - fatG * 9;
    final carbsG = carbsKcal > 0 ? carbsKcal / 4 : 0;

    return (
      proteinG: double.parse(proteinG.toStringAsFixed(1)),
      carbsG: double.parse(carbsG.toStringAsFixed(1)),
      fatG: double.parse(fatG.toStringAsFixed(1)),
    );
  }

  /// Desglose energético completo (BMR → TDEE → objetivo).
  static EnergyBreakdown calculateBreakdown({
    required Sex sex,
    required double weightKg,
    required double heightCm,
    required int age,
    required ActivityLevel activityLevel,
    required Goal goal,
    double? bodyFatPct,
    int? adjustmentPct,
  }) {
    final lean = bodyFatPct == null ? null : leanMassKg(weightKg, bodyFatPct);
    final formula =
        lean == null ? BmrFormula.mifflinStJeor : BmrFormula.katchMcArdle;
    final bmr = lean == null
        ? calculateBMR(
            sex: sex,
            weightKg: weightKg,
            heightCm: heightCm,
            age: age,
          )
        : calculateBMRKatchMcArdle(lean);
    final tdee = calculateTDEE(bmr, activityLevel);
    final pct = adjustmentPct ?? goal.defaultAdjustmentPct;
    return (
      formula: formula,
      bmr: bmr,
      tdee: tdee,
      maintenanceKcal: tdee.round(),
      adjustmentPct: pct,
      targetKcal: calculateTargetKcal(tdee, goal, adjustmentPct: pct),
      leanMassKg: lean,
    );
  }

  /// Pipeline completo → [DailyTargets] listas para persistir.
  static DailyTargets calculateAll({
    required Sex sex,
    required double weightKg,
    required double heightCm,
    required int age,
    required ActivityLevel activityLevel,
    required Goal goal,
    required MacroSplit split,
    double? bodyFatPct,
    int? adjustmentPct,
  }) {
    final b = calculateBreakdown(
      sex: sex,
      weightKg: weightKg,
      heightCm: heightCm,
      age: age,
      activityLevel: activityLevel,
      goal: goal,
      bodyFatPct: bodyFatPct,
      adjustmentPct: adjustmentPct,
    );
    final macros = calculateMacroGrams(
      targetKcal: b.targetKcal,
      referenceMassKg: b.leanMassKg ?? weightKg,
      split: split,
    );

    return DailyTargets(
      targetCaloriesKcal: b.targetKcal,
      targetProteinG: macros.proteinG,
      targetCarbsG: macros.carbsG,
      targetFatG: macros.fatG,
      bmrKcal: b.bmr.round(),
      tdeeKcal: b.tdee.round(),
    );
  }
}
