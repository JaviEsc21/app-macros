// ============================================================================
// Edge Function `garmin-oauth` — intercambio (exchange) y refresco (refresh)
// de tokens de Garmin Health con OAuth 2.0 + PKCE.
//
// Política de enrutado: la función se invoca vía ACTION en el body:
//   POST /garmin-oauth  body: { action: 'exchange', code, code_verifier, redirect_uri }
//   POST /garmin-oauth  body: { action: 'refresh' }
//
// AUTENTICACIÓN: el user_id NUNCA se toma del body. Se deriva del JWT de
// sesión de Supabase (`Authorization: Bearer ...`) vía `supabase.auth.getUser`.
// Esto impide suplantación: el flujo opera siempre sobre el usuario autenticado.
//
// SEGURIDAD (dictamen 4): los tokens NUNCA se devuelven al cliente y nunca se
// loguean. El client_secret vive SOLO en el env de esta función.
//   garmin_access_token (access_token) y garmin_token_secret (refresh_token)
// se guardan en `profiles` (protegidos por RLS del dueño).
//
// REFRESH ROTATIVO: Garmin devuelve un refresh_token NUEVO en cada refresh;
// se vuelve a persistir (dictamen 1).
//
// SECRETOS (tarea 5.1):
//   supabase secrets set GARMIN_CLIENT_ID=... GARMIN_CLIENT_SECRET=... GARMIN_WEBHOOK_SECRET=...
//   supabase functions deploy garmin-oauth
// ============================================================================

import { createClient } from 'jsr:@supabase/supabase-js@2';
import { GARMIN_TOKEN_URL, GARMIN_USER_ID_URL } from './_constants.ts';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

function json(data: unknown, status = 200): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, 'content-type': 'application/json' },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }
  if (req.method !== 'POST') {
    return json({ error: 'method_not_allowed' }, 405);
  }

  // ─── Autenticar con el JWT de sesión (nunca confiar en el body) ───
  const supabase = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  );

  const authHeader = req.headers.get('Authorization') ?? '';
  const token = authHeader.startsWith('Bearer ')
    ? authHeader.slice('Bearer '.length)
    : '';
  if (!token) {
    return json({ ok: false, code: 'unauthorized' }, 401);
  }

  const {
    data: { user },
    error: authError,
  } = await supabase.auth.getUser(token);
  if (authError || !user) {
    return json({ ok: false, code: 'unauthorized' }, 401);
  }
  const userId = user.id;

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ ok: false, code: 'invalid_body' }, 400);
  }

  const action = body.action;
  switch (action) {
    case 'exchange':
      return await handleExchange(supabase, userId, body);
    case 'refresh':
      return await handleRefresh(supabase, userId);
    default:
      return json({ ok: false, code: 'unknown_action' }, 400);
  }
});

// ─── Exchange: code + PKCE → access/refresh tokens → garmin_user_id → persistir ───
async function handleExchange(
  supabase: ReturnType<typeof createClient>,
  userId: string,
  body: Record<string, unknown>,
): Promise<Response> {
  const code = body.code;
  const codeVerifier = body.code_verifier;
  const redirectUri = body.redirect_uri;

  if (typeof code !== 'string' || code.length === 0) {
    return json({ ok: false, code: 'missing_code' }, 400);
  }
  if (typeof codeVerifier !== 'string' || codeVerifier.length < 43) {
    return json({ ok: false, code: 'missing_verifier' }, 400);
  }
  if (typeof redirectUri !== 'string' || redirectUri.length === 0) {
    return json({ ok: false, code: 'missing_redirect_uri' }, 400);
  }

  const clientId = Deno.env.get('GARMIN_CLIENT_ID') ?? '';
  const clientSecret = Deno.env.get('GARMIN_CLIENT_SECRET') ?? '';
  if (!clientId || !clientSecret) {
    return json({ ok: false, code: 'server_misconfigured' }, 500);
  }

  // Intercambio PKCE contra Garmin (client_secret en env, nunca en cliente).
  // TODO 5.1: confirmar `grant_type` y nombre exacto de parámetros con Garmin.
  let tokenRes: Response;
  try {
    tokenRes = await fetch(GARMIN_TOKEN_URL, {
      method: 'POST',
      headers: { 'content-type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({
        grant_type: 'authorization_code',
        code,
        redirect_uri: redirectUri,
        client_id: clientId,
        client_secret: clientSecret,
        code_verifier: codeVerifier,
      }),
    });
  } catch {
    return json({ ok: false, code: 'garmin_unreachable', message: 'No se pudo contactar a Garmin. Reintente más tarde.' }, 502);
  }

  if (tokenRes.status === 429) {
    return json({ ok: false, code: 'rate_limited', message: 'Demasiadas solicitudes. Reintente más tarde.' }, 429);
  }

  let tokenData: Record<string, unknown>;
  try {
    tokenData = await tokenRes.json();
  } catch {
    return json({ ok: false, code: 'garmin_error', message: 'Respuesta inesperada de Garmin.' }, 502);
  }

  if (!tokenRes.ok) {
    const err = tokenData.error;
    if (err === 'invalid_grant') {
      return json({ ok: false, code: 'invalid_grant', message: 'Código inválido o caducado.' }, 400);
    }
    return json({ ok: false, code: 'garmin_error', message: 'Garmin rechazó la solicitud.' }, 502);
  }

  const accessToken = tokenData.access_token;
  const refreshToken = tokenData.refresh_token;
  if (typeof accessToken !== 'string' || accessToken.length === 0) {
    return json({ ok: false, code: 'garmin_error', message: 'Garmin no devolvió access token.' }, 502);
  }

  // Obtener el garmin_user_id ESTABLE (call GET /user/id con access_token).
  const garminUserId = await resolveGarminUserId(accessToken);
  if (!garminUserId) {
    return json({ ok: false, code: 'garmin_user_unknown', message: 'No se pudo identificar el ID de Garmin.' }, 502);
  }

  // Persistir tokens en profiles (protegidos por RLS del dueño).
  const { error: updateError } = await supabase
    .from('profiles')
    .update({
      garmin_user_id: garminUserId,
      garmin_access_token: accessToken,
      garmin_token_secret: typeof refreshToken === 'string' ? refreshToken : null,
    })
    .eq('id', userId);

  if (updateError) {
    console.error('[garmin-oauth] fallo al guardar tokens en profiles:', updateError.message);
    return json({ ok: false, code: 'db_error', message: 'No se pudo guardar la conexión.' }, 500);
  }

  // NUNCA devolvemos tokens al cliente.
  return json({ ok: true, garmin_user_id: garminUserId });
}

