import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/api_config.dart';

/// Resultado de [GarminOAuthService.exchangeCode].
sealed class GarminExchangeResult {
  const GarminExchangeResult();
}

class GarminExchangeOk extends GarminExchangeResult {
  const GarminExchangeOk(this.garminUserId);
  final String garminUserId;
}

class GarminExchangeError extends GarminExchangeResult {
  const GarminExchangeError(this.message);
  final String message;
}

/// Servicio de OAuth Garmin (OAuth 2.0 + PKCE) desde Flutter.
///
/// Responsabilidades:
///  - Generar el code_verifier / code_challenge (PKCE, RFC 7636).
///  - Construir la URL de authorize y abrir el navegador del sistema.
///  - Recibir el deep link `appmacros://garmin/callback?code=...&state=...`.
///  - Intercambiar el código con la Edge Function `garmin-oauth` (que hace el
///    exchange PKCE con el client_secret — que NUNCA vive en el binario).
///  - Leer/limpiar el estado de conexión (garmin_user_id en `profiles`).
///
/// El code_verifier/state se guardan en [FlutterSecureStorage] (persistencia
/// segura, no en Hive) con clave por usuario.
///
/// Testeabilidad: [invokeFn] y [storage] se inyectan por constructor para
/// poder mockear la Edge Function sin red real.
class GarminOAuthService {
  GarminOAuthService({
    SupabaseClient? supabase,
    FlutterSecureStorage? storage,
    this.invokeFn,
    String? testUserId,
  })  : _supabase = supabase,
        _storage = storage ?? const FlutterSecureStorage(),
        _testUserId = testUserId;

  final SupabaseClient? _supabase;
  final FlutterSecureStorage _storage;
  final Future<FunctionResponse> Function(
    String functionName,
    Map<String, dynamic> body,
  )?
  invokeFn;
  final String? _testUserId;

  /// Cliente Supabase resuelto de forma perezosa: permite tests sin
  /// inicializar el singleton solo para métodos que no tocan red
  /// (p.ej. PKCE). Quien use el repo real debe pasar un `SupabaseClient`.
  SupabaseClient get _client =>
      _supabase ?? Supabase.instance.client;

  String _userId() => _testUserId ?? _client.auth.currentUser?.id ?? 'anon';

  static const _verifierKey = 'garmin_code_verifier';
  static const _stateKey = 'garmin_state';
  static const _verifierLength = 64; // 43–128, dentro de RFC 7636

  final Random _random = Random.secure();

  /// Charset permitido por RFC 7636 para code_verifier.
  static const _alphabet =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';

  /// Genera un code_verifier aleatorio (charset RFC 7636). Mantener público
  /// para tests (validación de formato).
  String generateCodeVerifier({int length = _verifierLength}) {
    final buffer = StringBuffer();
    for (var i = 0; i < length; i++) {
      buffer.write(_alphabet[_random.nextInt(_alphabet.length)]);
    }
    return buffer.toString();
  }

  /// Genera un state aleatorio (anti-CSRF).
  String generateState() => generateCodeVerifier(length: 32);

  /// code_challenge = base64url(sin padding) de SHA-256(code_verifier).
  @visibleForTesting
  static String codeChallengeFromVerifier(String codeVerifier) {
    final digest = crypto.sha256.convert(utf8.encode(codeVerifier)).bytes;
    return base64Url.encode(digest).replaceAll('=', '');
  }

  /// Construye la URL de authorize de Garmin con los parámetros OAuth2 + PKCE.
  @visibleForTesting
  String buildAuthorizeUrl({
    required String codeChallenge,
    required String state,
  }) {
    final params = <String, String>{
      'client_id': ApiConfig.garminClientId,
      'redirect_uri': ApiConfig.garminRedirectUri,
      'response_type': 'code',
      'scope': ApiConfig.garminScope,
      'state': state,
      'code_challenge': codeChallenge,
      'code_challenge_method': 'S256',
    };
    final qs = params.entries
        .map((e) => '${Uri.encodeQueryComponent(e.key)}='
            '${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    return '${ApiConfig.garminAuthUrl}?$qs';
  }

  /// Abre el navegador del sistema con la URL de authorize y guarda el
  /// verifier/state en secure storage (clave por usuario) para el callback.
  Future<void> launchGarminAuth() async {
    final userId = _userId();
    final verifier = generateCodeVerifier();
    final state = generateState();
    final challenge = codeChallengeFromVerifier(verifier);

    final storageKeySuffix = userId;
    await _storage.write(
      key: '$_verifierKey:$storageKeySuffix',
      value: verifier,
    );
    await _storage.write(
      key: '$_stateKey:$storageKeySuffix',
      value: state,
    );

    final url = buildAuthorizeUrl(
      codeChallenge: challenge,
      state: state,
    );
    final launched = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!launched) {
      throw const GarminOAuthException('No se pudo abrir el navegador para conectar con Garmin.');
    }
  }

