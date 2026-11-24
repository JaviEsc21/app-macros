import 'dart:convert';

import 'package:app_macros/core/models/user_profile.dart';
import 'package:app_macros/features/settings/data/profile_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_supabase_http.dart';

/// Repositorio del perfil sobre un Supabase real con HTTP mock.
/// Verifica el parseo de `get()` y el mapeo de campos en `update()`.
void main() {
  late FakeSupabase fake;

  ProfileRepository buildRepository([FakeSupabase? supabase]) =>
      ProfileRepository(supabase: (supabase ?? fake).client);

  setUp(() async {
    fake = FakeSupabase(
      handler: (request) {
        return fakeJsonResponse('null', 200, request: request);
      },
    );
    await fake.signIn();
    fake.requests.clear();
  });

  group('ProfileRepository.getProfileRow', () {
    test('filtra por id del usuario actual', () async {
      final repo = buildRepository();
      fake.handler = (request) =>
          fakeJsonResponse('null', 200, request: request);

      expect(await repo.getProfileRow(), isNull);

      final req = fake.requests.single;
      expect(req.url.path, '/rest/v1/profiles');
      expect(req.url.queryParameters['id'], 'eq.$fakeAuthUserId');
    });

    test('devuelve null sin sesión (ni toca la red)', () async {
      final anon = FakeSupabase(
        handler: (request) => fakeJsonResponse('null', 200, request: request),
      );
      final repo = ProfileRepository(supabase: anon.client);

      expect(await repo.getProfileRow(), isNull);
      expect(anon.requests, isEmpty);
    });
  });

  group('ProfileRepository.get', () {
    test('parsea la fila en UserProfile (nombres y macro_split)', () async {
      final repo = buildRepository();
      fake.handler = (request) => fakeJsonResponse(
        jsonEncode({
          'id': fakeAuthUserId,
          'email': 'test@example.com',
          'full_name': 'Test User',
          'sex': 'female',
          'birth_date': '1990-05-20',
          'height_cm': 165.0,
          'activity_level': 'very',
          'goal': 'lose',
          'target_weight_kg': 58.0,
          'macro_split': {'protein_g_per_kg': 2.2, 'fat_g_per_kg': 0.8},
        }),
        200,
        request: request,
      );

      final profile = await repo.get();

      expect(profile, isNotNull);
      expect(profile!.fullName, 'Test User');
      expect(profile.sex, Sex.female);
      expect(profile.birthDate, DateTime(1990, 5, 20));
      expect(profile.activityLevel, ActivityLevel.very);
      expect(profile.goal, Goal.cut);
      expect(profile.targetWeightKg, 58.0);
      expect(profile.macroSplit.proteinGPerKg, 2.2);
      expect(profile.macroSplit.fatGPerKg, 0.8);
    });

    test('devuelve null sin fila', () async {
      final repo = buildRepository();
      fake.handler = (request) =>
          fakeJsonResponse('null', 200, request: request);

      expect(await repo.get(), isNull);
    });
  });

  group('ProfileRepository.update', () {
    test('mapea solo los campos no-null + id del usuario (update)', () async {
      final repo = buildRepository();
      fake.handler = (request) => fakeJsonResponse('[]', 200, request: request);

      await repo.update(
        fullName: 'Nuevo',
        sex: Sex.female,
        birthDate: DateTime(1992, 3, 15),
        heightCm: 170.5,
        activityLevel: ActivityLevel.light,
        goal: Goal.cleanBulk,
        macroSplit: const MacroSplit(proteinGPerKg: 2.0, fatGPerKg: 1.0),
      );

      expect(fake.requests, hasLength(1));
      final req = fake.requests.single;
      // UPDATE (PATCH) filtrado por el id del usuario; un upsert parcial
      // fallaba por los NOT NULL de `profiles` (email, sex, birth_date…).
      expect(req.method, 'PATCH');
      expect(req.url.path, '/rest/v1/profiles');
      expect(req.url.queryParameters['id'], 'eq.$fakeAuthUserId');
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body['id'], fakeAuthUserId);
      expect(body['full_name'], 'Nuevo');
      expect(body['sex'], 'female');
      expect(body['birth_date'], '1992-03-15'); // YYYY-MM-DD sin hora
      expect(body['height_cm'], 170.5);
      expect(body['activity_level'], 'light');
      expect(body['goal'], 'cleanBulk');
      expect(body['macro_split'], {
        'protein_g_per_kg': 2.0,
        'fat_g_per_kg': 1.0,
      });
    });

    test('no envía campos nulos', () async {
      final repo = buildRepository();
      fake.handler = (request) => fakeJsonResponse('[]', 200, request: request);

      // Solo cambia la altura → solo `height_cm` (y `id`) en el payload.
      await repo.update(heightCm: 175.0);

      final body =
          jsonDecode(fake.requests.single.body) as Map<String, dynamic>;
      expect(body.keys.toSet(), {'id', 'height_cm'});
      expect(body['height_cm'], 175.0);
    });

    test('incluye target_weight_kg cuando se pasa', () async {
      final repo = buildRepository();
      fake.handler = (request) => fakeJsonResponse('[]', 200, request: request);

      await repo.update(targetWeightKg: 75.5);

      final req = fake.requests.single;
      expect(req.method, 'PATCH');
      expect(req.url.path, '/rest/v1/profiles');
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body['target_weight_kg'], 75.5);
    });

    test('lanza StateError sin sesión', () async {
      final anon = FakeSupabase(
        handler: (request) => fakeJsonResponse('[]', 200, request: request),
      );
      final repo = ProfileRepository(supabase: anon.client);

      await expectLater(repo.update(heightCm: 170), throwsStateError);
      expect(anon.requests, isEmpty);
    });
  });
}
