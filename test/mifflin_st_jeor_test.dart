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

    group('calculateTargetKcal (ajuste en % del TDEE)', () {
      test('Definición: default −15 %', () {
        expect(MifflinStJeor.calculateTargetKcal(2500, Goal.cut), 2125);
      });

      test('Recomposición: default −10 %', () {
        expect(MifflinStJeor.calculateTargetKcal(2500, Goal.recomp), 2250);
      });

      test('Volumen: default +10 %', () {
        expect(MifflinStJeor.calculateTargetKcal(2500, Goal.cleanBulk), 2750);
      });

      test('ajuste explícito sustituye al default', () {
        expect(
          MifflinStJeor.calculateTargetKcal(2500, Goal.cut, adjustmentPct: -20),
          2000,
        );
        expect(
          MifflinStJeor.calculateTargetKcal(2500, Goal.recomp, adjustmentPct: 0),
          2500,
        );
      });
    });

    group('Katch-McArdle + masa magra', () {
      test('masa magra = peso × (1 − %grasa)', () {
        expect(MifflinStJeor.leanMassKg(100, 30), closeTo(70.0, 0.001));
      });

      test('BMR = 370 + 21.6 × masa magra', () {
        expect(MifflinStJeor.calculateBMRKatchMcArdle(70), closeTo(1882, 0.01));
      });

      test('masa de referencia: peso total sin %grasa, magra con %grasa', () {
        expect(MifflinStJeor.macroReferenceMassKg(100, null), 100);
        expect(MifflinStJeor.macroReferenceMassKg(100, 30), closeTo(70, 0.001));
      });

      test('breakdown sin %grasa usa Mifflin; con %grasa usa Katch', () {
        final mifflin = MifflinStJeor.calculateBreakdown(
          sex: Sex.male,
          weightKg: 70,
          heightCm: 175,
          age: 30,
          activityLevel: ActivityLevel.sedentary,
          goal: Goal.recomp,
        );
        expect(mifflin.formula, BmrFormula.mifflinStJeor);
        expect(mifflin.leanMassKg, isNull);

        final katch = MifflinStJeor.calculateBreakdown(
          sex: Sex.male,
          weightKg: 70,
          heightCm: 175,
          age: 30,
          activityLevel: ActivityLevel.sedentary,
          goal: Goal.recomp,
          bodyFatPct: 20,
        );
        expect(katch.formula, BmrFormula.katchMcArdle);
        expect(katch.leanMassKg, closeTo(56, 0.001));
        expect(katch.adjustmentPct, -10);
      });

      test('caso de ejemplo: 95 kg, 30 % grasa, sedentario, −15 %, 2.2/0.9',
          () {
        final result = MifflinStJeor.calculateAll(
          sex: Sex.male,
          weightKg: 95,
          heightCm: 175,
          age: 30,
          activityLevel: ActivityLevel.sedentary,
          goal: Goal.cut,
          split: const MacroSplit(proteinGPerKg: 2.2, fatGPerKg: 0.9),
          bodyFatPct: 30,
        );
        // Masa magra = 66.5 kg → BMR = 370 + 21.6 × 66.5 = 1806.4
        expect(result.bmrKcal, 1806);
        // TDEE = 1806.4 × 1.2 = 2167.7
        expect(result.tdeeKcal, 2168);
        // Meta = 2167.7 × 0.85 = 1842.5
        expect(result.targetCaloriesKcal, 1843);
        // g/kg sobre masa magra: P = 146.3 g, G = 59.85 g
        expect(result.targetProteinG, closeTo(146.3, 0.1));
        expect(result.targetFatG, closeTo(59.85, 0.1));
        // Carbos = (1843 − 585.2 − 538.65) / 4 ≈ 179.8 g
        expect(result.targetCarbsG, closeTo(179.8, 0.5));
      });
    });

    group('calculateMacroGrams (g/kg approach)', () {
      test('70kg, 2.0g/kg prot, 1.0g/kg fat, 2000 kcal target', () {
        final macros = MifflinStJeor.calculateMacroGrams(
          targetKcal: 2000,
          referenceMassKg: 70,
          split: const MacroSplit(proteinGPerKg: 2.0, fatGPerKg: 1.0),
        );
        // P 140 g (560 kcal), G 70 g (630 kcal) → carbos (2000−1190)/4
        expect(macros.proteinG, closeTo(140.0, 0.1));
        expect(macros.fatG, closeTo(70.0, 0.1));
        expect(macros.carbsG, closeTo(202.5, 0.1));
      });

      test('80kg, 2.2g/kg prot, 0.8g/kg fat, 2500 kcal target', () {
        final macros = MifflinStJeor.calculateMacroGrams(
          targetKcal: 2500,
          referenceMassKg: 80,
          split: const MacroSplit(proteinGPerKg: 2.2, fatGPerKg: 0.8),
        );
        // P 176 g (704 kcal), G 64 g (576 kcal) → carbos (2500−1280)/4
        expect(macros.proteinG, closeTo(176.0, 0.1));
        expect(macros.fatG, closeTo(64.0, 0.1));
        expect(macros.carbsG, closeTo(305.0, 0.1));
      });

      test('carbs go to 0 when protein+fat exceed target kcal', () {
        final macros = MifflinStJeor.calculateMacroGrams(
          targetKcal: 1200,
          referenceMassKg: 100,
          split: const MacroSplit(proteinGPerKg: 3.0, fatGPerKg: 1.5),
        );
        expect(macros.carbsG, closeTo(0.0, 0.1));
      });
    });

    group('calculateAll (pipeline completo, g/kg)', () {
      test('Hombre, 70kg, 175cm, 30a, ligero, definición, 2.0/1.0', () {
        final result = MifflinStJeor.calculateAll(
          sex: Sex.male,
          weightKg: 70,
          heightCm: 175,
          age: 30,
          activityLevel: ActivityLevel.light,
          goal: Goal.cut,
          split: const MacroSplit(proteinGPerKg: 2.0, fatGPerKg: 1.0),
        );

        // BMR = 1648.75 → 1649; TDEE = 2267.03 → 2267
        expect(result.bmrKcal, 1649);
        expect(result.tdeeKcal, 2267);
        // Meta = 2267.03 × 0.85 = 1926.98 → 1927
        expect(result.targetCaloriesKcal, 1927);
        // Carbos = (1927 − 560 − 630) / 4 = 184.25
        expect(result.targetProteinG, closeTo(140.0, 0.1));
        expect(result.targetFatG, closeTo(70.0, 0.1));
        expect(result.targetCarbsG, closeTo(184.3, 0.5));
      });

      test('Mujer, 60kg, 165cm, 25a, moderado, recomp, 1.8/0.9', () {
        final result = MifflinStJeor.calculateAll(
          sex: Sex.female,
          weightKg: 60,
          heightCm: 165,
          age: 25,
          activityLevel: ActivityLevel.moderate,
          goal: Goal.recomp,
          split: const MacroSplit(proteinGPerKg: 1.8, fatGPerKg: 0.9),
        );

        // BMR = 1345.25 → 1345; TDEE = 2085.14 → 2085
        expect(result.bmrKcal, 1345);
        expect(result.tdeeKcal, 2085);
        // Meta = 2085.14 × 0.90 = 1876.6 → 1877
        expect(result.targetCaloriesKcal, 1877);
        // Carbos = (1877 − 432 − 486) / 4 = 239.75
        expect(result.targetProteinG, closeTo(108.0, 0.1));
        expect(result.targetFatG, closeTo(54.0, 0.1));
        expect(result.targetCarbsG, closeTo(239.8, 0.5));
      });
    });
  });
}