  /// Intercambia el `code` de un deep link por una conexión persistida.
  ///
  /// [expectedState] es el state que se guardó al iniciar el flujo (validación
  /// anti-CSRF). Devuelve [GarminExchangeOk] o [GarminExchangeError].
  Future<GarminExchangeResult> exchangeCode({
    required String code,
    required String state,
    required String expectedState,
  }) async {
    if (state != expectedState) {
      return const GarminExchangeError('El estado de seguridad no coincide. Reintenta la conexión.');
    }
    if (code.isEmpty) {
      return const GarminExchangeError('No se recibió un código de autorización.');
    }

    final storageKeySuffix = _userId();
    final codeVerifier = await _storage.read(key: '$_verifierKey:$storageKeySuffix');
    if (codeVerifier == null || codeVerifier.length < 43) {
      return const GarminExchangeError('No se encontró el verificador PKCE. Reintenta la conexión.');
    }

    final response = await _invokeFunction(
      ApiConfig.garminTokenExchangeFn,
      {
        'action': 'exchange',
        'code': code,
        'code_verifier': codeVerifier,
        'redirect_uri': ApiConfig.garminRedirectUri,
      },
    );

    final data = (response.data is Map) ? (response.data as Map) : const <dynamic, dynamic>{};
    if (response.status >= 200 && response.status < 300 && data['ok'] == true) {
      // Limpieza del verifier/state ya usado.
      await _storage.delete(key: '$_verifierKey:$storageKeySuffix');
      await _storage.delete(key: '$_stateKey:$storageKeySuffix');
      final garminUserId = data['garmin_user_id'];
      return GarminExchangeOk(garminUserId is String ? garminUserId : '');
    }

    final code_ = data['code'];
    final message = _friendlyError(code_);
    return GarminExchangeError(message);
  }

  /// Invoca la Edge Function; permite inyección en tests.
  Future<FunctionResponse> _invokeFunction(
    String name,
    Map<String, dynamic> body,
  ) {
    final fn = invokeFn;
    if (fn != null) {
      return fn(name, body);
    }
    return _client.functions.invoke(name, body: body);
  }

  /// Lee el `garmin_user_id` del perfil del usuario (null = desconectado).
  Future<String?> currentGarminUserId() async {
    final userId = _userId();
    if (userId == 'anon') return null;
    try {
      final row = await _client
          .from('profiles')
          .select('garmin_user_id')
          .eq('id', userId)
          .maybeSingle();
      final value = row?['garmin_user_id'];
      return value is String && value.isNotEmpty ? value : null;
    } catch (_) {
      return null;
    }
  }

  /// Lee el `state` persistido al iniciar el flujo (para validación anti-CSRF
  /// al recibir el deep link). Devuelve `null` si no hay flujo en curso.
  Future<String?> readPersistedState() async {
    final storageKeySuffix = _userId();
    return _storage.read(key: '$_stateKey:$storageKeySuffix');
  }

  /// Desconecta: borra los campos garmin_* del perfil y limpia el storage local.
  Future<void> disconnect() async {
    final userId = _userId();
    if (userId != 'anon') {
      await _client.from('profiles').update({
        'garmin_user_id': null,
        'garmin_access_token': null,
        'garmin_token_secret': null,
      }).eq('id', userId);
    }
    final storageKeySuffix = userId;
    await _storage.delete(key: '$_verifierKey:$storageKeySuffix');
    await _storage.delete(key: '$_stateKey:$storageKeySuffix');
  }

  String _friendlyError(Object? code) {
    switch (code) {
      case 'missing_code':
        return 'No se recibió un código de autorización.';
      case 'invalid_grant':
        return 'El código ha caducado o es inválido. Vuelve a intentarlo.';
      case 'rate_limited':
        return 'Demasiadas solicitudes. Reintenta más tarde.';
      case 'garmin_unreachable':
        return 'No se pudo contactar con Garmin. Reintenta más tarde.';
      case 'server_misconfigured':
        return 'Servicio temporalmente no disponible. Inténtalo más tarde.';
      case 'unauthorized':
        return 'Sesión expirada. Inicia sesión de nuevo.';
      default:
        return 'No se pudo completar la conexión con Garmin.';
    }
  }
}

/// Error propio del servicio OAuth Garmin (excepciones de flujo local).
class GarminOAuthException implements Exception {
  const GarminOAuthException(this.message);
  final String message;

  @override
  String toString() => 'GarminOAuthException($message)';
}
