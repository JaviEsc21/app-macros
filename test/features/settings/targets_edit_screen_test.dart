import 'package:app_macros/core/models/user_profile.dart';
import 'package:app_macros/core/models/weight_entry.dart';
import 'package:app_macros/features/diary/domain/diary_providers.dart';
import 'package:app_macros/features/settings/domain/profile_providers.dart';
import 'package:app_macros/features/settings/presentation/targets_edit_screen.dart';
import 'package:app_macros/features/weight/domain/weight_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_meal_log_repository.dart';
import '../../helpers/fake_profile_repository.dart';
import '../../helpers/fake_weight_repository.dart';

/// Pantalla "Objetivos" (widget) con repos fakes inyectados.
void main() {
  late FakeProfileRepository profileRepo;
  late FakeWeightRepository weightRepo;
  late FakeMealLogRepository mealRepo;

  UserProfile profile() => UserProfile(
    id: 'user-123',
    email: 'test@example.com',
    fullName: 'Ana',
    sex: Sex.female,
    birthDate: DateTime(1990, 5, 20),
    heightCm: 165.0,
    activityLevel: ActivityLevel.moderate,
    goal: Goal.recomp,
    macroSplit: const MacroSplit.defaultSplit(),
  );

  Widget buildScreen() {
    return ProviderScope(
      overrides: [
        profileRepositoryProvider.overrideWithValue(profileRepo),
        weightRepositoryProvider.overrideWithValue(weightRepo),
        mealLogRepositoryProvider.overrideWithValue(mealRepo),
      ],
      child: const MaterialApp(home: TargetsEditScreen()),
    );
  }

  setUp(() {
    profileRepo = FakeProfileRepository();
    weightRepo = FakeWeightRepository();
    mealRepo = FakeMealLogRepository();
  });

  testWidgets('muestra los campos de peso y altura cargados', (tester) async {
    _setTallViewport(tester);
    profileRepo.profile = profile();
    weightRepo.entries = [
      WeightEntry(
        id: 'w-1',
        weightKg: 70.5,
        source: 'manual',
        loggedAt: DateTime(2026, 8, 1),
      ),
    ];

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    expect(find.text('Objetivos'), findsOneWidget);
    expect(find.textContaining('70.5'), findsOneWidget);
    expect(find.textContaining('165.0'), findsOneWidget);
  });

  testWidgets('sin registro de peso muestra el hint y default 70', (
    tester,
  ) async {
    _setTallViewport(tester);
    profileRepo.profile = profile();

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    expect(find.text('Sin registro de peso'), findsOneWidget);
    expect(find.text('70.0'), findsOneWidget);
  });

  testWidgets('guardar recalcula, persiste y muestra SnackBar', (tester) async {
    _setTallViewport(tester);
    profileRepo.profile = profile();
    weightRepo.entries = [
      WeightEntry(
        id: 'w-1',
        weightKg: 70.5, // original
        source: 'manual',
        loggedAt: DateTime(2026, 8, 1),
      ),
    ];

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    // Se recalcularon y persistieron las metas (no nulas).
    expect(mealRepo.updateTargetsCount, 1);
    final targets = mealRepo.lastUpdatedTargets;
    expect(targets, isNotNull);
    expect(targets!.targetCaloriesKcal, greaterThan(0));
    expect(targets.targetProteinG, greaterThan(0));

    // El perfil se actualizó (altura/actividad/objetivo/macros).
    expect(profileRepo.updateCount, 1);
    expect(profileRepo.lastHeightCm, 165.0);
    expect(profileRepo.lastActivityLevel, ActivityLevel.moderate);
    expect(profileRepo.lastGoal, Goal.recomp);

    // Con registro previo y sin editar el peso: no se registra otro weight_log.
    expect(weightRepo.addManualCount, 0);

    expect(find.text('Objetivos actualizados'), findsOneWidget);
  });

  testWidgets('sin registro de peso y sin editar: NO registra weight_log', (
    tester,
  ) async {
    _setTallViewport(tester);
    profileRepo.profile = profile();
    // Sin registro previo (default 70.0 ≠ null de carga) pero el usuario NO
    // toca el campo de peso → no debe persistir un peso ficticio.
    weightRepo.entries = [];

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(weightRepo.addManualCount, 0);
    expect(find.text('Objetivos actualizados'), findsOneWidget);
  });

  testWidgets('sin registro y el usuario edita el peso: registra el editado', (
    tester,
  ) async {
    _setTallViewport(tester);
    profileRepo.profile = profile();
    weightRepo.entries = [];

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    // Editar el campo de peso (primer TextFormField) a 75.0 kg.
    await tester.enterText(find.byType(TextFormField).at(0), '75.0');
    await tester.pump();

    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(weightRepo.addManualCount, 1);
    expect(weightRepo.lastAddedWeightKg, 75.0);
    expect(find.text('Objetivos actualizados'), findsOneWidget);
  });

  testWidgets(
    'peso objetivo prellenado del perfil, editable y persistido al guardar',
    (tester) async {
      _setTallViewport(tester);
      // `target_weight_kg` viene en el perfil → campo prellenado (60.0).
      profileRepo.profile = profile().copyWith(targetWeightKg: 60.0);
      weightRepo.entries = [
        WeightEntry(
          id: 'w-1',
          weightKg: 70.5,
          source: 'manual',
          loggedAt: DateTime(2026, 8, 1),
        ),
      ];

      await tester.pumpWidget(buildScreen());
      await tester.pumpAndSettle();

      // Campo 'Peso objetivo' prellenado con el valor del perfil.
      expect(find.textContaining('60.0'), findsOneWidget);

      // Editar el campo 'Peso objetivo' (segundo TextFormField) a 62.5 kg.
      await tester.enterText(find.byType(TextFormField).at(1), '62.5');
      await tester.pump();

      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();

      // El update incluye el nuevo target_weight_kg.
      expect(profileRepo.updateCount, 1);
      expect(profileRepo.lastTargetWeightKg, 62.5);
      expect(find.text('Objetivos actualizados'), findsOneWidget);
    },
  );

  testWidgets('cambiar el objetivo y guardar persiste el nuevo valor', (
    tester,
  ) async {
    _setTallViewport(tester);
    profileRepo.profile = profile();
    weightRepo.entries = [
      WeightEntry(
        id: 'w-1',
        weightKg: 70.5,
        source: 'manual',
        loggedAt: DateTime(2026, 8, 1),
      ),
    ];

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    // Regresión: cambiar el objetivo debe permitir guardar y persistir
    // `Goal.cut` (antes todo guardado parcial fallaba por el upsert).
    await tester.tap(find.text('Definición'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(profileRepo.updateCount, 1);
    expect(profileRepo.lastGoal, Goal.cut);
    expect(find.text('Objetivos actualizados'), findsOneWidget);
  });

  testWidgets('no desborda a 360dp de ancho', (tester) async {
    // Viewport angosto realista: un overflow horizontal aquí lanza excepción
    // de render y hace fallar el test.
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    profileRepo.profile = profile();
    weightRepo.entries = [
      WeightEntry(
        id: 'w-1',
        weightKg: 70.5,
        source: 'manual',
        loggedAt: DateTime(2026, 8, 1),
      ),
    ];

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    expect(find.text('Objetivos'), findsOneWidget);
  });

  testWidgets('error al guardar muestra "No se pudo guardar"', (tester) async {
    _setTallViewport(tester);
    profileRepo.profile = profile();
    weightRepo.entries = [
      WeightEntry(
        id: 'w-1',
        weightKg: 70.5,
        source: 'manual',
        loggedAt: DateTime(2026, 8, 1),
      ),
    ];
    profileRepo.failUpdate = true;

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(find.text('No se pudo guardar'), findsOneWidget);
  });

  testWidgets('error al guardar metas diarias muestra "No se pudo guardar"', (
    tester,
  ) async {
    _setTallViewport(tester);
    profileRepo.profile = profile();
    weightRepo.entries = [
      WeightEntry(
        id: 'w-1',
        weightKg: 70.5,
        source: 'manual',
        loggedAt: DateTime(2026, 8, 1),
      ),
    ];
    mealRepo.failUpdateTargets = true;

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(find.text('No se pudo guardar'), findsOneWidget);
  });

  WeightEntry weight70() => WeightEntry(
        id: 'w-70',
        weightKg: 70.0,
        source: 'manual',
        loggedAt: DateTime(2026, 8, 1),
      );

  testWidgets('sin % de grasa: Mifflin y g/kg sobre peso total', (
    tester,
  ) async {
    _setTallViewport(tester);
    profileRepo.profile = profile();
    weightRepo.entries = [weight70()];

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    expect(find.text('Metabolismo basal (Mifflin-St Jeor)'), findsOneWidget);
    expect(find.text('g/kg sobre peso total'), findsOneWidget);
  });

  testWidgets('con % de grasa: Katch-McArdle, masa magra y se persiste', (
    tester,
  ) async {
    _setTallViewport(tester);
    profileRepo.profile = profile().copyWith(bodyFatPct: 30);
    weightRepo.entries = [weight70()];

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    expect(find.text('Metabolismo basal (Katch-McArdle)'), findsOneWidget);
    expect(find.text('g/kg sobre masa magra (49.0 kg)'), findsOneWidget);

    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(profileRepo.lastBodyFatPct, 30);
    expect(profileRepo.lastClearBodyFatPct, isFalse);
    // BMR = 370 + 21.6 × 49 = 1428.4; proteína 2.0 × 49 = 98 g
    final t = mealRepo.lastUpdatedTargets!;
    expect(t.bmrKcal, 1428);
    expect(t.targetProteinG, closeTo(98.0, 0.1));
    expect(t.targetFatG, closeTo(49.0, 0.1));
  });

  testWidgets('elegir déficit −5 % lo persiste y recalcula la meta', (
    tester,
  ) async {
    _setTallViewport(tester);
    profileRepo.profile = profile();
    weightRepo.entries = [weight70()];

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('−5 %'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(profileRepo.lastCalorieAdjustmentPct, -5);
    final t = mealRepo.lastUpdatedTargets!;
    expect(t.targetCaloriesKcal, closeTo(t.tdeeKcal * 0.95, 1));
  });

  testWidgets('cambiar de objetivo vuelve al déficit por defecto', (
    tester,
  ) async {
    _setTallViewport(tester);
    profileRepo.profile = profile().copyWith(calorieAdjustmentPct: -5);
    weightRepo.entries = [weight70()];

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Definición'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(profileRepo.lastGoal, Goal.cut);
    expect(profileRepo.lastCalorieAdjustmentPct, -15);
  });
}

/// Hace visible todo el contenido del scroll fijando un viewport alto.
void _setTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}
