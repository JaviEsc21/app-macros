import 'dart:convert';

import 'package:app_macros/core/models/food.dart';
import 'package:app_macros/features/scanner/data/food_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/fake_supabase_http.dart';

/// "Editar alimento personal": UPDATE de `foods` con solo las columnas
/// editables. source/external_id/image_url/user_id se preservan en BD (no van
/// en el body) y el filtro `user_id` restringe el UPDATE al dueño.
void main() {
  late FakeSupabase fake;
  late FoodRepository repo;

  const food = Food(
    id: 'f1',
    name: 'Pollo a la plancha',
    brand: 'Carnes Don Pepe',
    source: FoodSource.user,
    externalId: 'ext-123',
    servingSizeG: 120,
    caloriesKcal: 250,
    proteinG: 35.5,
    carbsG: 2,
    fatG: 11.5,
    fiberG: 0,
    sugarG: 0.5,
    sodiumMg: 300,
    imageUrl: 'http://img/pollo.png',
    category: 'protein',
  );

  setUp(() async {
    fake = FakeSupabase(
      handler: (request) {
        // UPDATE con representación: al menos una fila para que no sea 0.
        return fakeJsonResponse('[{"id":"f1"}]', 200, request: request);
      },
    );
    await fake.signIn();
    repo = FoodRepository(supabase: fake.client);
    fake.requests.clear(); // La autenticación de signIn() no cuenta.
  });

  group('FoodRepository.updateFood', () {
    test(
      'hace UPDATE filtrado por id y user_id con solo columnas editables',
      () async {
        await repo.updateFood(food);

        expect(fake.requests, hasLength(1));
        final req = fake.requests.single;
        expect(req.method, 'PATCH');
        expect(req.url.path, '/rest/v1/foods');
        expect(req.url.queryParameters['id'], 'eq.f1');
        expect(req.url.queryParameters['user_id'], 'eq.user-123');

        final body = jsonDecode(req.body) as Map<String, dynamic>;
        expect(body, {
          'name': 'Pollo a la plancha',
          'brand': 'Carnes Don Pepe',
          'serving_size_g': 120,
          'calories_kcal': 250,
          'protein_g': 35.5,
          'carbs_g': 2,
          'fat_g': 11.5,
          'fiber_g': 0,
          'sugar_g': 0.5,
          'sodium_mg': 300,
          'category': 'protein',
        });
        // Metadatos de origen NO se escriben (se preservan con el UPDATE parcial).
        expect(body.containsKey('source'), isFalse);
        expect(body.containsKey('external_id'), isFalse);
        expect(body.containsKey('image_url'), isFalse);
        expect(body.containsKey('user_id'), isFalse);
      },
    );

    test('hace UPDATE con brand null y category desde el modelo', () async {
      const foodNoBrand = Food(
        id: 'f1',
        name: 'Avena',
        source: FoodSource.user,
        servingSizeG: 100,
        caloriesKcal: 350,
        category: 'carbs',
      );

      await repo.updateFood(foodNoBrand);

      final req = fake.requests.single;
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body['brand'], isNull);
      expect(body['category'], 'carbs');
    });

    test('sin sesión lanza StateError y no manda ningún request', () async {
      final noSessionFake = FakeSupabase(
        handler: (request) => fakeJsonResponse('[]', 200, request: request),
        userId: null,
      );
      final noSessionRepo = FoodRepository(supabase: noSessionFake.client);

      await expectLater(
        noSessionRepo.updateFood(food),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'No autenticado',
          ),
        ),
      );
      expect(noSessionFake.requests, isEmpty);
    });

    test('re-lanza cualquier error de PostgREST', () async {
      fake.handler = (request) {
        return fakeJsonResponse(
          jsonEncode({
            'code': '42P01',
            'message': 'relation "foods" does not exist',
          }),
          404,
          request: request,
        );
      };

      await expectLater(
        repo.updateFood(food),
        throwsA(
          isA<PostgrestException>().having((e) => e.code, 'code', '42P01'),
        ),
      );
    });

    test(
      'UPDATE de 0 filas lanza StateError "Alimento no encontrado"',
      () async {
        // 0 filas afectadas: el id no existe en la BD (p.ej. id temporal
        // `fatsecret_*` guardado con source user). No debe dar falso éxito.
        fake.handler = (request) {
          return fakeJsonResponse('[]', 200, request: request);
        };

        await expectLater(
          repo.updateFood(food),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              'Alimento no encontrado',
            ),
          ),
        );
        // El UPDATE sí se mandó (filtrado), solo que no afectó filas.
        expect(fake.requests, hasLength(1));
        expect(fake.requests.single.method, 'PATCH');
      },
    );
  });
}
