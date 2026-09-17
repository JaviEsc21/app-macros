import 'package:app_macros/core/models/user_profile.dart';
import 'package:flutter_test/flutter_test.dart';

/// Modelo `UserProfile`: parsing desde filas snake_case de `profiles` y
/// `MacroSplit.fromMap` (con fallbacks).
void main() {
  group('UserProfile.fromJson', () {
    test(
      'parsea todos los campos (sex/activity/goal por name, macro_split)',
      () {
        final profile = UserProfile.fromJson(const {
          'id': 'u-1',
          'email': 'a@b.com',
          'full_name': 'Ana',
          'sex': 'female',
          'birth_date': '1990-05-20',
          'height_cm': 165.0,
          'activity_level': 'very',
          'goal': 'lose',
          'target_weight_kg': 58.5,
          'macro_split': {'protein_g_per_kg': 2.2, 'fat_g_per_kg': 0.8},
        });

        expect(profile.id, 'u-1');
        expect(profile.email, 'a@b.com');
        expect(profile.fullName, 'Ana');
        expect(profile.sex, Sex.female);
        expect(profile.birthDate, DateTime(1990, 5, 20));
        expect(profile.heightCm, 165.0);
        expect(profile.activityLevel, ActivityLevel.very);
        expect(profile.goal, Goal.lose);
        expect(profile.targetWeightKg, 58.5);
        expect(profile.macroSplit.proteinGPerKg, 2.2);
        expect(profile.macroSplit.fatGPerKg, 0.8);
      },
    );

    test('usa fallbacks cuando faltan campos opcionales', () {
      final profile = UserProfile.fromJson(const {
        'id': 'u-2',
        'full_name': null,
        'sex': 'male',
        'height_cm': 180,
        'activity_level': 'moderate',
        'goal': 'maintain',
      });

      expect(profile.email, '');
      expect(profile.fullName, isNull);
      expect(profile.sex, Sex.male);
      expect(profile.heightCm, 180.0);
      expect(profile.activityLevel, ActivityLevel.moderate);
      expect(profile.goal, Goal.maintain);
      expect(profile.targetWeightKg, isNull);
      // Sin macro_split → defaults.
      expect(profile.macroSplit.proteinGPerKg, 2.0);
      expect(profile.macroSplit.fatGPerKg, 1.0);
    });

    test('sex/activity/goal por .name con fallback a valores por defecto', () {
      final profile = UserProfile.fromJson(const {
        'id': 'u-3',
        'sex': 'desconocido',
        'activity_level': 'xx',
        'goal': 'yy',
      });
      expect(profile.sex, Sex.male);
      expect(profile.activityLevel, ActivityLevel.moderate);
      expect(profile.goal, Goal.maintain);
    });

    test('birth_date inválida o ausente cae a la fecha de hoy', () {
      final profile = UserProfile.fromJson(const {'id': 'u-4'});
      final now = DateTime.now();
      expect(profile.birthDate.year, now.year);
      expect(profile.birthDate.month, now.month);
      expect(profile.birthDate.day, now.day);
    });
  });

  group('MacroSplit.fromMap', () {
    test('parsea valores numéricos (int y double)', () {
      final split = MacroSplit.fromMap({
        'protein_g_per_kg': 2.2,
        'fat_g_per_kg': 1, // int de Postgres
      });
      expect(split.proteinGPerKg, 2.2);
      expect(split.fatGPerKg, 1.0);
    });

    test('usa fallbacks para valores faltantes o nulos', () {
      final split = MacroSplit.fromMap(const {'protein_g_per_kg': null});
      expect(split.proteinGPerKg, 2.0);
      expect(split.fatGPerKg, 1.0);
    });
  });

  group('AgeOnDateTime.ageYears', () {
    test('edad cumplida justo hoy y sin cumplir (dos días después)', () {
      final now = DateTime.now();
      // Mismo mes/día que hoy un año antes → cumpleaños justo hoy.
      expect(DateTime(now.year - 1, now.month, now.day).ageYears, 1);
      // Dos días después (mes/día siempre posteriores a hoy) → no cumplió.
      expect(
        DateTime(
          now.year - 1,
          now.month,
          now.day,
        ).add(const Duration(days: 2)).ageYears,
        0,
      );
    });

    test('UserProfile.age delega en ageYears', () {
      final profile = UserProfile(
        id: 'u-5',
        email: 'a@b.com',
        sex: Sex.female,
        birthDate: DateTime(1990, 5, 20),
        heightCm: 165.0,
        activityLevel: ActivityLevel.moderate,
        goal: Goal.maintain,
      );
      expect(profile.age, profile.birthDate.ageYears);
    });
  });
}
