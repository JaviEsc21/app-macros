// ============================================================================
// Test Deno para la lógica pura de `garmin-webhook` (_shared.ts).
//
// NO se ejecuta en CI de Flutter (Deno no está en PATH en este repo).
// Ejecutar cuando haya Deno disponible:
//   deno test supabase/functions/garmin-webhook/index_test.ts
//
// Cross-check: la función Dart `extractWeightKg` de
// `test/features/weight/garmin_payload_mapping_test.dart` replica este
// normalizador para mantener ambos en sync.
// ============================================================================

import { assertEquals } from 'jsr:@std/assert';
import {
  extractTimestamp,
  extractWeightKg,
  mapGarminUserToAppUser,
} from './_shared.ts';

Deno.test('extractWeightKg: kg directo', () => {
  assertEquals(extractWeightKg({ weightInGrams: 82000 }), 82);
});

Deno.test('extractWeightKg: weight object con unit kg', () => {
  assertEquals(extractWeightKg({ weight: { value: 75.5, unit: 'kg' } }), 75.5);
});

Deno.test('extractWeightKg: weight numerico directo (kg)', () => {
  assertEquals(extractWeightKg({ weight: 68.3 }), 68.3);
});

Deno.test('extractWeightKg: min/max promedio', () => {
  assertEquals(extractWeightKg({ minValue: 80, maxValue: 82 }), 81);
});

Deno.test('extractWeightKg: avgValue directo', () => {
  assertEquals(extractWeightKg({ avgValue: 77.25 }), 77.25);
});

Deno.test('extractWeightKg: redondea a 2 decimales', () => {
  assertEquals(extractWeightKg({ weightInGrams: 82345 }), 82.35);
});

Deno.test('extractWeightKg: fuera de rango -> null', () => {
  assertEquals(extractWeightKg({ weightInGrams: 5 }), null); // 0.005 kg
  assertEquals(extractWeightKg({ weightKg: 5000 }), null);
  assertEquals(extractWeightKg({ value: 900 }), null);
  // Rango alineado al CHECK de BD (20–300 kg):
  assertEquals(extractWeightKg({ weightKg: 19.9 }), null);
  assertEquals(extractWeightKg({ weightKg: 300.5 }), null);
  assertEquals(extractWeightKg({ weightKg: 300 }), 300);
});

Deno.test('extractWeightKg: sin valor -> null', () => {
  assertEquals(extractWeightKg({ foo: 'bar' }), null);
  assertEquals(extractWeightKg({}), null);
});

Deno.test('extractTimestamp: campos probables', () => {
  assertEquals(
    extractTimestamp({ timestamp: '2026-08-27T10:00:00Z' }),
    '2026-08-27T10:00:00Z',
  );
  assertEquals(
    extractTimestamp({ date: '2026-08-27T10:00:00Z' }),
    '2026-08-27T10:00:00Z',
  );
  assertEquals(extractTimestamp({}), null);
});

Deno.test('mapGarminUserToAppUser: resuelve user_id', async () => {
  const id = await mapGarminUserToAppUser('garmin-1', async () => 'user-1');
  assertEquals(id, 'user-1');
});

Deno.test('mapGarminUserToAppUser: no vinculado -> null', async () => {
  const id = await mapGarminUserToAppUser('garmin-999', async () => null);
  assertEquals(id, null);
});

Deno.test('mapGarminUserToAppUser: userId vacio -> null', async () => {
  const id = await mapGarminUserToAppUser('', async () => 'user-1');
  assertEquals(id, null);
});
