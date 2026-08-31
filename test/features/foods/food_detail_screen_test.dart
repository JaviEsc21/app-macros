import 'package:app_macros/core/models/food.dart';
import 'package:app_macros/features/foods/presentation/food_detail_screen.dart';
import 'package:app_macros/features/foods/presentation/food_edit_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_supabase_http.dart';

/// "Editar alimento personal": integración detalle ↔ edición.
///
/// El singleton `Supabase.instance` se inicializa UNA vez por aislado (igual
/// que el resto de suites widget) y los requests se responden desde el handler.
void main() {
  late http.Response Function(http.Request) singletonHandler;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // El storage local de Supabase usa SharedPreferences; en tests el mock.
    SharedPreferences.setMockInitialValues({});
    await initializeFakeAppSupabase(
      handler: (request) => singletonHandler(request),
    );
  });

  setUp(() {
    singletonHandler = (request) {
      // UPDATE con representación: al menos una fila para que no sea 0.
      if (request.method == 'PATCH' && request.url.path == '/rest/v1/foods') {
        return fakeJsonResponse('[{"id":"f1"}]', 200, request: request);
      }
      return fakeJsonResponse('[]', 200, request: request);
    };
  });

  Food foodOf(FoodSource source) => Food(
    id: 'f1',
    name: 'Manzana',
    brand: 'Marca',
    source: source,
    externalId: 'ext-1',
    servingSizeG: 150,
    caloriesKcal: 250,
    proteinG: 12.5,
    carbsG: 30,
    fatG: 8,
    fiberG: 3.5,
    sugarG: 5,
    sodiumMg: 120,
    category: 'protein',
  );

  GoRouter buildRouter() => GoRouter(
    initialLocation: '/home',
    routes: [
      GoRoute(
        path: '/home',
        builder: (context, state) => const Scaffold(body: Text('home')),
      ),
      GoRoute(
        path: '/foods/detail',
        builder: (context, state) =>
            FoodDetailScreen(food: state.extra as Food),
      ),
      GoRoute(
        path: '/foods/detail/edit',
        builder: (context, state) => FoodEditScreen(food: state.extra as Food),
      ),
    ],
  );

  testWidgets('el botón editar aparece solo para alimentos personales', (
    tester,
  ) async {
    _setTallViewport(tester);

    for (final source in FoodSource.values) {
      final isUser = source == FoodSource.user;
      final router = buildRouter();

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      router.push('/foods/detail', extra: foodOf(source));
      await tester.pumpAndSettle();

      if (isUser) {
        expect(
          find.byTooltip('Editar alimento'),
          findsOneWidget,
          reason: 'source=$source debe permitir editar',
        );
        expect(find.byTooltip('Eliminar alimento'), findsOneWidget);
      } else {
        expect(
          find.byTooltip('Editar alimento'),
          findsNothing,
          reason: 'source=$source NO debe permitir editar',
        );
        expect(find.byTooltip('Eliminar alimento'), findsNothing);
      }
    }
  });

  testWidgets(
    'tras editar y pop(updated) el detalle muestra los valores nuevos',
    (tester) async {
      _setTallViewport(tester);
      final original = foodOf(FoodSource.user);
      final router = buildRouter();

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      router.push('/foods/detail', extra: original);
      await tester.pumpAndSettle();

      // Detalle con el nombre original en el AppBar.
      expect(find.text('Manzana'), findsOneWidget);
      expect(find.text('Fuente: Personal'), findsOneWidget);

      // Abrir la edición desde el detalle.
      await tester.tap(find.byTooltip('Editar alimento'));
      await tester.pumpAndSettle();
      expect(find.text('Editar alimento'), findsOneWidget);

      // Cambiar el nombre y guardar.
      await tester.enterText(
        find.widgetWithText(TextField, 'Manzana'),
        'Manzana Roja',
      );
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();

      // De vuelta en el detalle con el nombre actualizado.
      expect(find.text('Manzana Roja'), findsOneWidget);
      expect(find.text('Manzana'), findsNothing);
    },
  );
}

/// Viewport alto para que el formulario del detalle/edición sea visible.
void _setTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}
