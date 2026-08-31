import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// ID del usuario "autenticado" en los tests.
const fakeAuthUserId = 'user-123';

/// Headers JSON estándar para las respuestas del servidor falso.
const jsonHeaders = {'content-type': 'application/json'};

/// Construye una respuesta JSON del servidor falso.
///
/// Importante: [request] debe adjuntarse porque `MockClient` lo reenvía al
/// `StreamedResponse` y postgrest lee `response.request!.method` al parsear.
http.Response fakeJsonResponse(
  String body,
  int statusCode, {
  http.Request? request,
}) =>
    http.Response(
      body,
      statusCode,
      headers: jsonHeaders,
      request: request,
    );

/// Fabrica un JWT falso (`header.payload.firma`). El SDK de GoTrue no
/// verifica la firma: solo decodifica las secciones base64url y lee los
/// claims. `exp` queda en el futuro para que `setSession` no intente
/// refrescar el token contra la red.
String fakeJwt({String userId = fakeAuthUserId}) {
  String b64url(Map<String, dynamic> map) =>
      base64Url.encode(utf8.encode(jsonEncode(map))).replaceAll('=', '');
  final now = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
  return '${b64url({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${b64url({
        'sub': userId,
        'role': 'authenticated',
        // Deja margen amplio: 60 min de vida, emitido hace ~58 min.
        'iat': now - 3500,
        'exp': now + 3600,
      })}.'
      'ZW1wdHktc2lnbmF0dXJl';
}

/// Respuesta JSON del endpoint GoTrue `GET /auth/v1/user` (devuelve el
/// usuario de la sesión). `setSession` la invoca obligatoriamente.
http.Response fakeUserResponse({String userId = fakeAuthUserId, http.Request? request}) {
  return http.Response(
    jsonEncode({
      'id': userId,
      'aud': 'authenticated',
      'role': 'authenticated',
      'email': 'test@example.com',
      'app_metadata': {'provider': 'email'},
      'user_metadata': {'name': 'Test'},
      'created_at': '2026-01-01T00:00:00.000Z',
    }),
    200,
    headers: jsonHeaders,
    request: request,
  );
}

/// Supabase falso: un [SupabaseClient] REAL (pipeline PostgREST/GoTrue
/// completo: URLs, query params, headers `Accept`/`Prefer` y parseo) pero
/// conectado a un [MockClient] de `package:http`. Así los tests ejercitan la
/// lógica real del SDK sin tocar la red ni las BD.
///
/// - [handler] recibe cada request HTTP del SDK y debe devolver el JSON que
///   simularía Supabase para ese endpoint. El endpoint de auth
///   (`/auth/v1/user`) se responde internamente con [fakeUserResponse].
/// - [requests] captura todos los requests para assertear método/URL/body.
/// - [signIn] establece una sesión (≡ usuario autenticado para los
///   repositorios). Con `userId: null` NO se llama a `signIn` y el cliente
///   queda sin sesión (flujos "no autenticado").
class FakeSupabase {
  FakeSupabase._(this.client, this.requests);

  /// Cliente Supabase listo para inyectar en repositorios y providers.
  final SupabaseClient client;

  /// Requests HTTP capturados durante el test, en orden.
  final List<http.Request> requests;

  /// Handler mutable del servidor falso (cada test puede reemplazarlo).
  http.Response Function(http.Request) handler = _emptyResponse;

  static http.Response _emptyResponse(http.Request request) =>
      fakeJsonResponse('[]', 200, request: request);

  factory FakeSupabase({
    required http.Response Function(http.Request) handler,
    String? userId = fakeAuthUserId,
    String url = 'http://localhost:54321',
  }) {
    final requests = <http.Request>[];
    late final FakeSupabase instance;
    final mock = MockClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('/auth/v1/user')) {
        return fakeUserResponse(
          userId: userId ?? fakeAuthUserId,
          request: request,
        );
      }
      return instance.handler(request);
    });

    final client = SupabaseClient(
      url,
      fakeJwt(userId: userId ?? fakeAuthUserId),
      httpClient: mock,
    );

    instance = FakeSupabase._(client, requests);
    instance.handler = handler;
    return instance;
  }

  /// Establece una sesión de prueba. La llamada dispara el `GET /auth/v1/user`
  /// del mock (ya resuelto por el factory).
  Future<void> signIn() async {
    await client.auth.setSession(
      'refresh-token-falso',
      accessToken: fakeJwt(),
    );
  }
}

/// Inicializa el singleton `Supabase.instance` (que usan pantallas como
/// `DishDetailScreen` vía `Supabase.instance.client`) apuntando al servidor
/// HTTP falso. Solo puede llamarse UNA vez por proceso de tests (el singleton
/// no se puede reinicializar).
///
/// Se usa en tests widget que necesitan el singleton real. Para los tests de
/// repositorios, preferir [FakeSupabase] (injectable en el constructor).
Future<void> initializeFakeAppSupabase({
  required http.Response Function(http.Request) handler,
  String? userId = fakeAuthUserId,
  String url = 'http://localhost:54321',
}) async {
  final mock = MockClient((request) async {
    if (request.url.path.endsWith('/auth/v1/user')) {
      return fakeUserResponse(
        userId: userId ?? fakeAuthUserId,
        request: request,
      );
    }
    return handler(request);
  });

  await Supabase.initialize(
    url: url,
    publishableKey: fakeJwt(userId: userId ?? fakeAuthUserId),
    httpClient: mock,
    // Evita SharedPreferences (no disponible en tests unitarios).
    authOptions: const FlutterAuthClientOptions(persistSession: false),
  );

  if (userId != null) {
    await Supabase.instance.client.auth.setSession(
      'refresh-token-falso',
      accessToken: fakeJwt(),
    );
  }
}