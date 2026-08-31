import 'package:flutter_test/flutter_test.dart';
import 'package:app_macros/core/services/mifflin_st_jeor.dart';
import 'package:app_macros/core/models/user_profile.dart';

void main() {
  group('MifflinStJeor', () {
    group('calculateBMR', () {
      test('Hombre, 70kg, 175cm, 30 años', () {
        final bmr = MifflinStJeor.calculateBMR(
          sex: Sex.male,
          weightKg: 70,
          heightCm: 175,
          age: 30,
        );
        expect(bmr, closeTo(1648.75, 0.1));
      });

      test('Mujer, 60kg, 165cm, 25 años', () {
        final bmr = MifflinStJeor.calculateBMR(
          sex: Sex.female,
          weightKg: 60,
          heightCm: 165,
          age: 25,
        );
        expect(bmr, closeTo(1345.25, 0.1));
      });

      test('Hombre, 90kg, 180cm, 35 años', () {
        final bmr = MifflinStJeor.calculateBMR(
          sex: Sex.male,
          weightKg: 90,
          heightCm: 180,
          age: 35,
        );
        expect(bmr, closeTo(1855.0, 0.1));
      });

      test('Mujer, 55kg, 160cm, 40 años', () {
        final bmr = MifflinStJeor.calculateBMR(
          sex: Sex.female,
          weightKg: 55,
          heightCm: 160,
          age: 40,
        );
        expect(bmr, closeTo(1189.0, 0.1));
      });
    });

    group('calculateTDEE', () {
      test('BMR 1650, sedentario (×1.2)', () {
        expect(MifflinStJeor.calculateTDEE(1650, ActivityLevel.sedentary),
            closeTo(1980.0, 0.1));
      });

      test('BMR 1650, ligero (×1.375)', () {
        expect(MifflinStJeor.calculateTDEE(1650, ActivityLevel.light),
            closeTo(2268.75, 0.1));
      });

      test('BMR 1650, moderado (×1.55)', () {
        expect(MifflinStJeor.calculateTDEE(1650, ActivityLevel.moderate),
            closeTo(2557.5, 0.1));
      });

      test('BMR 1650, muy activo (×1.725)', () {
        expect(MifflinStJeor.calculateTDEE(1650, ActivityLevel.very),
            closeTo(2846.25, 0.1));
      });

      test('BMR 1650, extra activo (×1.9)', () {
        expect(MifflinStJeor.calculateTDEE(1650, ActivityLevel.extra),
            closeTo(3135.0, 0.1));
      });
    });

    group('calculateTargetKcal', () {
      test('Perder peso: TDEE - 500', () {
        expect(MifflinStJeor.calculateTargetKcal(2500, Goal.lose), 2000);
      });

      test('Mantener peso: TDEE exacto', () {
        expect(MifflinStJeor.calculateTargetKcal(2500, Goal.maintain), 2500);
      });

      test('Ganar peso: TDEE + 300', () {
        expect(MifflinStJeor.calculateTargetKcal(2500, Goal.gain), 2800);
      });

      test('Perder peso: TDEE 2200 → 1700', () {
        expect(MifflinStJeor.calculateTargetKcal(2200, Goal.lose), 1700);
      });
    });

    group('calculateMacroGrams (g/kg approach)', () {
      test('70kg, 2.0g/kg prot, 1.0g/kg fat, 2000 kcal target', () {
        final macros = MifflinStJeor.calculateMacroGrams(
          targetKcal: 2000,
          weightKg: 70,
          split: const MacroSplit(proteinGPerKg: 2.0, fatGPerKg: 1.0),
        );
        // Protein: 70 × 2.0 = 140.0g
        // Fat: 70 × 1.0 = 70.0g
        // Protein kcal: 140 × 4 = 560
        // Fat kcal: 70 × 9 = 630
        // Carbs kcal: 2000 - 560 - 630 = 810
        // Carbs g: 810 / 4 = 202.5g
        expect(macros.proteinG, closeTo(140.0, 0.1));
        expect(macros.fatG, closeTo(70.0, 0.1));
        expect(macros.carbsG, closeTo(202.5, 0.1));
      });

      test('80kg, 2.2g/kg prot, 0.8g/kg fat, 2500 kcal target', () {
        final macros = MifflinStJeor.calculateMacroGrams(
          targetKcal: 2500,
          weightKg: 80,
          split: const MacroSplit(proteinGPerKg: 2.2, fatGPerKg: 0.8),
        );
        // Protein: 80 × 2.2 = 176.0g
        // Fat: 80 × 0.8 = 64.0g
        // Protein kcal: 176 × 4 = 704
        // Fat kcal: 64 × 9 = 576
        // Carbs kcal: 2500 - 704 - 576 = 1220
        // Carbs g: 1220 / 4 = 305.0g
        expect(macros.proteinG, closeTo(176.0, 0.1));
        expect(macros.fatG, closeTo(64.0, 0.1));
        expect(macros.carbsG, closeTo(305.0, 0.1));
      });

      test('carbs go to 0 when protein+fat exceed target kcal', () {
        final macros = MifflinStJeor.calculateMacroGrams(
          targetKcal: 1200,
          weightKg: 100,
          split: const MacroSplit(proteinGPerKg: 3.0, fatGPerKg: 1.5),
        );
        // Protein: 100 × 3.0 = 300g → 1200 kcal
        // Fat: 100 × 1.5 = 150g → 1350 kcal
        // Total already exceeds 1200 kcal → carbs = 0
        expect(macros.carbsG, closeTo(0.0, 0.1));
      });
    });

    group('calculateAll (pipeline completo, g/kg)', () {
      test('Hombre, 70kg, 175cm, 30a, ligero, perder, 2.0/1.0', () {
        final result = MifflinStJeor.calculateAll(
          sex: Sex.male,
          weightKg: 70,
          heightCm: 175,
          age: 30,
          activityLevel: ActivityLevel.light,
          goal: Goal.lose,
          split: const MacroSplit(proteinGPerKg: 2.0, fatGPerKg: 1.0),
        );

        // BMR = 1648.75 → round = 1649
        expect(result.bmrKcal, 1649);
        // TDEE = 1648.75 × 1.375 = 2267.03 → round = 2267
        expect(result.tdeeKcal, 2267);
        // Target = 2267 - 500 = 1767
        expect(result.targetCaloriesKcal, 1767);
        // Protein: 70 × 2.0 = 140.0g
        // Fat: 70 × 1.0 = 70.0g
        // Protein kcal: 560, Fat kcal: 630
        // Carbs kcal: 1767 - 560 - 630 = 577
        // Carbs g: 577 / 4 = 144.25
        expect(result.targetProteinG, closeTo(140.0, 0.1));
        expect(result.targetFatG, closeTo(70.0, 0.1));
        expect(result.targetCarbsG, closeTo(144.3, 0.5));
      });

      test('Mujer, 60kg, 165cm, 25a, moderado, mantener, 1.8/0.9', () {
        final result = MifflinStJeor.calculateAll(
          sex: Sex.female,
          weightKg: 60,
          heightCm: 165,
          age: 25,
          activityLevel: ActivityLevel.moderate,
          goal: Goal.maintain,
          split: const MacroSplit(proteinGPerKg: 1.8, fatGPerKg: 0.9),
        );

        // BMR = 1345.25 → round = 1345
        expect(result.bmrKcal, 1345);
        // TDEE = 1345.25 × 1.55 = 2085.14 → round = 2085
        expect(result.tdeeKcal, 2085);
        // Target = 2085 (maintain)
        expect(result.targetCaloriesKcal, 2085);
        // Protein: 60 × 1.8 = 108.0g
        // Fat: 60 × 0.9 = 54.0g
        // Protein kcal: 432, Fat kcal: 486
        // Carbs kcal: 2085 - 432 - 486 = 1167
        // Carbs g: 1167 / 4 = 291.75
        expect(result.targetProteinG, closeTo(108.0, 0.1));
        expect(result.targetFatG, closeTo(54.0, 0.1));
        expect(result.targetCarbsG, closeTo(291.8, 0.5));
      });
    });
  });
}
