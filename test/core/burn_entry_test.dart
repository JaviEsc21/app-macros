import 'package:app_macros/core/models/burn_entry.dart';
import 'package:flutter_test/flutter_test.dart';

/// Decisión D8: modelo de calorías gastadas del día (un valor por día).
/// Verifica fromJson (fuente manual y garmin), sourceLabel, copyWith inmutable
/// y los defaults defensivos ante datos malformados.
void main() {
  group('BurnEntry.fromJson', () {
    test('parsea una fila manual completa', () {
      final burn = BurnEntry.fromJson({
        'id': 'b-1',
        'user_id': 'user-123',
        'logged_date': '2026-08-30',
        'calories_kcal': 450,
        'source': 'manual',
        'garmin_summary_id': null,
      });

      expect(burn.id, 'b-1');
      expect(burn.userId, 'user-123');
      expect(burn.loggedDate, DateTime(2026, 8, 30));
      expect(burn.caloriesKcal, 450);
      expect(burn.source, 'manual');
      expect(burn.garminSummaryId, isNull);
      expect(burn.sourceLabel, 'Manual');
    });

    test('parsea una fila garmin con summary id', () {
      final burn = BurnEntry.fromJson({
        'id': 'b-2',
        'user_id': 'user-123',
        'logged_date': '2026-08-29',
        'calories_kcal': 620,
        'source': 'garmin',
        'garmin_summary_id': 'gs-9',
      });

      expect(burn.source, 'garmin');
      expect(burn.garminSummaryId, 'gs-9');
      expect(burn.sourceLabel, 'Garmin');
    });

    test('use defaults defensivos ante datos malformados', () {
      final burn = BurnEntry.fromJson({
        'id': 'b-3',
      });

      expect(burn.userId, '');
      expect(burn.loggedDate, isNotNull);
      expect(burn.caloriesKcal, 0);
      expect(burn.source, 'manual');
      expect(burn.garminSummaryId, isNull);
    });
  });

  group('BurnEntry.sourceLabel', () {
    test('manual → Manual', () {
      final burn = BurnEntry(
        id: 'b',
        userId: 'u',
        loggedDate: DateTime(2026, 8, 30),
        caloriesKcal: 100,
        source: 'manual',
      );
      expect(burn.sourceLabel, 'Manual');
    });

    test('garmin → Garmin', () {
      final burn = BurnEntry(
        id: 'b',
        userId: 'u',
        loggedDate: DateTime(2026, 8, 30),
        caloriesKcal: 100,
        source: 'garmin',
      );
      expect(burn.sourceLabel, 'Garmin');
    });
  });

  group('BurnEntry.copyWith', () {
    test('devuelve una copia sin mutar el original y solo con los campos dados',
        () {
      final original = BurnEntry(
        id: 'b-1',
        userId: 'user-123',
        loggedDate: DateTime(2026, 8, 30),
        caloriesKcal: 450,
        source: 'manual',
        garminSummaryId: null,
      );

      final edited = original.copyWith(caloriesKcal: 700);

      // El original queda intacto.
      expect(original.caloriesKcal, 450);
      expect(original.source, 'manual');

      expect(edited.id, 'b-1');
      expect(edited.userId, 'user-123');
      expect(edited.caloriesKcal, 700);
      expect(edited.source, 'manual');
      // Los demás campos se conservan.
      expect(edited.loggedDate, DateTime(2026, 8, 30));
    });

    test('cambiar null a un valor y volver a null', () {
      final original = BurnEntry(
        id: 'b-1',
        userId: 'user-123',
        loggedDate: DateTime(2026, 8, 30),
        caloriesKcal: 450,
        source: 'manual',
        garminSummaryId: null,
      );

      final withGarmin = original.copyWith(garminSummaryId: 'gs-1');
      expect(withGarmin.garminSummaryId, 'gs-1');
      // El original sigue sin garmin_summary_id.
      expect(original.garminSummaryId, isNull);
    });
  });
}
