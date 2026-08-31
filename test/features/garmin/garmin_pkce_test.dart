import 'dart:convert';

import 'package:app_macros/features/garmin/data/garmin_oauth_service.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';

/// Tarea 5.4: tests unitarios del PKCE (RFC 7636) del OAuth Garmin.
///
/// Verifica que:
///  - `generateCodeVerifier` produce strings de la longitud pedida dentro del
///    rango 43–128 y solo con caracteres del charset RFC 7636
///    `[A-Za-z0-9-._~]`.
///  - `codeChallengeFromVerifier` devuelve el base64url (sin padding) del
///    SHA-256 del verifier, de forma determinista.
void main() {
  group('generateCodeVerifier', () {
    test('genera un string no vacío y de la longitud por defecto (64)', () {
      final svc = GarminOAuthService();
      final v = svc.generateCodeVerifier();
      expect(v.length, inInclusiveRange(43, 128));
    });

    test('longitud configurable respeta norma 43–128', () {
      final svc = GarminOAuthService();
      expect(svc.generateCodeVerifier(length: 43).length, 43);
      expect(svc.generateCodeVerifier(length: 128).length, 128);
    });

    test('solo usa el charset RFC 7636 [A-Za-z0-9-._~]', () {
      final svc = GarminOAuthService();
      final charset = RegExp(r'^[A-Za-z0-9\-._~]+$');
      for (var i = 0; i < 50; i++) {
        final v = svc.generateCodeVerifier();
        expect(v, matches(charset));
      }
    });

    test('genera valores distintos (aleatoriedad)', () {
      final svc = GarminOAuthService();
      final a = svc.generateCodeVerifier();
      final b = svc.generateCodeVerifier();
      expect(a, isNot(equals(b)));
    });
  });

  group('codeChallengeFromVerifier', () {
    test('es base64url sin padding del SHA-256 del verifier', () {
      const verifier = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
      final digest =
          crypto.sha256.convert(utf8.encode(verifier)).bytes;
      final expected = base64Url.encode(digest).replaceAll('=', '');
      expect(GarminOAuthService.codeChallengeFromVerifier(verifier), expected);
    });

    test('es determinista para un verifier fijo', () {
      const verifier = '1234567890123456789012345678901234567890123456';
      final a = GarminOAuthService.codeChallengeFromVerifier(verifier);
      final b = GarminOAuthService.codeChallengeFromVerifier(verifier);
      expect(a, equals(b));
    });

    test('dos verifiers distintos producen challenges distintos', () {
      final a = GarminOAuthService.codeChallengeFromVerifier(
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa');
      final b = GarminOAuthService.codeChallengeFromVerifier(
          'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb');
      expect(a, isNot(equals(b)));
    });
  });

  group('buildAuthorizeUrl', () {
    test('incluye los parámetros OAuth2 + PKCE requeridos', () {
      final svc = GarminOAuthService();
      final url = Uri.parse(svc.buildAuthorizeUrl(
        codeChallenge: 'challenge',
        state: 'state123',
      ));
      expect(url.queryParameters['response_type'], 'code');
      expect(url.queryParameters['code_challenge_method'], 'S256');
      expect(url.queryParameters['code_challenge'], 'challenge');
      expect(url.queryParameters['state'], 'state123');
      expect(url.queryParameters['redirect_uri'],
          'appmacros://garmin/callback');
      expect(url.queryParameters.containsKey('client_id'), isTrue);
      expect(url.queryParameters.containsKey('scope'), isTrue);
    });
  });
}
