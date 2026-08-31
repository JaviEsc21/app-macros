import 'dart:convert';

import 'package:app_macros/core/models/day_diary.dart';
import 'package:app_macros/core/models/food.dart';
import 'package:app_macros/core/models/meal_entry.dart';
import 'package:app_macros/features/diary/data/meal_log_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_supabase_http.dart';

/// Tarea 4.7-C: repositorio del diario sobre un Supabase real con HTTP mock.
/// Verifica contratos formales (convención `quantity_g = 100 → 1 ración`,
/// XOR `food_id`/`dish_id`, fechas 'YYYY-MM-DD', RLS con `user_id`).
void main() {
  late FakeSupabase fake;

  MealLogRepository buildRepository([FakeSupabase? supabase]) =>
      MealLogRepository(supabase: (supabase ?? fake).client);

  setUp(() async {
    fake = FakeSupabase(handler: (request) {
      return fakeJsonResponse('[]', 200, request: request);
    });
    await fake.signIn();
    fake.requests.clear();
  });

  group('MealLogRepository.logFood', () {
    test('calcula el snapshot con (grams/serving) * macro y redondea a 2', () async {
      final repo = buildRepository();
      const food = Food(
        id: 'food-1',
        name: 'Pollo a la plancha',
        source: FoodSource.user,
        servingSizeG: 100,
        caloriesKcal: 200,
        proteinG: 30,
        carbsG: 0,
        fatG: 8,
      );
      fake.handler = (request) {
        expect(request.method, 'POST');
        expect(request.url.path, '/rest/v1/meal_logs');
        return fakeJsonResponse('[]', 201, request: request);
      };

      await repo.logFood(
        food: food,
        mealType: MealType.lunch,
        quantityG: 150,
        date: DateTime(2026, 8, 27),
      );

      expect(fake.requests, hasLength(1));
      final body = jsonDecode(fake.requests.single.body) as Map<String, dynamic>;
      expect(body['user_id'], fakeAuthUserId);
      expect(body['food_id'], 'food-1');
      expect(body['dish_id'], isNull); // XOR: alimento directo → dish NULL
      expect(body['meal_type'], 'lunch');
      expect(body['quantity_g'], 150);
      // factor = 150/100 = 1.5
      expect(body['logged_calories_kcal'], 300.0);
      expect(body['logged_protein_g'], 45.0);
      expect(body['logged_carbs_g'], 0.0);
      expect(body['logged_fat_g'], 12.0);
      expect(body['logged_date'], '2026-08-27');
    });

    test('escala por serving_size_g del alimento (no solo por 100)', () async {
      final repo = buildRepository();
      const food = Food(
        id: 'food-2',
        name: 'Avena',
        source: FoodSource.user,
        servingSizeG: 40,
        caloriesKcal: 148,
        proteinG: 5,
        carbsG: 25,
        fatG: 3,
      );
      fake.handler = (request) =>
          fakeJsonResponse('[]', 201, request: request);

      await repo.logFood(
        food: food,
        mealType: MealType.breakfast,
        quantityG: 60,
        date: DateTime(2026, 8, 27),
      );

      final body = jsonDecode(fake.requests.single.body) as Map<String, dynamic>;
      // factor = 60/40 = 1.5
      expect(body['logged_calories_kcal'], 222.0); // 1.5 * 148
      expect(body['logged_protein_g'], 7.5);
      expect(body['logged_carbs_g'], 37.5);
      expect(body['logged_fat_g'], 4.5);
    });

    test('lanza StateError sin sesión (no toca la red)', () async {
      final anon = buildRepository(
        FakeSupabase(handler: (request) => fakeJsonResponse('X', 500, request: request)),
      );
      await expectLater(
        anon.logFood(
          food: const Food(
            id: 'f',
            name: 'X',
            source: FoodSource.user,
            caloriesKcal: 1,
          ),
          mealType: MealType.snack,
          quantityG: 100,
          date: DateTime(2026, 8, 27),
        ),
        throwsStateError,
      );
    });
  });

  group('MealLogRepository.logDish', () {
    test('carga el platillo y registra factor quantity_g/100 (R2)', () async {
      final repo = buildRepository();
      fake.handler = (request) {
        if (request.url.path == '/rest/v1/dishes') {
          return fakeJsonResponse(
            jsonEncode({
              'id': 'dish-1',
              'user_id': fakeAuthUserId,
              'name': 'Pasta con pollo',
              'servings': 2,
              'total_calories_kcal': 333.33,
              'total_protein_g': 25.25,
              'total_carbs_g': 45.45,
              'total_fat_g': 9.09,
            }),
            200,
            request: request,
          );
        }
        return fakeJsonResponse('[]', 201, request: request);
      };

      await repo.logDish(
        dishId: 'dish-1',
        quantityG: 150,
        date: DateTime(2026, 8, 27),
        mealType: MealType.dinner,
      );

      expect(fake.requests, hasLength(2));

      // 1) Consulta del platillo con single() → Accept de objeto.
      final dishReq = fake.requests.first;
      expect(dishReq.method, 'GET');
      expect(dishReq.url.path, '/rest/v1/dishes');
      expect(dishReq.url.queryParameters['id'], 'eq.dish-1');
      expect(dishReq.headers['Accept'], 'application/vnd.pgrst.object+json');

      // 2) Insert con factor 1.5 y redondeo a 2 decimales.
      final insertIter = fake.requests[1];
      expect(insertIter.method, 'POST');
      expect(insertIter.url.path, '/rest/v1/meal_logs');
      final body = jsonDecode(insertIter.body) as Map<String, dynamic>;
      expect(body['dish_id'], 'dish-1');
      expect(body['food_id'], isNull); // XOR: platillo → food NULL
      expect(body['meal_type'], 'dinner');
      expect(body['quantity_g'], 150);
      expect(body['logged_calories_kcal'], 500.0); // round2(333.33×1.5)
      expect(body['logged_protein_g'], 37.88); // round2(25.25×1.5)
      expect(body['logged_carbs_g'], 68.18); // round2(45.45×1.5)
      expect(body['logged_fat_g'], 13.64); // round2(9.09×1.5)
      expect(body['logged_date'], '2026-08-27');
    });

    test('lanza StateError si el platillo no existe (objeto vacío)', () async {
      final repo = buildRepository();
      fake.handler = (request) {
        if (request.url.path == '/rest/v1/dishes') {
          return fakeJsonResponse('{}', 200, request: request);
        }
        return fakeJsonResponse('[]', 201, request: request);
      };

      await expectLater(
        repo.logDish(
          dishId: 'nope',
          quantityG: 100,
          date: DateTime(2026, 8, 27),
          mealType: MealType.lunch,
        ),
        throwsStateError,
      );
    });
  });

  group('MealLogRepository.getLogsForDate', () {
    final date = DateTime(2026, 8, 27);

    test('resuelve nombres con IN (sin N+1) y conserva el orden', () async {
      final repo = buildRepository();
      fake.handler = (request) {
        switch (request.url.path) {
          case '/rest/v1/meal_logs':
            return fakeJsonResponse(
              jsonEncode([
                {
                  'id': 'log-1',
                  'meal_type': 'breakfast',
                  'dish_id': null,
                  'food_id': 'f1',
                  'quantity_g': 150.0,
                  'logged_calories_kcal': 300.0,
                  'logged_protein_g': 15.0,
                  'logged_carbs_g': 30.0,
                  'logged_fat_g': 7.5,
                  'logged_date': '2026-08-27',
                },
                {
                  'id': 'log-2',
                  'meal_type': 'breakfast',
                  'dish_id': null,
                  'food_id': 'f1',
                  'quantity_g': 100.0,
                  'logged_calories_kcal': 200.0,
                  'logged_protein_g': 10.0,
                  'logged_carbs_g': 20.0,
                  'logged_fat_g': 5.0,
                  'logged_date': '2026-08-27',
                },
                {
                  'id': 'log-3',
                  'meal_type': 'dinner',
                  'dish_id': 'd1',
                  'food_id': null,
                  'quantity_g': 100.0,
                  'logged_calories_kcal': 450.0,
                  'logged_protein_g': 30.0,
                  'logged_carbs_g': 35.0,
                  'logged_fat_g': 20.0,
                  'logged_date': '2026-08-27',
                },
              ]),
              200,
              request: request,
            );
          case '/rest/v1/dishes':
            return fakeJsonResponse(
              jsonEncode([
                {'id': 'd1', 'name': 'Pasta con pollo'},
              ]),
              200,
              request: request,
            );
          case '/rest/v1/foods':
            return fakeJsonResponse(
              jsonEncode([
                {'id': 'f1', 'name': 'Pollo a la plancha'},
              ]),
              200,
              request: request,
            );
        }
        return fakeJsonResponse('[]', 200, request: request);
      };

      final entries = await repo.getLogsForDate(date);

      expect(entries, hasLength(3));
      expect(entries.map((e) => e.name),
          ['Pollo a la plancha', 'Pollo a la plancha', 'Pasta con pollo']);
      expect(entries[0].mealType, MealType.breakfast);
      expect(entries[2].dishId, 'd1');
      expect(entries[2].dish?.name, 'Pasta con pollo');
      expect(entries[0].food?.id, 'f1');

      // Agrupación del diario (4 comidas, orden natural).
      final diary = DayDiary(date: date, entries: entries);
      expect(diary.byMealType[MealType.breakfast], hasLength(2));
      expect(diary.byMealType[MealType.dinner], hasLength(1));
      expect(diary.byMealType[MealType.lunch], isEmpty);
      expect(diary.byMealType[MealType.snack], isEmpty);
      expect(diary.totalCaloriesKcal, 950.0);
    });

    test('filtra por user_id y logged_date, y ordena por logged_at', () async {
      final repo = buildRepository();
      fake.handler = (request) => fakeJsonResponse('[]', 200, request: request);

      final entries = await repo.getLogsForDate(DateTime(2026, 8, 26));
      expect(entries, isEmpty);

      final req = fake.requests.single;
      expect(req.url.path, '/rest/v1/meal_logs');
      expect(req.url.queryParameters['user_id'], 'eq.$fakeAuthUserId');
      expect(req.url.queryParameters['logged_date'], 'eq.2026-08-26');
      expect(req.url.queryParameters['order'], 'logged_at.asc.nullslast');
    });

    test('retorna lista vacía sin sesión', () async {
      final anon = buildRepository(
        FakeSupabase(handler: (request) => fakeJsonResponse('[]', 200, request: request)),
      );
      expect(await anon.getLogsForDate(date), isEmpty);
    });

    test('retorna lista vacía si la consulta falla (catch silencioso)', () async {
      final repo = buildRepository();
      fake.handler = (request) =>
          fakeJsonResponse('Internal error', 500, request: request);
      expect(await repo.getLogsForDate(date), isEmpty);
    });
  });

  group('MealLogRepository.getAll', () {
    test('consulta sin filtro de fecha y ordena por logged_at', () async {
      final repo = buildRepository();
      fake.handler = (request) => fakeJsonResponse('[]', 200, request: request);

      expect(await repo.getAll(), isEmpty);

      final req = fake.requests.single;
      expect(req.url.path, '/rest/v1/meal_logs');
      expect(req.url.queryParameters['user_id'], 'eq.$fakeAuthUserId');
      // getAll no filtra por fecha; solo por usuario.
      expect(req.url.queryParameters.containsKey('logged_date'), isFalse);
      expect(req.url.queryParameters['order'], 'logged_at.asc.nullslast');
    });

    test('lanza MealLogRepoException ante PostgrestException (red/RLS)',
        () async {
      final repo = buildRepository();
      fake.handler = (request) =>
          fakeJsonResponse('Internal error', 500, request: request);

      await expectLater(
        repo.getAll(),
        throwsA(isA<MealLogRepoException>()),
      );
    });

    test('lanza MealLogRepoException ante otro error del SDK', () async {
      final repo = buildRepository();
      fake.handler = (request) =>
          fakeJsonResponse('Forbidden', 403, request: request);

      await expectLater(
        repo.getAll(),
        throwsA(isA<MealLogRepoException>()),
      );
    });

    test('devuelve [] sin sesión (no toca la red)', () async {
      final anonSupabase = FakeSupabase(
        handler: (request) => fakeJsonResponse('[]', 200, request: request),
      );
      final anon = MealLogRepository(supabase: anonSupabase.client);
      expect(await anon.getAll(), isEmpty);
      expect(anonSupabase.requests, isEmpty);
    });
  });

  group('MealLogRepository.deleteLog', () {
    test('borra solo la entrada del usuario (id + user_id)', () async {
      final repo = buildRepository();
      fake.handler = (request) =>
          fakeJsonResponse('[]', 200, request: request);

      await repo.deleteLog('log-9');

      final req = fake.requests.single;
      expect(req.method, 'DELETE');
      expect(req.url.path, '/rest/v1/meal_logs');
      expect(req.url.queryParameters['id'], 'eq.log-9');
      expect(req.url.queryParameters['user_id'], 'eq.$fakeAuthUserId');
    });
  });

  group('MealLogRepository.getDailyTargets', () {
    test('null si no hay filas (usuario sin onboarding)', () async {
      final repo = buildRepository();
      fake.handler = (request) =>
          fakeJsonResponse('[]', 200, request: request);

      expect(await repo.getDailyTargets(), isNull);
    });

    test('parsea las metas existentes', () async {
      final repo = buildRepository();
      fake.handler = (request) {
        expect(request.url.path, '/rest/v1/daily_targets');
        return fakeJsonResponse(
          jsonEncode([
            {
              'target_calories_kcal': 2000,
              'target_protein_g': 120.0,
              'target_carbs_g': 250.0,
              'target_fat_g': 70.0,
              'bmr_kcal': 1600,
              'tdee_kcal': 2000,
            },
          ]),
          200,
          request: request,
        );
      };

      final targets = await repo.getDailyTargets();
      expect(targets, isNotNull);
      expect(targets!.targetCaloriesKcal, 2000);
      expect(targets.targetProteinG, 120.0);
      expect(targets.targetCarbsG, 250.0);
      expect(targets.targetFatG, 70.0);
      expect(targets.bmrKcal, 1600);
      expect(targets.tdeeKcal, 2000);
    });

    test('null sin sesión', () async {
      final anon = buildRepository(
        FakeSupabase(handler: (request) => fakeJsonResponse('[]', 200, request: request)),
      );
      expect(await anon.getDailyTargets(), isNull);
    });
  });
}