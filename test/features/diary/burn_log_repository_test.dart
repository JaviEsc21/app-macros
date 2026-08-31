import 'dart:convert';

import 'package:app_macros/features/diary/data/burn_log_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_supabase_http.dart';

/// Decisión D8 + verificación de contratos formales de `burn_logs`
/// (RLS con `user_id` explícito, un valor por día con upsert y fuente manual).
void main() {
  late FakeSupabase fake;

  BurnLogRepository buildRepository([FakeSupabase? supabase]) =>
      BurnLogRepository(supabase: (supabase ?? fake).client);

  setUp(() async {
    fake = FakeSupabase(handler: (request) {
      return fakeJsonResponse('[]', 200, request: request);
    });
    await fake.signIn();
    fake.requests.clear();
  });

  group('BurnLogRepository.getForDate', () {
    test('consulta con user_id y logged_date, y devuelve null sin filas',
        () async {
      final repo = buildRepository();
      fake.handler = (request) =>
          fakeJsonResponse('[]', 200, request: request);

      expect(await repo.getForDate(DateTime(2026, 8, 30)), isNull);

      final req = fake.requests.single;
      expect(req.url.path, '/rest/v1/burn_logs');
      expect(req.url.queryParameters['user_id'], 'eq.$fakeAuthUserId');
      expect(req.url.queryParameters['logged_date'], 'eq.2026-08-30');
    });

    test('parsea la fila en BurnEntry', () async {
      final repo = buildRepository();
      fake.handler = (request) => fakeJsonResponse(
            jsonEncode([
              {
                'id': 'b-1',
                'user_id': fakeAuthUserId,
                'logged_date': '2026-08-30',
                'calories_kcal': 450,
                'source': 'manual',
                'garmin_summary_id': null,
              },
            ]),
            200,
            request: request,
          );

      final burn = await repo.getForDate(DateTime(2026, 8, 30));

      expect(burn, isNotNull);
      expect(burn!.id, 'b-1');
      expect(burn.caloriesKcal, 450);
      expect(burn.sourceLabel, 'Manual');
      expect(burn.loggedDate, DateTime(2026, 8, 30));
    });

    test('lanza BurnRepoException si la consulta falla', () async {
      final repo = buildRepository();
      fake.handler = (request) =>
          fakeJsonResponse('Internal error', 500, request: request);

      await expectLater(
        repo.getForDate(DateTime(2026, 8, 30)),
        throwsA(isA<BurnRepoException>()),
      );
    });

    test('devuelve null sin sesión (no toca la red)', () async {
      final anon = FakeSupabase(
        handler: (request) => fakeJsonResponse('[]', 200, request: request),
      );
      final repo = BurnLogRepository(supabase: anon.client);

      expect(await repo.getForDate(DateTime(2026, 8, 30)), isNull);
      expect(anon.requests, isEmpty);
    });
  });

  group('BurnLogRepository.upsertManual', () {
    test('POST upsert con on_conflict, user_id, logged_date y source manual',
        () async {
      final repo = buildRepository();
      fake.handler = (request) =>
          fakeJsonResponse('[]', 201, request: request);

      await repo.upsertManual(
        caloriesKcal: 450,
        date: DateTime(2026, 8, 30),
      );

      expect(fake.requests, hasLength(1));
      final req = fake.requests.single;
      expect(req.method, 'POST');
      expect(req.url.path, '/rest/v1/burn_logs');
      expect(req.url.queryParameters['on_conflict'], 'user_id,logged_date');
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body['user_id'], fakeAuthUserId);
      expect(body['logged_date'], '2026-08-30');
      expect(body['calories_kcal'], 450);
      expect(body['source'], 'manual');
      expect(body['garmin_summary_id'], isNull);
    });

    test('lanza StateError sin sesión (no toca la red)', () async {
      final anon = FakeSupabase(
        handler: (request) => fakeJsonResponse('X', 500, request: request),
      );
      final repo = BurnLogRepository(supabase: anon.client);

      await expectLater(
        repo.upsertManual(
          caloriesKcal: 450,
          date: DateTime(2026, 8, 30),
        ),
        throwsStateError,
      );
      expect(anon.requests, isEmpty);
    });

    test('lanza BurnRepoException si el upsert falla', () async {
      final repo = buildRepository();
      fake.handler = (request) =>
          fakeJsonResponse('Internal error', 500, request: request);

      await expectLater(
        repo.upsertManual(
          caloriesKcal: 450,
          date: DateTime(2026, 8, 30),
        ),
        throwsA(isA<BurnRepoException>()),
      );
    });
  });

  group('BurnLogRepository.deleteForDate', () {
    test('DELETE filtrado por user_id y logged_date (RLS)', () async {
      final repo = buildRepository();
      fake.handler = (request) =>
          fakeJsonResponse('[]', 200, request: request);

      await repo.deleteForDate(DateTime(2026, 8, 30));

      final req = fake.requests.single;
      expect(req.method, 'DELETE');
      expect(req.url.path, '/rest/v1/burn_logs');
      expect(req.url.queryParameters['user_id'], 'eq.$fakeAuthUserId');
      expect(req.url.queryParameters['logged_date'], 'eq.2026-08-30');
    });

    test('no hace nada sin sesión', () async {
      final anon = FakeSupabase(
        handler: (request) => fakeJsonResponse('[]', 200, request: request),
      );
      final repo = BurnLogRepository(supabase: anon.client);

      await repo.deleteForDate(DateTime(2026, 8, 30));
      expect(anon.requests, isEmpty);
    });
  });
}
