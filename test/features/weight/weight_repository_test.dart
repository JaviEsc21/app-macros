import 'dart:convert';

import 'package:app_macros/features/weight/data/weight_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_supabase_http.dart';

/// Tarea 5.1-C: repositorio de peso sobre un Supabase real con HTTP mock.
/// Verifica los contratos formales de `weight_logs` (RLS con `user_id`
/// explícito, orden DESC por `logged_at`, límites y `source='manual'`).
void main() {
  late FakeSupabase fake;

  WeightRepository buildRepository([FakeSupabase? supabase]) =>
      WeightRepository(supabase: (supabase ?? fake).client);

  setUp(() async {
    fake = FakeSupabase(handler: (request) {
      return fakeJsonResponse('[]', 200, request: request);
    });
    await fake.signIn();
    fake.requests.clear();
  });

  group('WeightRepository.getLast30Days', () {
    test('solo del usuario (RLS), DESC por logged_at, filtro 30 días y límite 200', () async {
      final repo = buildRepository();
      fake.handler = (request) =>
          fakeJsonResponse('[]', 200, request: request);

      expect(await repo.getLast30Days(), isEmpty);

      final req = fake.requests.single;
      expect(req.url.path, '/rest/v1/weight_logs');
      expect(req.url.queryParameters['user_id'], 'eq.$fakeAuthUserId');
      expect(req.url.queryParameters['order'], 'logged_at.desc.nullslast');
      // Ventana de 30 días: logged_at >= hoy−29d (el valor exacto es dinámico).
      final since = req.url.queryParameters['logged_at'];
      expect(since, isNotNull);
      expect(since!.startsWith('gte.'), isTrue,
          reason: 'debe filtrar por logged_at >= inicio de la ventana');
      expect(req.url.queryParameters['limit'], '200');
    });

    test('parsea las filas en WeightEntry (int y double)', () async {
      final repo = buildRepository();
      fake.handler = (request) => fakeJsonResponse(
            jsonEncode([
              {
                'id': 'w-2',
                'weight_kg': 79, // int
                'source': 'manual',
                'garmin_summary_id': null,
                'garmin_timestamp': null,
                'logged_at': '2026-08-26T07:30:00.000Z',
              },
              {
                'id': 'w-1',
                'weight_kg': 80.5,
                'source': 'garmin',
                'garmin_summary_id': 'gs-1',
                'garmin_timestamp': '2026-08-25T06:00:00.000Z',
                'logged_at': '2026-08-25T06:00:00.000Z',
              },
            ]),
            200,
            request: request,
          );

      final entries = await repo.getLast30Days();

      expect(entries, hasLength(2));
      expect(entries[0].weightKg, 79.0);
      expect(entries[0].sourceLabel, 'Manual');
      expect(entries[1].weightKg, 80.5);
      expect(entries[1].source, 'garmin');
      expect(entries[1].garminSummaryId, 'gs-1');
      expect(entries[1].loggedAt, DateTime.parse('2026-08-25T06:00:00.000Z'));
    });

    test('lanza WeightRepoException si la consulta falla', () async {
      final repo = buildRepository();
      fake.handler = (request) =>
          fakeJsonResponse('Internal error', 500, request: request);

      await expectLater(
        repo.getLast30Days(),
        throwsA(isA<WeightRepoException>()),
      );
    });

    test('retorna lista vacía sin sesión', () async {
      final anon = FakeSupabase(
        handler: (request) => fakeJsonResponse('[]', 200, request: request),
      );
      final repo = WeightRepository(supabase: anon.client);

      expect(await repo.getLast30Days(), isEmpty);
      expect(anon.requests, isEmpty); // ni siquiera tocó la red
    });
  });

  group('WeightRepository.getLatest', () {
    test('pide 1 fila DESC y devuelve null sin registros', () async {
      final repo = buildRepository();
      fake.handler = (request) =>
          fakeJsonResponse('[]', 200, request: request);

      expect(await repo.getLatest(), isNull);

      final req = fake.requests.single;
      expect(req.url.path, '/rest/v1/weight_logs');
      expect(req.url.queryParameters['user_id'], 'eq.$fakeAuthUserId');
      expect(req.url.queryParameters['order'], 'logged_at.desc.nullslast');
      expect(req.url.queryParameters['limit'], '1');
    });

    test('devuelve el registro más reciente', () async {
      final repo = buildRepository();
      fake.handler = (request) => fakeJsonResponse(
            jsonEncode([
              {
                'id': 'w-9',
                'weight_kg': 78.2,
                'source': 'manual',
                'garmin_summary_id': null,
                'garmin_timestamp': null,
                'logged_at': '2026-08-27T07:00:00.000Z',
              },
            ]),
            200,
            request: request,
          );

      final latest = await repo.getLatest();

      expect(latest, isNotNull);
      expect(latest!.id, 'w-9');
      expect(latest.weightKg, 78.2);
    });

    test('lanza WeightRepoException si la consulta falla', () async {
      final repo = buildRepository();
      fake.handler = (request) =>
          fakeJsonResponse('Internal error', 500, request: request);

      await expectLater(
        repo.getLatest(),
        throwsA(isA<WeightRepoException>()),
      );
    });
  });

  group('WeightRepository.addManual', () {
    test('inserta con user_id, source=manual y logged_at en UTC ISO', () async {
      final repo = buildRepository();
      fake.handler = (request) =>
          fakeJsonResponse('[]', 201, request: request);

      await repo.addManual(78.5, DateTime.utc(2026, 8, 27, 7, 30));

      expect(fake.requests, hasLength(1));
      final req = fake.requests.single;
      expect(req.method, 'POST');
      expect(req.url.path, '/rest/v1/weight_logs');
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body['user_id'], fakeAuthUserId);
      expect(body['weight_kg'], 78.5);
      expect(body['source'], 'manual');
      expect(body['garmin_summary_id'], isNull);
      expect(body['garmin_timestamp'], isNull);
      expect(body['logged_at'], '2026-08-27T07:30:00.000Z');
    });

    test('lanza StateError sin sesión (no toca la red)', () async {
      final anon = FakeSupabase(
        handler: (request) => fakeJsonResponse('X', 500, request: request),
      );
      final repo = WeightRepository(supabase: anon.client);

      await expectLater(
        repo.addManual(80.0, DateTime.now()),
        throwsStateError,
      );
      expect(anon.requests, isEmpty);
    });

    test('lanza WeightRepoException si la inserción falla', () async {
      final repo = buildRepository();
      fake.handler = (request) =>
          fakeJsonResponse('Internal error', 500, request: request);

      await expectLater(
        repo.addManual(80.0, DateTime.now()),
        throwsA(isA<WeightRepoException>()),
      );
    });
  });

  group('WeightRepository.deleteEntry', () {
    test('filtra por id y user_id (RLS)', () async {
      final repo = buildRepository();
      fake.handler = (request) =>
          fakeJsonResponse('[]', 200, request: request);

      await repo.deleteEntry('w-5');

      final req = fake.requests.single;
      expect(req.method, 'DELETE');
      expect(req.url.path, '/rest/v1/weight_logs');
      expect(req.url.queryParameters['id'], 'eq.w-5');
      expect(req.url.queryParameters['user_id'], 'eq.$fakeAuthUserId');
    });

    test('no hace nada sin sesión', () async {
      final anon = FakeSupabase(
        handler: (request) => fakeJsonResponse('[]', 200, request: request),
      );
      final repo = WeightRepository(supabase: anon.client);

      await repo.deleteEntry('w-5');
      expect(anon.requests, isEmpty);
    });
  });
}