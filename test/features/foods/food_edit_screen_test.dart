import 'dart:convert';

import 'package:app_macros/core/models/food.dart';
import 'package:app_macros/features/foods/presentation/food_edit_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_supabase_http.dart';

/// "Editar alimento personal": pantalla de edición en widget.
///
/// El singleton `Supabase.instance` (que FoodEditScreen usa vía
/// `Supabase.instance.client`) se inicializa UNA sola vez por aislado; los
/// requests se capturan desde el handler mutable por test.
void main() {
  late http.Response Function(http.Request) singletonHandler;
  late http.Request? lastUpdateRequest;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // El storage local de Supabase usa SharedPreferences; en tests el mock.
    SharedPreferences.setMockInitialValues({});
    await initializeFakeAppSupabase(
      handler: (request) => singletonHandler(request),
    );
  });

  setUp(() {
    lastUpdateRequest = null;
    singletonHandler = (request) {
      if (request.method == 'PATCH' && request.url.path == '/rest/v1/foods') {
        lastUpdateRequest = request;
        // UPDATE con representación: al menos una fila para que no sea 0.
        return fakeJsonResponse('[{"id":"f1"}]', 200, request: request);
      }
      return fakeJsonResponse('[]', 200, request: request);
    };
  });

  Food userFood() => const Food(
    id: 'f1',
    name: 'Manzana',
    brand: 'Huerta Fresca',
    source: FoodSource.user,
    externalId: 'ext-1',
    servingSizeG: 150,
    caloriesKcal: 250,
    proteinG: 12.5,
    carbsG: 30,
    fatG: 8,
    fiberG: 3.5,
    sugarG: 5,
    sodiumMg: 120,
    imageUrl: 'http://img/apple.png',
    category: 'protein',
  );

  GoRouter routerFor(Food food) => GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const Scaffold(body: Text('home')),
      ),
      GoRoute(
        path: '/foods/detail/edit',
        builder: (context, state) => FoodEditScreen(food: state.extra as Food),
      ),
    ],
  );

  // Alimento de otra fuente (no editable): la guarda defensiva debe bloquear.
  Food ocrFood() => const Food(
    id: 'f-ocr',
    name: 'Pizza',
    source: FoodSource.ocr,
    servingSizeG: 100,
    caloriesKcal: 260,
  );

  testWidgets('form prellenado con los valores del alimento', (tester) async {
    _setTallViewport(tester);
    await tester.pumpWidget(
      MaterialApp(home: FoodEditScreen(food: userFood())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Editar alimento'), findsOneWidget);
    expect(find.text('Fuente: Personal'), findsOneWidget);
    expect(find.text('Macros por 100 g'), findsOneWidget);
    expect(find.text('Nutrientes secundarios'), findsOneWidget);

    expect(find.widgetWithText(TextField, 'Manzana'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Huerta Fresca'), findsOneWidget);
    expect(find.widgetWithText(TextField, '150.0'), findsOneWidget);
    expect(find.widgetWithText(TextField, '250.0'), findsOneWidget);
    expect(find.widgetWithText(TextField, '12.5'), findsOneWidget);
    expect(find.widgetWithText(TextField, '30.0'), findsOneWidget);
    expect(find.widgetWithText(TextField, '8.0'), findsOneWidget);
    expect(find.widgetWithText(TextField, '3.5'), findsOneWidget);
    expect(find.widgetWithText(TextField, '5.0'), findsOneWidget);
    expect(find.widgetWithText(TextField, '120.0'), findsOneWidget);
  });

  testWidgets(
    'nombre vacío: SnackBar "El nombre es obligatorio" y sin request UPDATE',
    (tester) async {
      _setTallViewport(tester);
      await tester.pumpWidget(
        MaterialApp(home: FoodEditScreen(food: userFood())),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, 'Manzana'), '');
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();

      expect(find.text('El nombre es obligatorio'), findsOneWidget);
      expect(lastUpdateRequest, isNull);
    },
  );

  testWidgets('guardar correcto: UPDATE con valores nuevos, SnackBar y pop devuelve '
      'el alimento actualizado', (tester) async {
    _setTallViewport(tester);
    final original = userFood();
    final router = routerFor(original);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    final resultFuture = router.push<Food>(
      '/foods/detail/edit',
      extra: original,
    );
    await tester.pumpAndSettle();

    expect(find.text('Editar alimento'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Manzana'),
      'Manzana Golden',
    );
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();

    // El pop devuelve el Food actualizado preservando los metadatos.
    final updated = await resultFuture;
    expect(updated, isNotNull);
    expect(updated!.id, 'f1');
    expect(updated.name, 'Manzana Golden');
    expect(updated.source, FoodSource.user);
    expect(updated.externalId, 'ext-1');
    expect(updated.imageUrl, 'http://img/apple.png');
    expect(updated.category, 'protein');
    expect(updated.brand, 'Huerta Fresca');

    // Se mandó un solo UPDATE con los nuevos valores y sin metadatos de origen.
    expect(lastUpdateRequest, isNotNull);
    final body = jsonDecode(lastUpdateRequest!.body) as Map<String, dynamic>;
    expect(body['name'], 'Manzana Golden');
    expect(body['category'], 'protein');
    expect(body.containsKey('source'), isFalse);
    expect(body.containsKey('external_id'), isFalse);
    expect(body.containsKey('image_url'), isFalse);
    expect(body.containsKey('user_id'), isFalse);

    expect(find.text('Alimento actualizado'), findsOneWidget);
  });

  testWidgets('error de servidor: SnackBar "Error al actualizar" y sin pop', (
    tester,
  ) async {
    _setTallViewport(tester);

    singletonHandler = (request) {
      if (request.method == 'PATCH' && request.url.path == '/rest/v1/foods') {
        return fakeJsonResponse(
          jsonEncode({'code': '500', 'message': 'boom'}),
          500,
          request: request,
        );
      }
      return fakeJsonResponse('[]', 200, request: request);
    };

    final original = userFood();
    final router = routerFor(original);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    router.push<Food>('/foods/detail/edit', extra: original);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Error al actualizar'), findsOneWidget);
    // Sin pop: seguimos en la pantalla de edición.
    expect(find.text('Editar alimento'), findsOneWidget);
    expect(find.text('Guardar cambios'), findsOneWidget);
  });

  testWidgets('no desborda a 360×600', (tester) async {
    tester.view.physicalSize = const Size(360, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(home: FoodEditScreen(food: userFood())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Editar alimento'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'alimento de otra fuente: SnackBar "Este alimento no se puede editar" y '
    'sin request UPDATE',
    (tester) async {
      _setTallViewport(tester);
      await tester.pumpWidget(
        MaterialApp(home: FoodEditScreen(food: ocrFood())),
      );
      await tester.pumpAndSettle();

      expect(find.text('Fuente: OCR'), findsOneWidget);

      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();

      expect(find.text('Este alimento no se puede editar'), findsOneWidget);
      expect(lastUpdateRequest, isNull);
    },
  );

  testWidgets(
    'porción de referencia 0: SnackBar "La porción de referencia debe ser '
    'mayor a 0" y sin request UPDATE',
    (tester) async {
      _setTallViewport(tester);
      await tester.pumpWidget(
        MaterialApp(home: FoodEditScreen(food: userFood())),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, '150.0'), '0');
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();

      expect(
        find.text('La porción de referencia debe ser mayor a 0'),
        findsOneWidget,
      );
      expect(lastUpdateRequest, isNull);
    },
  );

  testWidgets(
    'calorías 0: SnackBar "Las calorías deben ser mayores a 0" y sin request '
    'UPDATE',
    (tester) async {
      _setTallViewport(tester);
      await tester.pumpWidget(
        MaterialApp(home: FoodEditScreen(food: userFood())),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, '250.0'), '0');
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();

      expect(find.text('Las calorías deben ser mayores a 0'), findsOneWidget);
      expect(lastUpdateRequest, isNull);
    },
  );
}

/// Viewport alto para que el formulario completo sea visible en el widget test.
void _setTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}
