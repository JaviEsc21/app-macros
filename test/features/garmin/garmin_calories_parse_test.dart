import 'package:app_macros/features/garmin/data/garmin_personal_api_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// Parseo del resumen diario de Garmin → calorías activas (sin BMR).
void main() {
  int? parse(dynamic payload) =>
      GarminPersonalApiService.parseActiveKilocalories(payload);

  test('usa activeKilocalories (no el total, que incluye el BMR)', () {
    expect(
      parse({
        'totalKilocalories': 2600,
        'bmrKilocalories': 2100,
        'activeKilocalories': 500.4,
      }),
      500,
    );
  });

  test('sin activeKilocalories calcula total − BMR', () {
    expect(parse({'totalKilocalories': 2450, 'bmrKilocalories': 2100}), 350);
  });

  test('sin datos de calorías → null', () {
    expect(parse({'calendarDate': '2026-11-24'}), isNull);
    expect(parse(null), isNull);
    expect(parse('texto'), isNull);
  });

  test('fuera del rango de burn_logs (0–10000) → null', () {
    expect(parse({'activeKilocalories': -5}), isNull);
    expect(parse({'activeKilocalories': 12000}), isNull);
  });

  test('acepta una lista con un resumen', () {
    expect(
      parse([
        {'activeKilocalories': 320},
      ]),
      320,
    );
  });

  test('dateOnly usa el día local YYYY-MM-DD', () {
    expect(
      GarminPersonalApiService.dateOnly(DateTime(2026, 3, 7, 23, 59)),
      '2026-03-07',
    );
  });
}
