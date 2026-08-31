import 'dart:convert';

import 'package:app_macros/features/scanner/data/food_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/fake_supabase_http.dart';

/// Tarea 4.7-A: borrado protegido de alimentos.
/// `ON DELETE RESTRICT` de `dish_ingredients.food_id` (23503) debe
/// convertirse en [FoodInUseException] y no tragarse ni re-lanzar crudo.
void main() {
  late FakeSupabase fake;
  late FoodRepository repo;

  setUp(() async {
    fake = FakeSupabase(handler: (request) {
      return fakeJsonResponse('[]', 200, request: request);
    });
    await fake.signIn();
    repo = FoodRepository(supabase: fake.client);
    fake.requests.clear(); // La autenticación de signIn() no cuenta.
  });

  group('FoodRepository.deleteFood', () {
    test('elimina con DELETE filtrado por id', () async {
      await repo.deleteFood('food-1');

      expect(fake.requests, hasLength(1));
      final req = fake.requests.single;
      expect(req.method, 'DELETE');
      expect(req.url.path, '/rest/v1/foods');
      expect(req.url.queryParameters['id'], 'eq.food-1');
    });

    test('convierte la violación de FK (code 23503) en FoodInUseException',
        () async {
      fake.handler = (request) {
        return fakeJsonResponse(
          jsonEncode({
            'code': '23503',
            'message': 'update or delete on table "foods" violates foreign '
                'key constraint "dish_ingredients_food_id_fkey"',
            'details': 'Key (id)=(food-1) is still referenced from table '
                '"dish_ingredients".',
          }),
          409,
          request: request,
        );
      };

      await expectLater(
        repo.deleteFood('food-1'),
        throwsA(isA<FoodInUseException>()
            .having((e) => e.foodId, 'foodId', 'food-1')),
      );
    });

    test('re-lanza cualquier otro error de PostgREST', () async {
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
        repo.deleteFood('food-1'),
        throwsA(isA<PostgrestException>()
            .having((e) => e.code, 'code', '42P01')),
      );
    });
  });

  group('FoodRepository.isForeignKeyViolation', () {
    test('true solo para el código PostgreSQL 23503', () {
      expect(
        FoodRepository.isForeignKeyViolation(
          const PostgrestException(message: 'e', code: '23503'),
        ),
        isTrue,
      );
      expect(
        FoodRepository.isForeignKeyViolation(
          const PostgrestException(message: 'e', code: '23504'),
        ),
        isFalse,
      );
      expect(FoodRepository.isForeignKeyViolation(Exception('boom')), isFalse);
    });
  });
}