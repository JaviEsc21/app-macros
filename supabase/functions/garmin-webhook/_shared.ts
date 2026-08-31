// ============================================================================
// Lógica pura del webhook Garmin (sin red ni acceso a BD).
// Se exporta desde `index.ts` y se reutiliza en `index_test.ts` (Deno) para
// poder testear parseo/normalización/mapeo sin tocar la red.
//
// Cross-check: la función Dart `extractWeightKg` de
// `test/features/weight/garmin_payload_mapping_test.dart` replica EXACTAMENTE
// el normalizador de abajo para mantener ambos en sync (ver Tarea 1/2).
// ============================================================================

// Tipos de resumen soportados en v1 (decisión D5: solo peso).
// `bodyComps` es el valor confirmado como candidato para body composition;
// `body_weight` se acepta por robustez (envelope legacy).
export const SUPPORTED_SUMMARY_TYPES = ['bodyComps', 'body_weight'] as const;

// Rango plausible de peso en kg alineado con el CHECK de `weight_logs`
// (migración init_schema: `CHECK (weight_kg BETWEEN 20 AND 300)`). Fuera de
// este rango se rechaza como error de normalización (evita picos absurdos y
// evita inserts que el CHECK de BD rechazaría ensuciando la auditoría).
export const WEIGHT_MIN_KG = 20;
export const WEIGHT_MAX_KG = 300;

/**
 * Extrae el peso en kg de un item del envelope Garmin (estructura a confirmar
 * con credenciales reales). Normalizador TOLERANTE con fallbacks:
 *
 *  1. `weightInGrams` (gramos) → /1000
 *  2. `weight.unit === 'kg'` → `weight.value` (o `weight` numérico directo)
 *  3. `weight.value` con SI sin unidad → asumimos kg
 *  4. `minValue` / `maxValue` → promedio (bandas)
 *  5. `avgValue` → directo
 *  6. `weightInGrams` alternativo en string
 *
 * Devuelve `null` si no se puede extraer un valor plausible (20–300 kg).
 */
export function extractWeightKg(item: Record<string, unknown>): number | null {
  // Helper: intenta leer un número desde varios caminos (número, string numérico).
  function toNumber(v: unknown): number | null {
    if (typeof v === 'number') return Number.isFinite(v) ? v : null;
    if (typeof v === 'string') {
      const n = Number(v);
      return Number.isFinite(n) ? n : null;
    }
    return null;
  }

  function inRange(kg: number): boolean {
    return kg >= WEIGHT_MIN_KG && kg <= WEIGHT_MAX_KG;
  }

  // 1) Gramos directos
  const grams = toNumber(item.weightInGrams);
  if (grams !== null) {
    const kg = grams / 1000;
    if (inRange(kg)) return round2(kg);
  }

  // 2) `weight` puede ser { value, unit } o número directo
  const weightField = item.weight;
  if (weightField && typeof weightField === 'object') {
    const w = weightField as Record<string, unknown>;
    const val = toNumber(w.value ?? w.value2 ?? w.kg);
    const unit = typeof w.unit === 'string' ? w.unit.toLowerCase() : '';
    if (val !== null) {
      const kg = unit.startsWith('g') ? val / 1000 : val; // g → kg; kg o sin unidad → kg
      if (inRange(kg)) return round2(kg);
    }
  } else {
    const kg = toNumber(weightField);
    if (kg !== null && inRange(kg)) return round2(kg);
  }

  // 3) `weightKg` directo
  const weightKg = toNumber(item.weightKg);
  if (weightKg !== null && inRange(weightKg)) return round2(weightKg);

  // 4) Banda min/max → promedio
  const minV = toNumber(item.minValue ?? item.minimumValue);
  const maxV = toNumber(item.maxValue ?? item.maximumValue);
  if (minV !== null && maxV !== null) {
    const kg = (minV + maxV) / 2;
    if (inRange(kg)) return round2(kg);
  } else if (minV !== null && inRange(minV)) {
    return round2(minV);
  } else if (maxV !== null && inRange(maxV)) {
    return round2(maxV);
  }

  // 5) Valor promedio
  const avg = toNumber(item.avgValue ?? item.averageValue ?? item.value);
  if (avg !== null) {
    const kg = (item.unit === 'g' || item.unit === 'grams') ? avg / 1000 : avg;
    if (inRange(kg)) return round2(kg);
  }

  return null;
}

/** Redondea a 2 decimales (convención del proyecto, p.ej. weight_logs). */
export function round2(n: number): number {
  return Math.round(n * 100) / 100;
}

/**
 * Mapea `garmin_user_id` (del item del envelope) a una dependencia inyectable
 * que resuelve nuestro `user_id` (SELECT profiles.id WHERE garmin_user_id = X).
 * `resolver` devuelve el `user_id` o `null` si el usuario no está vinculado.
 */
export async function mapGarminUserToAppUser(
  garminUserId: unknown,
  resolver: (garminUserId: string) => Promise<string | null>,
): Promise<string | null> {
  if (typeof garminUserId !== 'string' || garminUserId.length === 0) {
    return null;
  }
  return resolver(garminUserId);
}

/**
 * Extrae un timestamp en ISO 8601 del item (a confirmar el campo real).
 * Prioriza `timestamp`, luego `date`, luego `measuredAt`.
 * Devuelve `null` si no hay (el llamador usa now()).
 */
export function extractTimestamp(item: Record<string, unknown>): string | null {
  for (const key of ['timestamp', 'date', 'measuredAt', 'measurementDate']) {
    const v = item[key];
    if (typeof v === 'string' && !Number.isNaN(Date.parse(v))) return v;
  }
  return null;
}
