import 'dart:io';

import 'package:app_macros/features/diary/domain/burn_providers.dart';
import 'package:app_macros/features/diary/domain/diary_providers.dart';
import 'package:app_macros/features/garmin/domain/garmin_providers.dart';
import 'package:app_macros/features/settings/data/export_service.dart';
import 'package:app_macros/features/settings/domain/export_providers.dart';
import 'package:app_macros/features/settings/presentation/settings_screen.dart';
import 'package:app_macros/features/weight/domain/weight_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_burn_repository.dart';
import '../../helpers/fake_file_sharer.dart';
import '../../helpers/fake_meal_log_repository.dart';
import '../../helpers/fake_weight_repository.dart';

/// Pantalla de Ajustes: abre el selector de tema y exporta datos (confirmación
/// → SnackBar de éxito / error), con repos y compartición fakes.
void main() {
  late FakeMealLogRepository mealRepo;
  late FakeWeightRepository weightRepo;
  late FakeBurnRepository burnRepo;
  late FakeFileSharer sharer;
  late Directory tempDir;

  setUp(() {
    SharedPreferences.setMockInitialValues({'app_theme_mode': 'dark'});
    mealRepo = FakeMealLogRepository();
    weightRepo = FakeWeightRepository();
    burnRepo = FakeBurnRepository();
    sharer = FakeFileSharer();
    tempDir = fakeExportTempDir();
    addTearDown(() => _forceDeleteTempDir(tempDir));
  });

  Widget buildScreen() {
    return ProviderScope(
      overrides: [
        // Evita tocar Supabase en el tile de Garmin.
        garminStatusProvider.overrideWith((ref) async => false),
        mealLogRepositoryProvider.overrideWithValue(mealRepo),
        weightRepositoryProvider.overrideWithValue(weightRepo),
        burnLogRepositoryProvider.overrideWithValue(burnRepo),
        exportServiceProvider.overrideWithValue(
          ExportDataService(
            mealLogs: mealRepo,
            weights: weightRepo,
            burns: burnRepo,
            sharer: sharer,
            tempDir: () async => tempDir,
          ),
        ),
      ],
      child: const MaterialApp(
        home: Scaffold(body: SettingsScreen()),
      ),
    );
  }

  testWidgets('tap "Tema" abre el selector con 3 opciones', (tester) async {
    _setTallViewport(tester);
    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tema'));
    await tester.pumpAndSettle();

    // El tile "Tema" ya muestra "Oscuro" como subtítulo (tema activo), así que
    // acotamos la búsqueda al bottom sheet para contar las opciones reales.
    final enSheet = find.byType(BottomSheet);
    expect(find.descendant(of: enSheet, matching: find.text('Seguir sistema')),
        findsOneWidget);
    expect(find.descendant(of: enSheet, matching: find.text('Claro')),
        findsOneWidget);
    expect(find.descendant(of: enSheet, matching: find.text('Oscuro')),
        findsOneWidget);
  });

  testWidgets('tap "Exportar datos" → confirmar → SnackBar "Datos exportados"',
      (tester) async {
    _setTallViewport(tester);
    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Exportar datos'));
    await tester.pumpAndSettle();

    // Diálogo de confirmación.
    expect(find.text('Exportar datos'), findsWidgets);
    expect(find.textContaining('3 archivos CSV'), findsOneWidget);
    expect(find.text('Cancelar'), findsOneWidget);
    expect(find.text('Exportar'), findsOneWidget);

    await tester.tap(find.text('Exportar'));
    await _waitForExport(tester);

    expect(find.text('Datos exportados'), findsOneWidget);
    expect(sharer.shareCount, 1);
  });

  testWidgets('cancelar la confirmación no exporta', (tester) async {
    _setTallViewport(tester);
    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Exportar datos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    expect(sharer.shareCount, 0);
    expect(find.text('Datos exportados'), findsNothing);
  });

  testWidgets('error al exportar → SnackBar "No se pudo exportar"',
      (tester) async {
    _setTallViewport(tester);
    sharer.failShare = true;
    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Exportar datos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Exportar'));
    await _waitForExport(tester);

    expect(find.text('No se pudo exportar'), findsOneWidget);
  });
}

/// Deja que el export asíncrono (IO real + SnackBar) termine tras pulsar
/// "Exportar". No usa pumpAndSettle porque el spinner indeterminado anima sin
/// fin mientras dura el export.
Future<void> _waitForExport(WidgetTester tester) async {
  await tester.pump(); // arranca el export (muestra spinner)
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
  }
  await tester.pump(const Duration(milliseconds: 200)); // entrada del SnackBar
}

/// Borra el directorio temporal reintentando (Windows puede retener el handle
/// de los CSV poco después de escribirlos).
void _forceDeleteTempDir(Directory dir) {
  for (var attempt = 0; attempt < 20; attempt++) {
    try {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
      return;
    } on FileSystemException {
      // Esperar y reintentar: el handle debería liberarse.
      sleep(const Duration(milliseconds: 50));
    }
  }
  if (dir.existsSync()) {
    try {
      dir.deleteSync(recursive: true);
    } catch (_) {/* best effort */}
  }
}
void _setTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}
