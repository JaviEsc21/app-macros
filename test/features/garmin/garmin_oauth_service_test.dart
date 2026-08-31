import 'package:app_macros/features/garmin/data/garmin_oauth_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionResponse;

/// Tarea 5.4: tests del servicio OAuth Garmin con la Edge Function mockeada.
///
/// Inyecta `invokeFn` (en lugar de `Supabase.instance.client.functions.invoke`)
/// y `FlutterSecureStorage` en memoria para verificar que:
///  - `exchangeCode` envía el body correcto `{ action:'exchange', code,
///    code_verifier, redirect_uri }` a la función `garmin-oauth`.
///  - parsea ok/error según la respuesta.
///  - valida el `state` anti-CSRF y que el code no esté vacío.
void main() {
  const testUserId = 'user-1';

  late List<(String, Map<String, dynamic>)> invokeCalls;
  late FunctionResponse Function(
    String name,
    Map<String, dynamic> body,
  ) invokeHandler;

  Future<FunctionResponse> mockInvoke(
    String name,
    Map<String, dynamic> body,
  ) async {
    invokeCalls.add((name, body));
    return invokeHandler(name, body);
  }

  setUp(() {
    invokeCalls = [];
    // Almacenamiento seguro en memoria (sin plugin nativo en tests).
    FlutterSecureStorage.setMockInitialValues({});
    invokeHandler = (name, body) =>
        const FunctionResponse(data: {'ok': true, 'garmin_user_id': 'garmin-1'}, status: 200);
  });

  GarminOAuthService buildService() => GarminOAuthService(
        invokeFn: mockInvoke,
        testUserId: testUserId,
      );

  const validVerifier =
      'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~';
  const validState = 'state-123';

  Future<void> storeVerifierAndState({String? verifier, String? state}) async {
    final storage = const FlutterSecureStorage();
    await storage.write(
      key: 'garmin_code_verifier:$testUserId',
      value: verifier ?? validVerifier,
    );
    await storage.write(
      key: 'garmin_state:$testUserId',
      value: state ?? validState,
    );
  }

  group('exchangeCode', () {
    test('envía el body PKCE correcto a la Edge Function y devuelve ok',
        () async {
      await storeVerifierAndState();
      final result = await buildService().exchangeCode(
        code: 'auth-code-42',
        state: validState,
        expectedState: validState,
      );

      expect(result, isA<GarminExchangeOk>());
      expect((result as GarminExchangeOk).garminUserId, 'garmin-1');
      expect(invokeCalls, hasLength(1));
      expect(invokeCalls[0].$1, 'garmin-oauth');
      expect(invokeCalls[0].$2['action'], 'exchange');
      expect(invokeCalls[0].$2['code'], 'auth-code-42');
      expect(invokeCalls[0].$2['code_verifier'], validVerifier);
      expect(invokeCalls[0].$2['redirect_uri'], 'appmacros://garmin/callback');
    });

    test('limpia verifier/state tras el exchange con éxito', () async {
      await storeVerifierAndState();
      await buildService().exchangeCode(
        code: 'auth-code-42',
        state: validState,
        expectedState: validState,
      );
      final storage = const FlutterSecureStorage();
      expect(
        await storage.read(key: 'garmin_code_verifier:$testUserId'),
        isNull,
      );
      expect(await storage.read(key: 'garmin_state:$testUserId'), isNull);
    });

    test('rechaza si el estado no coincide (anti-CSRF)', () async {
      await storeVerifierAndState();
      final result = await buildService().exchangeCode(
        code: 'auth-code-42',
        state: 'otro-state',
        expectedState: validState,
      );
      expect(result, isA<GarminExchangeError>());
      expect(invokeCalls, isEmpty); // no hay llamada a la función
    });

    test('rechaza si el code está vacío', () async {
      await storeVerifierAndState();
      final result = await buildService().exchangeCode(
        code: '',
        state: validState,
        expectedState: validState,
      );
      expect(result, isA<GarminExchangeError>());
      expect(invokeCalls, isEmpty);
    });

    test('mapea response con ok=false a error con mensaje amigable', () async {
      await storeVerifierAndState();
      invokeHandler = (name, body) => const FunctionResponse(
            data: {'ok': false, 'code': 'invalid_grant'},
            status: 400,
          );
      final result = await buildService().exchangeCode(
        code: 'auth-code-42',
        state: validState,
        expectedState: validState,
      );
      expect(result, isA<GarminExchangeError>());
      expect((result as GarminExchangeError).message,
          contains('ha caducado'));
    });

    test('devuelve error si no hay verifier guardado', () async {
      // No llamamos a storeVerifierAndState → storage vacío.
      final result = await buildService().exchangeCode(
        code: 'auth-code-42',
        state: validState,
        expectedState: validState,
      );
      expect(result, isA<GarminExchangeError>());
      expect(invokeCalls, isEmpty);
    });
  });

  group('readPersistedState', () {
    test('devuelve el state guardado', () async {
      await storeVerifierAndState(state: 'mi-state');
      expect(await buildService().readPersistedState(), 'mi-state');
    });

    test('devuelve null si no hay flujo en curso', () async {
      expect(await buildService().readPersistedState(), isNull);
    });
  });
}
