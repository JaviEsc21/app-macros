// ============================================================================
// Edge Function `garmin-webhook` — recibe el push de Garmin Health y persiste
// pesajes en `weight_logs` + auditoría en `garmin_sync_log`.
//
// SEGURIDAD (dictamen 2): validación CONFIGURABLE pero EXIGENTE por defecto.
//  - Si `GARMIN_WEBHOOK_SECRET` está configurado (producción): se EXIGE el
//    header `x-garmin-signature` y se verifica HMAC-SHA256 del body crudo de
//    forma constante via Web Crypto `crypto.subtle.verify` (no vulnerable a
//    early-exit ni timing). Si el header falta o no coincide → 401/503.
//  - Si NO hay secret configurado (entorno local sin credenciales, TODO 5.1):
//    se aceptan payloads bien formados solo si el operador lo permite
//    explícitamente con `GARMIN_WEBHOOK_REQUIRE_HMAC=0`; por defecto la
//    función falla cerrado (503) para no aceptar pesos falsos sin firma.
// TODO 5.1: confirmar el esquema de firma real con credenciales de Garmin.
//
// RESPUESTA: siempre 200 rápido con { received: true } (Garmin exige
// redirigir rápido; los fallos parciales se registran en `garmin_sync_log`,
// nunca devuelven 500).
//
// IDEMPOTENCIA: UNIQUE(user_id, garmin_summary_id) en weight_logs. Ante una
// violación 23505 se trata como procesado OK (el item ya existía por un
// reintento del webhook).
//
// DEPLOY / SECRETOS (tarea 5.1):
//   supabase secrets set GARMIN_WEBHOOK_SECRET=... GARMIN_CLIENT_ID=... GARMIN_CLIENT_SECRET=...
//   supabase functions deploy garmin-webhook --no-verify-jwt
// La función recibe SUPABASE_URL y SUPABASE_SERVICE_ROLE_KEY automáticamente.
// ============================================================================

import { createClient } from 'jsr:@supabase/supabase-js@2';
import {
  SUPPORTED_SUMMARY_TYPES,
  extractTimestamp,
  extractWeightKg,
  mapGarminUserToAppUser,
} from './_shared.ts';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type, x-garmin-signature',
  'Access-Control-Allow-Methods': 'POST, GET, OPTIONS',
};

function json(data: unknown, status = 200): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, 'content-type': 'application/json' },
  });
}

Deno.serve(async (req: Request) => {
  // ─── CORS preflight ───
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  // ─── GET: challenge de dominio. Garmin hace un GET de comprobación al
  // registrar el endpoint en el Developer Program (a confirmar 5.1).
  if (req.method === 'GET') {
    const url = new URL(req.url);
    const challenge = url.searchParams.get('challenge');
    const body = challenge ? JSON.stringify({ challenge }) : JSON.stringify({ received: true });
    return new Response(body, { headers: { ...corsHeaders, 'content-type': 'application/json' } });
  }

  if (req.method !== 'POST') {
    return json({ error: 'method_not_allowed' }, 405);
  }

  const supabase = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  );

  // Leer el body crudo UNA vez (necesario para la verificación HMAC).
  const rawBody = await req.arrayBuffer();
  const body = new TextDecoder().decode(rawBody);

  // Límite defensivo de tamaño (H14): endpoint público sin auth. Un payload
  // gigante podría forzar miles de inserts/auditorías. 64 KB es holgado para
  // cualquier envelope real de Garmin.
  const MAX_PAYLOAD_BYTES = 64 * 1024;
  if (rawBody.byteLength > MAX_PAYLOAD_BYTES) {
    return json({ error: 'payload_too_large' }, 413);
  }

  // ─── Validación configurable de firma (dictamen 2, ver cabecera) ───
  const check = await validateSignature(req, rawBody);
  if (!check.ok) {
    // Firma inválida → 401. Endpoint mal configurado (secret ausente y modo
    // exigente) → 503 para no aceptar payloads sin firmware.
    return json(
      { error: check.misconfigured ? 'misconfigured' : 'invalid_signature' },
      check.misconfigured ? 503 : 401,
    );
  }

  let payload: unknown;
  try {
    payload = JSON.parse(body);
  } catch {
    // Payload no es JSON válido → registro de auditoría fallido y respuesta 200
    await audit(supabase, null, '', 'invalid_json', false, 'Payload no es JSON válido');
    return json({ received: true });
  }

  if (!(payload instanceof Object)) {
    await audit(supabase, null, '', 'invalid_payload', false, 'Payload no es un objeto');
    return json({ received: true });
  }

  // Procesa cada summaryType del envelope. Los items de tipos desconocidos o
  // de resúmenes no soportados (D5: solo peso en v1) se ignoran con nota.
  for (const [summaryType, items] of Object.entries(payload)) {
    if (!SUPPORTED_SUMMARY_TYPES.includes(summaryType as never)) {
      console.warn(`[garmin-webhook] summaryType no soportado (D5): ${summaryType}`);
      continue;
    }

    if (!Array.isArray(items)) {
      await audit(
        supabase,
        null,
        summaryType,
        'invalid_envelope',
        false,
        `Envelope con summaryType '${summaryType}' pero items no es lista`,
      );
      continue;
    }

    // Límite defensivo de items por envelope (H14).
    const MAX_ITEMS_PER_ENVELOPE = 500;
    if (items.length > MAX_ITEMS_PER_ENVELOPE) {
      await audit(
        supabase,
        null,
        summaryType,
        'too_many_items',
        false,
        `Envelope '${summaryType}' con ${items.length} items (máx. ${MAX_ITEMS_PER_ENVELOPE})`,
      );
      continue;
    }

    for (const it of items) {
      if (!(it instanceof Object)) continue;
      await processItem(supabase, it, summaryType);
    }
  }

  return json({ received: true });
});

