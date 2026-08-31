import 'dart:io';

import 'package:app_macros/core/models/burn_entry.dart';
import 'package:app_macros/core/models/food.dart';
import 'package:app_macros/core/models/meal_entry.dart';
import 'package:app_macros/core/models/weight_entry.dart';
import 'package:app_macros/features/settings/data/export_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_burn_repository.dart';
import '../../helpers/fake_file_sharer.dart';
import '../../helpers/fake_meal_log_repository.dart';
import '../../helpers/fake_weight_repository.dart';

/// Exportación a CSV: formato es_MX (separador `;`, coma decimal, fechas
/// YYYY-MM-DD, BOM), orden ASC, escaping, archivos y compartir, y errores.
void main() {
  late FakeMealLogRepository mealRepo;
  late FakeWeightRepository weightRepo;
  late FakeBurnRepository burnRepo;
  late FakeFileSharer sharer;
  late Directory tempDir;

  setUp(() {
    mealRepo = FakeMealLogRepository();
    weightRepo = FakeWeightRepository();
    burnRepo = FakeBurnRepository();
    sharer = FakeFileSharer();
    tempDir = fakeExportTempDir();
    addTearDown(() {
      // Windows puede retener el handle de los CSV poco después de escribirlos.
      for (var attempt = 0; attempt < 20; attempt++) {
        try {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
          return;
        } on FileSystemException {
          sleep(const Duration(milliseconds: 50));
        }
      }
    });
  });

  ExportDataService buildService() => ExportDataService(
        mealLogs: mealRepo,
        weights: weightRepo,
        burns: burnRepo,
        sharer: sharer,
        tempDir: () async => tempDir,
      );

  String readFile(String name) =>
      File('${tempDir.path}${Platform.pathSeparator}$name').readAsStringSync();

  /// Lee los bytes crudos. `readAsStringSync` elimina el BOM, así que para
  /// verificar el BOM UTF-8 hay que mirar los bytes [0xEF, 0xBB, 0xBF].
  List<int> readBytes(String name) =>
      File('${tempDir.path}${Platform.pathSeparator}$name').readAsBytesSync();

  Matcher bomAtStart() => predicate((List<int> b) {
        return b.isNotEmpty &&
            b[0] == 0xEF &&
            b[1] == 0xBB &&
            b[2] == 0xBF;
      });

  test('exporta 3 archivos con encabezados exactos, separador ";" y BOM',
      () async {
    mealRepo.allEntries = [
      MealEntry(
        id: 'm1',
        mealType: MealType.breakfast,
        quantityG: 100,
        loggedCaloriesKcal: 165,
        loggedProteinG: 40,
        loggedCarbsG: 30,
        loggedFatG: 10,
        loggedDate: DateTime(2026, 8, 1),
        foodId: 'f1',
        food: Food(id: 'f1', name: 'Avena', source: FoodSource.user, caloriesKcal: 165),
      ),
    ];
    weightRepo.entries = [
      WeightEntry(
        id: 'w1',
        weightKg: 70.5,
        source: 'manual',
        loggedAt: DateTime(2026, 8, 2, 8, 0),
      ),
    ];
    burnRepo.allBurns = [
      BurnEntry(
        id: 'b1',
        userId: 'u1',
        loggedDate: DateTime(2026, 8, 3),
        caloriesKcal: 400,
        source: 'manual',
      ),
    ];

    final names = await buildService().exportAll();

    expect(names, ['macros_comidas.csv', 'macros_peso.csv', 'macros_gasto.csv']);
    expect(sharer.shareCount, 1);
    expect(sharer.lastSharedPaths, hasLength(3));
    expect(sharer.lastSubject, 'Datos de macros');

    // Comidas.
    final meals = readFile('macros_comidas.csv');
    expect(readBytes('macros_comidas.csv'), bomAtStart());
    expect(
      meals.split('\n').first,
      'Fecha;Comida;Nombre;Cantidad;Calorías;Proteína (g);Carbohidratos (g);Grasa (g)',
    );
    expect(meals, contains('2026-08-01;Desayuno;Avena;100;165;40;30;10'));

    // Peso.
    final peso = readFile('macros_peso.csv');
    expect(readBytes('macros_peso.csv'), bomAtStart());
    expect(peso.split('\n').first, 'Fecha;Peso (kg);Origen');
    expect(peso, contains('2026-08-02;70,5;Manual'));

    // Gasto.
    final gasto = readFile('macros_gasto.csv');
    expect(readBytes('macros_gasto.csv'), bomAtStart());
    expect(gasto.split('\n').first, 'Fecha;Calorías gastadas (kcal);Origen');
    expect(gasto, contains('2026-08-03;400;Manual'));
  });

  test('ordena ASC por fecha aunque el repo devuelva desordenado', () async {
    // El repo fake devuelve en el orden dado: DESORDENADO a propósito.
    mealRepo.allEntries = [
      _meal('m3', MealType.dinner, DateTime(2026, 8, 5), 'Cena'),
      _meal('m1', MealType.breakfast, DateTime(2026, 8, 1), 'Avena'),
      _meal('m2', MealType.lunch, DateTime(2026, 8, 3), 'Comida'),
    ];
    weightRepo.entries = [
      WeightEntry(id: 'w2', weightKg: 71, source: 'manual', loggedAt: DateTime(2026, 8, 3)),
      WeightEntry(id: 'w1', weightKg: 70, source: 'manual', loggedAt: DateTime(2026, 8, 1)),
    ];
    burnRepo.allBurns = [
      BurnEntry(id: 'b2', userId: 'u', loggedDate: DateTime(2026, 8, 4), caloriesKcal: 300, source: 'manual'),
      BurnEntry(id: 'b1', userId: 'u', loggedDate: DateTime(2026, 8, 2), caloriesKcal: 200, source: 'manual'),
    ];

    await buildService().exportAll();

    final mealsLines = readFile('macros_comidas.csv').split('\n').where((l) => l.isNotEmpty).toList();
    expect(mealsLines[1], contains('2026-08-01'));
    expect(mealsLines[2], contains('2026-08-03'));
    expect(mealsLines[3], contains('2026-08-05'));

    final pesoLines = readFile('macros_peso.csv').split('\n').where((l) => l.isNotEmpty).toList();
    expect(pesoLines[1], contains('2026-08-01;70'));
    expect(pesoLines[2], contains('2026-08-03;71'));

    final gastoLines = readFile('macros_gasto.csv').split('\n').where((l) => l.isNotEmpty).toList();
    expect(gastoLines[1], startsWith('2026-08-02'));
    expect(gastoLines[2], startsWith('2026-08-04'));
  });

  test('escapa nombre con ";" comillas y salto de línea, y decimale con coma',
      () async {
    mealRepo.allEntries = [
      _meal('m1', MealType.breakfast, DateTime(2026, 8, 1),
          'Pollo; "frito"\ncon queso', quantityG: 150.5, kcal: 300),
    ];
    // weight 70.5 -> 70,5 (coma decimal).
    weightRepo.entries = [
      WeightEntry(id: 'w1', weightKg: 70.5, source: 'garmin', loggedAt: DateTime(2026, 8, 2)),
    ];

    await buildService().exportAll();

    final meals = readFile('macros_comidas.csv');
    expect(meals, contains('Desayuno;"Pollo; ""frito""\ncon queso";150,5;300'));
    final peso = readFile('macros_peso.csv');
    expect(peso, contains('2026-08-02;70,5;Garmin'));
  });

  test('fechas siempre YYYY-MM-DD', () async {
    burnRepo.allBurns = [
      BurnEntry(id: 'b1', userId: 'u', loggedDate: DateTime(2026, 8, 9), caloriesKcal: 100, source: 'manual'),
    ];
    await buildService().exportAll();
    final gasto = readFile('macros_gasto.csv');
    expect(gasto, contains('2026-08-09;100;Manual'));
    // Sin formato de hora (no debe aparecer T00:00:00).
    expect(gasto.contains('T'), isFalse);
  });

  test('error de un repo → ExportException', () async {
    mealRepo.failGetAll = true;
    await expectLater(buildService().exportAll(), throwsA(isA<ExportException>()));
    expect(sharer.shareCount, 0);
  });

  test('error del sharer → ExportException', () async {
    sharer.failShare = true;
    await expectLater(buildService().exportAll(), throwsA(isA<ExportException>()));
  });

  test('repos vacíos → export exitoso con solo encabezados (sin error)',
      () async {
    // Los tres repos sin datos: el export NO debe lanzar ni producir filas.
    await buildService().exportAll();

    expect(sharer.shareCount, 1);
    expect(sharer.lastSharedPaths, hasLength(3));

    final mealsLines = readFile('macros_comidas.csv')
        .split('\n')
        .where((l) => l.isNotEmpty)
        .toList();
    expect(mealsLines, ['Fecha;Comida;Nombre;Cantidad;Calorías;Proteína (g);Carbohidratos (g);Grasa (g)']);

    final pesoLines = readFile('macros_peso.csv')
        .split('\n')
        .where((l) => l.isNotEmpty)
        .toList();
    expect(pesoLines, ['Fecha;Peso (kg);Origen']);

    final gastoLines = readFile('macros_gasto.csv')
        .split('\n')
        .where((l) => l.isNotEmpty)
        .toList();
    expect(gastoLines, ['Fecha;Calorías gastadas (kcal);Origen']);
  });

  test('sanea inyección de fórmulas CSV (nombre que empieza con =)', () async {
    mealRepo.allEntries = [
      _meal('m1', MealType.breakfast, DateTime(2026, 8, 1),
          '=HIPERVINCULO("x")', quantityG: 100, kcal: 100),
    ];
    await buildService().exportAll();

    final meals = readFile('macros_comidas.csv');
    // El apóstrofo evita que Excel evalúe la celda como fórmula; además el
    // `"` interno fuerza el escaping RFC4180 (comillas dobles + comillas de
    // campo).
    expect(
      meals,
      contains('Desayuno;"\'=HIPERVINCULO(""x"")";100;100'),
    );
  });

  test('todos los prefijos de fórmula (= + - @) se sanean', () async {
    mealRepo.allEntries = [
      _meal('m1', MealType.breakfast, DateTime(2026, 8, 1), '=1+1',
          quantityG: 100, kcal: 1),
      _meal('m2', MealType.lunch, DateTime(2026, 8, 2), '+2+2',
          quantityG: 100, kcal: 2),
      _meal('m3', MealType.dinner, DateTime(2026, 8, 3), '-3-3',
          quantityG: 100, kcal: 3),
      _meal('m4', MealType.snack, DateTime(2026, 8, 4), '@x',
          quantityG: 100, kcal: 4),
    ];
    await buildService().exportAll();

    final meals = readFile('macros_comidas.csv');
    expect(meals, contains('\'=1+1'));
    expect(meals, contains("'+2+2"));
    expect(meals, contains("'-3-3"));
    expect(meals, contains("'@x"));
  });
}

MealEntry _meal(String id, MealType type, DateTime date, String name,
    {double quantityG = 100, double kcal = 100}) {
  return MealEntry(
    id: id,
    mealType: type,
    quantityG: quantityG,
    loggedCaloriesKcal: kcal,
    loggedProteinG: 5,
    loggedCarbsG: 10,
    loggedFatG: 2,
    loggedDate: date,
    foodId: 'f-$id',
    food: Food(id: 'f-$id', name: name, source: FoodSource.user, caloriesKcal: kcal),
  );
}
