import 'package:app_macros/core/models/user_profile.dart';
import 'package:app_macros/features/settings/domain/profile_providers.dart';
import 'package:app_macros/features/settings/presentation/profile_edit_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_profile_repository.dart';

/// Pantalla "Mi perfil" (widget) con el repo fake inyectado.
void main() {
  late FakeProfileRepository repo;

  UserProfile profile({String? fullName, Sex sex = Sex.male}) => UserProfile(
        id: 'user-123',
        email: 'test@example.com',
        fullName: fullName,
        sex: sex,
        birthDate: DateTime(1990, 5, 20),
        heightCm: 175.0,
        activityLevel: ActivityLevel.moderate,
        goal: Goal.maintain,
        macroSplit: const MacroSplit.defaultSplit(),
      );

  Widget buildScreen() {
    return ProviderScope(
      overrides: [
        profileRepositoryProvider.overrideWithValue(repo),
      ],
      child: const MaterialApp(
        home: ProfileEditScreen(),
      ),
    );
  }

  setUp(() {
    repo = FakeProfileRepository();
  });

  testWidgets('muestra el nombre del perfil cargado', (tester) async {
    _setTallViewport(tester);
    repo.profile = profile(fullName: 'Ana López');

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    expect(find.text('Mi perfil'), findsOneWidget);
    // El campo de nombre está pre-cargado.
    expect(find.text('Ana López'), findsOneWidget);
  });

  testWidgets('guardar actualiza y muestra SnackBar "Perfil actualizado"',
      (tester) async {
    _setTallViewport(tester);
    repo.profile = profile(fullName: 'Ana López');

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(repo.updateCount, 1);
    expect(repo.lastFullName, 'Ana López');
    expect(repo.lastSex, Sex.male);
    expect(repo.lastBirthDate, DateTime(1990, 5, 20));
    expect(find.text('Perfil actualizado'), findsOneWidget);
  });

  testWidgets('perfil null muestra "Perfil no encontrado"', (tester) async {
    _setTallViewport(tester);
    repo.profile = null;

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    expect(find.text('Perfil no encontrado'), findsOneWidget);
  });

  testWidgets('error al cargar muestra mensaje de error', (tester) async {
    _setTallViewport(tester);
    repo.failAll = true;

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    expect(find.text('No se pudo cargar el perfil'), findsOneWidget);
  });

  testWidgets('no desborda a 360dp de ancho', (tester) async {
    // Viewport angosto realista: un overflow horizontal aquí lanza excepción
    // de render y hace fallar el test.
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    repo.profile = profile(fullName: 'Ana López');

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    expect(find.text('Mi perfil'), findsOneWidget);
  });

  testWidgets('error al guardar muestra "No se pudo guardar"', (tester) async {
    _setTallViewport(tester);
    repo.profile = profile(fullName: 'Ana López');
    repo.failUpdate = true;

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(find.text('No se pudo guardar'), findsOneWidget);
  });
}

/// Hace visible todo el contenido del scroll fijando un viewport alto.
void _setTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}
