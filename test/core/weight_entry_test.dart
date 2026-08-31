import 'package:app_macros/core/models/weight_entry.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tarea 5.1-B: modelo `WeightEntry` (parsing de filas snake_case de
/// `weight_logs` y `copyWith`). Mismo estilo que `MealEntry`: sin
/// `==`/`hashCode`/`toString`.
void main() {
  group('WeightEntry.fromJson', () {
    test('parsea un registro manual (campos garmin null)', () {
      final entry = WeightEntry.fromJson(const {
        'id': 'w-1',
        'weight_kg': 78.5,
        'source': 'manual',
        'garmin_summary_id': null,
        'garmin_timestamp': null,
        'logged_at': '2026-08-26T07:30:00.000Z',
      });

      expect(entry.id, 'w-1');
      expect(entry.weightKg, 78.5);
      expect(entry.source, 'manual');
      expect(entry.sourceLabel, 'Manual');
      expect(entry.garminSummaryId, isNull);
      expect(entry.garminTimestamp, isNull);
      expect(entry.loggedAt, DateTime.parse('2026-08-26T07:30:00.000Z'));
    });

    test('parsea un registro Garmin completo (int → double)', () {
      final entry = WeightEntry.fromJson(const {
        'id': 'w-2',
        'weight_kg': 80, // numeric de Postgres puede llegar como int
        'source': 'garmin',
        'garmin_summary_id': 'gs-42',
        'garmin_timestamp': '2026-08-25T06:00:00.000Z',
        'logged_at': '2026-08-25T06:00:00.000Z',
      });

      expect(entry.weightKg, 80.0);
      expect(entry.source, 'garmin');
      expect(entry.sourceLabel, 'Garmin');
      expect(entry.garminSummaryId, 'gs-42');
      expect(entry.garminTimestamp, DateTime.parse('2026-08-25T06:00:00.000Z'));
    });

    test('usa source manual por defecto si falta la columna', () {
      final entry = WeightEntry.fromJson(const {
        'id': 'w-3',
        'weight_kg': 75.2,
        'logged_at': '2026-08-24T07:00:00.000Z',
      });
      expect(entry.source, 'manual');
      expect(entry.sourceLabel, 'Manual');
    });
  });

  group('WeightEntry.copyWith', () {
    final base = WeightEntry(
      id: 'w-1',
      weightKg: 78.5,
      source: 'manual',
      loggedAt: DateTime(2026, 8, 26, 7, 30),
    );

    test('no altera la original (inmutabilidad)', () {
      final updated = base.copyWith(weightKg: 77.9, source: 'garmin');

      expect(base.weightKg, 78.5);
      expect(base.source, 'manual');
      expect(updated.weightKg, 77.9);
      expect(updated.source, 'garmin');
      expect(updated.id, base.id);
      expect(updated.loggedAt, base.loggedAt);
    });

    test('arrastra opcionales y fechas', () {
      final updated = base.copyWith(
        garminSummaryId: 'gs-1',
        garminTimestamp: DateTime(2026, 8, 25, 6),
        loggedAt: DateTime(2026, 8, 27, 9),
      );

      expect(updated.garminSummaryId, 'gs-1');
      expect(updated.garminTimestamp, DateTime(2026, 8, 25, 6));
      expect(updated.loggedAt, DateTime(2026, 8, 27, 9));
      expect(updated.sourceLabel, 'Manual');
    });
  });

  group('WeightEntry.sourceLabel', () {
    test('traduce el source a la etiqueta en español', () {
      final manual = WeightEntry(
        id: 'a',
        weightKg: 70,
        source: 'manual',
        loggedAt: DateTime(2026, 8, 1),
      );
      final garmin = manual.copyWith(source: 'garmin');

      expect(manual.sourceLabel, 'Manual');
      expect(garmin.sourceLabel, 'Garmin');
    });
  });
}