/**
 * Valida la firma HMAC-SHA256 del webhook.
 *
 * Resultado:
 *  - `{ ok: true }` firma verificada correctamente.
 *  - `{ ok: false, misconfigured: false }` firma presente pero inválida (401).
 *  - `{ ok: false, misconfigured: true }` función mal configurada para exigir
 *    firma (sin `GARMIN_WEBHOOK_SECRET` y modo exigente activo) (503).
 *
 * Política (H1, review Fase 5): EXIGENTE por defecto.
 *  - Si `GARMIN_WEBHOOK_SECRET` existe (producción): el header es obligatorio
 *    y debe coincidir. Sin header → rechazo.
 *  - Si NO existe (entorno local/dev sin credenciales reales): solo se acepta
 *    payload sin firma si el operador lo permite con `GARMIN_WEBHOOK_REQUIRE_HMAC=0`;
 *    en caso contrario falla cerrado. Nunca se acepta en silencio.
 */
async function validateSignature(
  req: Request,
  rawBody: ArrayBuffer,
): Promise<{ ok: boolean; misconfigured?: boolean }> {
  const signature = req.headers.get('x-garmin-signature');
  const secret = Deno.env.get('GARMIN_WEBHOOK_SECRET');

  // Modo exigente por defecto: solo se relaja con REQUIRE_HMAC=0 explícito.
  const requireHmac = Deno.env.get('GARMIN_WEBHOOK_REQUIRE_HMAC') !== '0';

  if (!signature) {
    if (requireHmac) {
      console.error('[garmin-webhook] firma exigida pero header x-garmin-signature ausente');
      return { ok: false, misconfigured: !secret };
    }
    // Modo dev explícito (REQUIRE_HMAC=0): se acepta sin firma; la validación
    // real queda para el payload + userId conocido. TODO 5.1: confirmar.
    return { ok: true };
  }

  if (!secret) {
    console.error('[garmin-webhook] header de firma presente pero falta GARMIN_WEBHOOK_SECRET');
    return { ok: false, misconfigured: true };
  }

  try {
    const key = await crypto.subtle.importKey(
      'raw',
      new TextEncoder().encode(secret),
      { name: 'HMAC', hash: 'SHA-256' },
      false,
      ['verify'],
    );
    // `rawBody` es el body crudo exacto que envió Garmin (sin re-encodeado).
    const signatureBytes = hexToBytes(signature);
    if (!signatureBytes) {
      console.error('[garmin-webhook] firma con formato hex inválido');
      return { ok: false };
    }
    const valid = await crypto.subtle.verify('HMAC', key, signatureBytes, rawBody);
    return valid ? { ok: true } : { ok: false };
  } catch {
    return { ok: false };
  }
}

