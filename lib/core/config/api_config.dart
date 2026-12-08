/// Configuración de API keys y credenciales.
///
/// Los secretos NO viven en el código: se inyectan al compilar desde
/// `secrets.json` (ignorado por git; plantilla en `secrets.example.json`):
///   flutter run --dart-define-from-file=secrets.json
///   flutter build apk --release --dart-define-from-file=secrets.json
class ApiConfig {
  ApiConfig._();

  // ─── Supabase ───
  // Por defecto: Supabase Cloud (proyecto app-macros, HTTPS). La publishable
  // key es pública por diseño (va en el cliente; RLS protege los datos).
  // Para desarrollar contra el Supabase LOCAL (Docker):
  //   --dart-define=SUPABASE_URL=http://10.0.2.2:54321  (emulador)
  //   --dart-define=SUPABASE_ANON_KEY=<anon key local de `supabase status`>
  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://uxkgvfwitbgieoasoalo.supabase.co',
  );
  static const supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_1arSxUJrIq37kyNRsndAJA_kCVMqKv4',
  );

  // ─── FatSecret Platform (OAuth 2.0) ───
  // Sin estas claves la búsqueda funciona igual, pero sin resultados de
  // FatSecret (solo alimentos propios y del catálogo).
  static const fatSecretClientId = String.fromEnvironment('FATSECRET_CLIENT_ID');
  static const fatSecretClientSecret =
      String.fromEnvironment('FATSECRET_CLIENT_SECRET');

  static bool get hasFatSecret =>
      fatSecretClientId.isNotEmpty && fatSecretClientSecret.isNotEmpty;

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
