import 'package:flutter_test/flutter_test.dart';

// ============================================================================
// Cross-check del normalizador de `supabase/functions/garmin-webhook`
// (MANTENER EN SYNC con `_shared.ts` de esa función).
//
// Esta suite replica en Dart la lógica de `extractWeightKg` del webhook para
// validar el mapeo de los payloads de ejemplo del envelope `bodyComps`.
// Cuando haya Deno disponible, ejecutar también `index_test.ts` de la función.
//
// La idempotencia de INSERT (UNIQUE(user_id, garmin_summary_id) → 23505) y el
// mapeo userId→user_id NO se prueban aquí (implican red/BD): esta suite solo
// cubre mapeo/normalización pura.
// ============================================================================

/// Replica exacta de `extractWeightKg` en `supabase/functions/garmin-webhook/_shared.ts`.
double? extractWeightKg(Map<String, dynamic> item) {
  const minKg = 20;
  const maxKg = 300;

  double? toNumber(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) {
      final n = double.tryParse(v);
      return n;
    }
    return null;
  }

  bool inRange(double kg) => kg >= minKg && kg <= maxKg;
  double round2(double n) => (n * 100).roundToDouble() / 100;

  // 1) Gramos directos
  final grams = toNumber(item['weightInGrams']);
  if (grams != null) {
    final kg = grams / 1000;
    if (inRange(kg)) return round2(kg);
  }

  // 2) `weight` objeto o número directo
  final weightField = item['weight'];
  if (weightField is Map) {
    final w = weightField;
    final val = toNumber(w['value'] ?? w['value2'] ?? w['kg']);
    final unit = (w['unit'] as String? ?? '').toLowerCase();
    if (val != null) {
      final kg = unit.startsWith('g') ? val / 1000 : val;
      if (inRange(kg)) return round2(kg);
    }
  } else {
    final kg = toNumber(weightField);
    if (kg != null && inRange(kg)) return round2(kg);
  }

  // 3) `weightKg` directo
  final weightKg = toNumber(item['weightKg']);
  if (weightKg != null && inRange(weightKg)) return round2(weightKg);

  // 4) Banda min/max
  final minV = toNumber(item['minValue'] ?? item['minimumValue']);
  final maxV = toNumber(item['maxValue'] ?? item['maximumValue']);
  if (minV != null && maxV != null) {
    final kg = (minV + maxV) / 2;
    if (inRange(kg)) return round2(kg);
  } else if (minV != null && inRange(minV)) {
    return round2(minV);
  } else if (maxV != null && inRange(maxV)) {
    return round2(maxV);
  }

  // 5) Valor promedio
  final avg = toNumber(item['avgValue'] ?? item['averageValue'] ?? item['value']);
  if (avg != null) {
    final kg = (item['unit'] == 'g' || item['unit'] == 'grams') ? avg / 1000 : avg;
    if (inRange(kg)) return round2(kg);
  }

  return null;
}

void main() {
  group('extractWeightKg (cross-check webhook bodyComps)', () {
    test('kg directo (weightInGrams / 1000)', () {
      // bodyComps típico: peso en gramos.
      expect(extractWeightKg({'weightInGrams': 82000}), 82);
      expect(extractWeightKg({'weightInGrams': 79050}), 79.05);
    });

    test('weight object con unit kg', () {
      expect(
        extractWeightKg({'weight': {'value': 75.5, 'unit': 'kg'}}),
        75.5,
      );
    });

    test('weight numérico directo (kg)', () {
      expect(extractWeightKg({'weight': 68.3}), 68.3);
    });

    test('banda min/max promedio', () {
      expect(
        extractWeightKg({'minValue': 80.0, 'maxValue': 82.0}),
        81.0,
      );
    });

    test('avgValue directo redondeado a 2 decimales', () {
      expect(extractWeightKg({'avgValue': 77.255}), 77.26);
    });

    test('weightKg directo', () {
      expect(extractWeightKg({'weightKg': 70.9}), 70.9);
    });

    test('redondeo a 2 decimales', () {
      expect(extractWeightKg({'weightInGrams': 82345}), 82.35); // 82.345
    });

    test('fuera de rango plausible → null', () {
      expect(extractWeightKg({'weightKg': 5000}), isNull);
      expect(extractWeightKg({'weightInGrams': 5}), isNull); // 0.005 kg
      expect(extractWeightKg({'value': 900}), isNull);
      // Rango alineado al CHECK de BD (20–300 kg):
      expect(extractWeightKg({'weightKg': 19.9}), isNull);
      expect(extractWeightKg({'weightKg': 300.5}), isNull);
      expect(extractWeightKg({'weightKg': 300}), 300);
    });

    test('sin valor → null', () {
      expect(extractWeightKg({}), isNull);
      expect(extractWeightKg({'foo': 'bar'}), isNull);
    });
  });
}