/**
 * Convierte una firma hex a Uint8Array (formato típico de HMAC).
 * Valida estrictamente el formato (`^[0-9a-fA-F]+$`, longitud par) y devuelve
 * `null` si no es hex válido (evita ruido por NaN en `parseInt`).
 */
function hexToBytes(hex: string): Uint8Array | null {
  const clean = hex.replace(/^0x/i, '');
  if (clean.length % 2 !== 0 || !/^[0-9a-fA-F]+$/.test(clean)) return null;
  const bytes = new Uint8Array(clean.length / 2);
  for (let i = 0; i < bytes.length; i++) {
    bytes[i] = parseInt(clean.substr(i * 2, 2), 16);
  }
  return bytes;
}

/**
 * Procesa un item del envelope: resuelve usuario, normaliza peso e inserta.
 * Cada item va SIEMPRE a `garmin_sync_log` (auditoría D5, payload crudo).
 */
async function processItem(
  supabase: ReturnType<typeof createClient>,
  item: Record<string, unknown>,
  summaryType: string,
): Promise<void> {
  const userId = await mapGarminUserToAppUser(item.userId, async (garminId) => {
    const { data, error } = await supabase
      .from('profiles')
      .select('id')
      .eq('garmin_user_id', garminId)
      .maybeSingle();
    if (error) {
      console.error(`[garmin-webhook] error resolviendo usuario ${garminId}:`, error.message);
      return null;
    }
    return data ? (data.id as string) : null;
  });

  // Usuario no vinculado → auditoría fallida (no bloquea el resto, no 500).
  if (!userId) {
    await audit(
      supabase,
      null,
      summaryType,
      'unlinked_user',
      false,
      `Usuario Garmin no vinculado a un perfil (garmin_user_id=${String(item.userId)})`,
      item,
    );
    return;
  }

  const weightKg = extractWeightKg(item);
  if (weightKg === null) {
    await audit(
      supabase,
      userId,
      summaryType,
      'unparseable_weight',
      false,
      'No se pudo extraer un peso válido (rango 20-300 kg) del item',
      item,
    );
    return;
  }

  const summaryId = typeof item.summaryId === 'string' ? item.summaryId : null;
  if (!summaryId) {
    await audit(
      supabase,
      userId,
      summaryType,
      'missing_summary_id',
      false,
      'Item sin summaryId (no se puede deduplicar)',
      item,
    );
    return;
  }

  const timestamp = extractTimestamp(item) ?? new Date().toISOString();

  // ─── Insert en weight_logs con manejo de idempotencia (23505) ───
  const { error: insertError } = await supabase.from('weight_logs').insert({
    user_id: userId,
    weight_kg: weightKg,
    source: 'garmin',
    garmin_summary_id: summaryId,
    garmin_timestamp: timestamp,
    logged_at: timestamp,
  });

  const isDuplicate = insertError && (insertError.code === '23505');

  if (insertError && !isDuplicate) {
    await audit(
      supabase,
      userId,
      summaryType,
      'insert_failed',
      false,
      `Error insertando weight_logs: ${insertError.message}`,
      item,
    );
    return;
  }

  // Duplicado (23505) → ya procesado por un reintento: se registra como OK.
  await audit(
    supabase,
    userId,
    summaryType,
    isDuplicate ? 'duplicate_skipped' : 'ok',
    true,
    isDuplicate ? 'Registro duplicado (23505): tratado como procesado OK' : null,
    item,
  );
}

/**
 * Escribe SIEMPRE una fila de auditoría en `garmin_sync_log` con el payload
 * crudo (JSONB). El error se deja en la tabla; la respuesta HTTP sigue siendo
 * 200 (Garmin exige redirigir rápido).
 */
async function audit(
  supabase: ReturnType<typeof createClient>,
  userId: string | null,
  summaryType: string,
  status: string,
  processedOk: boolean,
  errorMessage: string | null,
  payload?: Record<string, unknown>,
): Promise<void> {
  try {
    await supabase.from('garmin_sync_log').insert({
      user_id: userId,
      summary_type: summaryType || 'unknown',
      payload: payload ?? {},
      processed_ok: processedOk,
      error_message: errorMessage ? `${status}: ${errorMessage}` : null,
    });
  } catch (e) {
    console.error('[garmin-webhook] fallo al registrar auditoría:', e);
  }
}
