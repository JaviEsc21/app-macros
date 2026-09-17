/// Configuración de API keys y credenciales.
///
/// IMPORTANTE: En producción, estas claves deberían estar en variables
/// de entorno o un servicio seguro. Para uso personal/local está bien.
class ApiConfig {
  ApiConfig._();

  // ─── Supabase ───
  // URL y anon key parametrizables por build para probar en dispositivo físico
  // SIN editar código: `flutter build apk --dart-define=SUPABASE_URL=http://<IP>:54321`.
  // Default: emulador Android (10.0.2.2 = localhost del host visto desde el emulador).
  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'http://10.0.2.2:54321',
  );
  static const supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZS1kZW1vIiwicm9sZSI6ImFub24iLCJleHAiOjE5ODM4MTI5OTZ9.CRXP1A7WOeoJeXxjNni43kdQwgnWNReilDMblYTn_I0',
  );

  // ─── FatSecret Platform (OAuth 2.0) ───
  static const fatSecretClientId = 'REMOVIDO';
  static const fatSecretClientSecret = 'REMOVIDO';

  // ─── Garmin Health (Fase 5 — OAuth 2.0 + PKCE) ───
  // Decreto del dictamen 1: Garmin retiró OAuth 1.0a → usamos OAuth 2.0 + PKCE.
  // El cliente correlaciona con la alta en Garmin Developer Program (tarea 5.1).
  //
  // IMPORTANTE (seguridad): el client_id es público y puede vivir en el binario,
  // pero el client_secret JAMÁS debe estar aquí (o en cualquier cliente plano):
  // solo vive en el env de la Edge Function `garmin-oauth` (Deno.env.get).
  static const garminClientId = 'RELLENAR_TRAS_ALTA'; // TODO 5.1: sustituir tras el alta
  static const garminClientSecret = 'NUNCA_EN_CLIENTE'; // solo Edge Function env

  static const garminRedirectUri = 'appmacros://garmin/callback';

  // TODO 5.1: confirmar con credenciales reales. Valor asumido por ahora.
  static const garminAuthUrl = 'https://connect.garmin.com/oauthConfirm';

  // Endpoint de la Edge Function Supabase que hace el exchange PKCE y refresh.
  static const garminTokenExchangeFn = 'garmin-oauth';

  // Scope de la Health API v2 (Garmin Health). Debe coincidir con el scope
  // configurado en la app de Garmin Developer (tarea 5.1).
  // TODO 5.1: confirmar ('webhook' o 'wellness' según el programa).
  static const garminScope = 'webhook';
}