// ─── Refresh: rotar access/refresh token ───
async function handleRefresh(
  supabase: ReturnType<typeof createClient>,
  userId: string,
): Promise<Response> {
  // Leer el refresh_token almacenado (garmin_token_secret) del propio usuario.
  const { data: profile, error: selectError } = await supabase
    .from('profiles')
    .select('garmin_token_secret')
    .eq('id', userId)
    .single();

  if (selectError || !profile) {
    return json({ ok: false, code: 'not_linked', message: 'No hay conexión Garmin.' }, 400);
  }
  const refreshToken = profile.garmin_token_secret as string | null;
  if (!refreshToken) {
    return json({ ok: false, code: 'not_linked', message: 'Sin token de refresco.' }, 400);
  }

  const clientId = Deno.env.get('GARMIN_CLIENT_ID') ?? '';
  const clientSecret = Deno.env.get('GARMIN_CLIENT_SECRET') ?? '';
  if (!clientId || !clientSecret) {
    return json({ ok: false, code: 'server_misconfigured' }, 500);
  }

  // TODO 5.1: confirmar parámetros exactos de refresh con Garmin.
  let tokenRes: Response;
  try {
    tokenRes = await fetch(GARMIN_TOKEN_URL, {
      method: 'POST',
      headers: { 'content-type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({
        grant_type: 'refresh_token',
        refresh_token: refreshToken,
        client_id: clientId,
        client_secret: clientSecret,
      }),
    });
  } catch {
    return json({ ok: false, code: 'garmin_unreachable', message: 'No se pudo contactar a Garmin. Reintente más tarde.' }, 502);
  }

  if (tokenRes.status === 429) {
    return json({ ok: false, code: 'rate_limited', message: 'Demasiadas solicitudes. Reintente más tarde.' }, 429);
  }

  let tokenData: Record<string, unknown>;
  try {
    tokenData = await tokenRes.json();
  } catch {
    return json({ ok: false, code: 'garmin_error', message: 'Respuesta inesperada de Garmin.' }, 502);
  }

  if (!tokenRes.ok) {
    const err = tokenData.error;
    if (err === 'invalid_grant') {
      return json({ ok: false, code: 'invalid_grant', message: 'El token ha caducado. Vuelve a conectar.' }, 401);
    }
    return json({ ok: false, code: 'garmin_error', message: 'Garmin rechazó el refresco.' }, 502);
  }

  const accessToken = tokenData.access_token;
  const refreshTokenNew = tokenData.refresh_token;
  if (typeof accessToken !== 'string' || accessToken.length === 0) {
    return json({ ok: false, code: 'garmin_error', message: 'Garmin no devolvió access token.' }, 502);
  }

  // Actualizar tokens (refresh ROTATIVO: el nuevo refresh_token reemplaza al viejo).
  const { error: updateError } = await supabase
    .from('profiles')
    .update({
      garmin_access_token: accessToken,
      garmin_token_secret: typeof refreshTokenNew === 'string' ? refreshTokenNew : refreshToken,
    })
    .eq('id', userId);

  if (updateError) {
    console.error('[garmin-oauth] fallo al refrescar tokens:', updateError.message);
    return json({ ok: false, code: 'db_error', message: 'No se pudo actualizar la conexión.' }, 500);
  }

  return json({ ok: true });
}

/** Obtiene el `garmin_user_id` estable a partir del access_token. */
async function resolveGarminUserId(accessToken: string): Promise<string | null> {
  let res: Response;
  try {
    res = await fetch(GARMIN_USER_ID_URL, {
      headers: { Authorization: `Bearer ${accessToken}` },
    });
  } catch {
    return null;
  }
  if (!res.ok) {
    console.error(`[garmin-oauth] /user/id devolvió ${res.status}`);
    return null;
  }
  let data: unknown;
  try {
    data = await res.json();
  } catch {
    return null;
  }
  // TODO 5.1: confirmar la estructura JSON de /user/id (puede ser { id } o { userId }).
  if (data instanceof Object) {
    const d = data as Record<string, unknown>;
    const id = d.id ?? d.userId ?? d.value;
    return typeof id === 'string' ? id : typeof id === 'number' ? String(id) : null;
  }
  return null;
}
