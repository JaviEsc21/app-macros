// ============================================================================
// Constantes de la integración Garmin Health (Edge Functions).
// NO contienen secretos: todos vienen de Deno.env.get en cada función.
// TODO 5.1: confirmar endpoints/scopes con credenciales reales.
// ============================================================================

// Endpoint de intercambio de código por tokens (OAuth 2.0 con PKCE).
export const GARMIN_TOKEN_URL =
  Deno.env.get('GARMIN_TOKEN_URL') ??
  'https://diauth.garmin.com/di-oauth2-service/oauth/token';

// Endpoint que devuelve el garmin_user_id estable con el access_token.
export const GARMIN_USER_ID_URL =
  Deno.env.get('GARMIN_USER_ID_URL') ??
  'https://apis.garmin.com/wellness-api/rest/user/id';
