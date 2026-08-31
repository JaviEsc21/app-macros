// ignore_for_file: prefer_initializing_formals
// La firma pública del plan usa nombres `mealLogs/weights/burns/sharer/tempDir`
// (no privados) mientras que los campos son privados; el patrón es el mismo
// que el resto de repositorios del proyecto (que ya reportan este lint).

import 'dart:convert';
import 'dart:io';

import '../../../core/models/burn_entry.dart';
import '../../../core/models/meal_entry.dart';
import '../../../core/models/weight_entry.dart';
import '../../diary/data/burn_log_repository.dart';
import '../../diary/data/meal_log_repository.dart';
import '../../weight/data/weight_repository.dart';

/// Error propio de la exportación de datos.
class ExportException implements Exception {
  ExportException(this.message);
  final String message;

  @override
  String toString() => 'ExportException($message)';
}

/// Abstracción para compartir archivos (permite inyectar un fake en tests).
abstract class FileSharer {
  Future<void> shareFiles(List<String> paths, {String? subject});
}

/// Servicio que exporta los datos del usuario (comidas, peso y gasto) a 3
/// archivos CSV y los comparte.
///
/// Formato es_MX (para que Excel es_MX los abra bien):
///  - Separador de campos: `;` (en es_MX el decimal es `,` y `;` es el
///    separador de lista estándar).
///  - Decimales con coma (p.ej. `70,5`).
///  - Fechas `YYYY-MM-DD`.
///  - BOM UTF-8 al inicio (para que Excel detecte la codificación).
///
/// Decisión de seguridad: los campos de texto se sanean contra inyección de
/// fórmulas CSV — si un valor empieza por `=`, `+`, `-` o `@`, se prefija con
/// un apóstrofo `'` para que Excel/LibreOffice lo traten como texto y no lo
/// evalúen como fórmula.
class ExportDataService {
  ExportDataService({
    required MealLogRepository mealLogs,
    required WeightRepository weights,
    required BurnLogRepository burns,
    required FileSharer sharer,
    required Future<Directory> Function() tempDir,
  }) : _mealLogs = mealLogs,
       _weights = weights,
       _burns = burns,
       _sharer = sharer,
       _tempDir = tempDir;

  final MealLogRepository _mealLogs;
  final WeightRepository _weights;
  final BurnLogRepository _burns;
  final FileSharer _sharer;
  final Future<Directory> Function() _tempDir;

  static const _files = [
    'macros_comidas.csv',
    'macros_peso.csv',
    'macros_gasto.csv',
  ];

  /// Exporta los tres CSV al directorio temporal y los comparte por el
  /// [FileSharer]. Devuelve los nombres de los archivos generados.
  ///
  /// Lanza [ExportException] si algún repositorio falla o el compartir falla.
  Future<List<String>> exportAll() async {
    final List<MealEntry> meals;
    final List<WeightEntry> weights;
    final List<BurnEntry> burns;
    try {
      meals = await _mealLogs.getAll();
      weights = await _weights.getAll();
      burns = await _burns.getAll();
    } catch (e) {
      throw ExportException('No se pudieron cargar los datos: $e');
    }

    // Orden determinístico ASC en memoria por fecha (no confiar en el orden
    // que devuelve cada repo; p.ej. los pesos vienen DESC).
    final sortedMeals = List.of(meals)
      ..sort((a, b) => a.loggedDate.compareTo(b.loggedDate));
    final sortedWeights = List.of(weights)
      ..sort((a, b) => a.loggedAt.compareTo(b.loggedAt));
    final sortedBurns = List.of(burns)
      ..sort((a, b) => a.loggedDate.compareTo(b.loggedDate));

    final mealsCsv = _buildMeals(sortedMeals);
    final weightsCsv = _buildWeights(sortedWeights);
    final burnsCsv = _buildBurns(sortedBurns);

    final dir = await _tempDir();
    final paths = <String>[
      await _write(dir, _files[0], mealsCsv),
      await _write(dir, _files[1], weightsCsv),
      await _write(dir, _files[2], burnsCsv),
    ];

    try {
      await _sharer.shareFiles(paths, subject: 'Datos de macros');
    } catch (e) {
      throw ExportException('No se pudieron compartir los datos: $e');
    }

    return List.of(_files);
  }

  Future<String> _write(Directory dir, String name, String content) async {
    final file = File('${dir.path}${Platform.pathSeparator}$name');
    await file.writeAsString(content, encoding: utf8);
    return file.path;
  }

  // ─── Constructores de CSV ───

  String _buildMeals(List<MealEntry> entries) {
    final buf = StringBuffer('\uFEFF');
    buf.writeln(
      'Fecha;Comida;Nombre;Cantidad;Calorías;Proteína (g);Carbohidratos (g);Grasa (g)',
    );
    for (final e in entries) {
      buf.writeln(
        [
          _date(e.loggedDate),
          _escape(e.mealType.label),
          _escape(e.name),
          _num(e.quantityG),
          _int(e.loggedCaloriesKcal),
          _num(e.loggedProteinG),
          _num(e.loggedCarbsG),
          _num(e.loggedFatG),
        ].join(';'),
      );
    }
    return buf.toString();
  }

  String _buildWeights(List<WeightEntry> entries) {
    final buf = StringBuffer('\uFEFF');
    buf.writeln('Fecha;Peso (kg);Origen');
    for (final e in entries) {
      buf.writeln(
        [_date(e.loggedAt), _num(e.weightKg), _escape(e.sourceLabel)].join(';'),
      );
    }
    return buf.toString();
  }

  String _buildBurns(List<BurnEntry> entries) {
    final buf = StringBuffer('\uFEFF');
    buf.writeln('Fecha;Calorías gastadas (kcal);Origen');
    for (final e in entries) {
      buf.writeln(
        [
          _date(e.loggedDate),
          _int(e.caloriesKcal),
          _escape(e.sourceLabel),
        ].join(';'),
      );
    }
    return buf.toString();
  }

  // ─── Helpers de formato ───

  /// Fecha calendario 'YYYY-MM-DD'.
  String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// Decimal con coma (es_MX): `70.5` → `70,5`. Los enteros no llevan
  /// decimales (p.ej. `100` → `100`).
  String _num(num value) {
    final s = value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toString();
    return s.replaceAll('.', ',');
  }

  /// Entero sin decimales.
  String _int(num value) => value.round().toString();

  /// Escaping RFC4180 reforzado: si el campo contiene `;`, `"`, `\n` o `\r`,
  /// se envuelve entre comillas y se duplican las comillas internas.
  ///
  /// Además previene la inyección de fórmulas CSV: si el valor empieza por
  /// `=`, `+`, `-` o `@`, se le antepone un apóstrofo `'` (el spreadsheet lo
  /// trata como texto literal y no lo evalúa). Los campos numéricos se
  /// formatean aparte con [_num]/[_int], así que no pasan por aquí.
  String _escape(String value) {
    var safe = value;
    if (safe.isNotEmpty && '=+-@'.contains(safe[0])) {
      safe = "'$safe";
    }
    if (safe.contains(';') ||
        safe.contains('"') ||
        safe.contains('\n') ||
        safe.contains('\r')) {
      return '"${safe.replaceAll('"', '""')}"';
    }
    return safe;
  }
}
