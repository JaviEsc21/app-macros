import 'dart:convert';

import 'package:app_macros/core/services/dish_calculator.dart';
import 'package:app_macros/features/dishes/presentation/dish_detail_screen.dart';
import 'package:app_macros/features/dishes/presentation/widgets/dish_macro_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_supabase_http.dart';

/// Tarea 4.7-B: tarjeta de macros del platillo y toggle Totales ↔ Por ración
/// (regla 4.3). DishMacroCard se testea aislada; el toggle se testea dentro de
/// DishDetailScreen con el singleton Supabase inicializado sobre HTTP mock.
void main() {
  group('DishMacroCard', () {
    testWidgets('muestra título y macros con 2 decimales', (tester) async {
      const totals = DishMacroTotals(
        calories: 400,
        protein: 20,
        carbs: 40,
        fat: 10,
        fiber: 4,
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: DishMacroCard(title: 'Totales', totals: totals),
          ),
        ),
      );

      expect(find.text('Totales'), findsOneWidget);
      expect(find.text('400 kcal'), findsOneWidget);
      expect(find.text('20.00'), findsOneWidget);
      expect(find.text('40.00'), findsOneWidget);
      expect(find.text('10.00'), findsOneWidget);
      expect(find.text('4.00'), findsOneWidget);
    });
  });

  group('DishMacroTotals.perServing', () {
    test('divide por servings y redondea a 2 decimales', () {
      const totals = DishMacroTotals(
        calories: 333.33,
        protein: 10,
        carbs: 20,
        fat: 5,
        fiber: 1.5,
      );
      final perServing = totals.perServing(2);
      expect(perServing.calories, 166.67); // round2(166.665)
      expect(perServing.protein, 5.0);
      expect(perServing.carbs, 10.0);
      expect(perServing.fat, 2.5);
      expect(perServing.fiber, 0.75);

      // servings <= 1 → no divide.
      expect(totals.perServing(1).calories, 333.33);
      expect(totals.perServing(0).calories, 333.33);
    });
  });

  group('DishDetailScreen · toggle Totales ↔ Por ración', () {
    // Platillo con 2 raciones: 400 kcal, 20/40/10 g macros + fibra.
    final dishRow = {
      'id': 'dish-1',
      'user_id': fakeAuthUserId,
      'name': 'Batido de avena',
      'description': '',
      'servings': 2,
      'total_calories_kcal': 400,
      'total_protein_g': 20,
      'total_carbs_g': 40,
      'total_fat_g': 10,
      'total_fiber_g': 4,
      'total_sugar_g': 8,
      'total_sodium_mg': 100,
      'is_favorite': false,
      'created_at': '2026-01-01T00:00:00.000Z',
      'updated_at': '2026-01-01T00:00:00.000Z',
      'dish_ingredients': [
        {
          'id': 'ing-1',
          'dish_id': 'dish-1',
          'food_id': 'food-1',
          'quantity_g': 150,
          'sort_order': 0,
          'calc_calories_kcal': 300,
          'calc_protein_g': 15,
          'calc_carbs_g': 30,
          'calc_fat_g': 7.5,
          'calc_fiber_g': 1.5,
          'calc_sugar_g': 3,
          'calc_sodium_mg': 75,
          'foods': {
            'id': 'food-1',
            'name': 'Harina de avena',
            'source': 'user',
            'serving_size_g': 100,
            'calories_kcal': 200,
            'protein_g': 10,
            'carbs_g': 20,
            'fat_g': 5,
            'fiber_g': 1,
            'sugar_g': 2,
            'sodium_mg': 50,
            'category': 'carbs',
          },
        },
      ],
    };

    // El singleton se inicializa una sola vez; cada test reconfigura el
    // handler HTTP consultando esta variable.
    late http.Response Function(http.Request) singletonHandler;

    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      // pkceAsyncStorage de Supabase usa SharedPreferences; en tests hay que
      // usar el mock en memoria (no hay plugin en el runner).
      SharedPreferences.setMockInitialValues({});
      await initializeFakeAppSupabase(
        handler: (request) => singletonHandler(request),
      );
    });

    testWidgets('arranca en Totales y cambia a Por ración', (tester) async {
      singletonHandler = (request) {
        if (request.url.path == '/rest/v1/dishes') {
          return fakeJsonResponse(
            jsonEncode(dishRow),
            200,
            request: request,
          );
        }
        return fakeJsonResponse('[]', 200, request: request);
      };

      await tester.pumpWidget(
        const MaterialApp(home: DishDetailScreen(dishId: 'dish-1')),
      );
      await tester.pumpAndSettle();

      // Cargó el platillo.
      expect(find.text('Batido de avena'), findsOneWidget);
      // servings > 1 → toggle visible.
      expect(find.byType(SegmentedButton<bool>), findsOneWidget);

      // Estado inicial: "Totales" (segmento + tarjeta) y macros totales.
      expect(find.text('Totales'), findsNWidgets(2));
      expect(find.text('400 kcal'), findsOneWidget);
      expect(find.text('20.00'), findsOneWidget);

      // Toggle → por ración.
      await tester.tap(find.text('Por ración'));
      await tester.pumpAndSettle();

      // Tarjeta por ración: título con raciones y macros divididos.
      expect(find.text('Por ración (2)'), findsOneWidget);
      expect(find.text('200 kcal'), findsOneWidget);
      expect(find.text('10.00'), findsOneWidget);
      expect(find.text('20.00'), findsOneWidget);
      expect(find.text('5.00'), findsOneWidget);
      expect(find.text('2.00'), findsOneWidget);
      // El segmento "Totales" sigue presente (solo segmento → unique).
      expect(find.text('Totales'), findsOneWidget);
    });

    testWidgets('oculta el toggle cuando hay 1 sola ración', (tester) async {
      singletonHandler = (request) {
        if (request.url.path == '/rest/v1/dishes') {
          final row = Map<String, dynamic>.from(dishRow)..['servings'] = 1;
          return fakeJsonResponse(jsonEncode(row), 200, request: request);
        }
        return fakeJsonResponse('[]', 200, request: request);
      };

      await tester.pumpWidget(
        const MaterialApp(home: DishDetailScreen(dishId: 'dish-1')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SegmentedButton<bool>), findsNothing);
      // La tarjeta siempre muestra "Totales".
      expect(find.text('Totales'), findsOneWidget);
      expect(find.text('400 kcal'), findsOneWidget);
    });
  });
}