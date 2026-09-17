import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;

import '../domain/ocr_parsed_nutrition.dart';

/// Parser de texto OCR para extraer información nutricional de etiquetas.
/// Regex en español (decisión D1) para etiquetas mexicanas/españolas.
/// Normaliza SIEMPRE a "por 100g" antes de guardar.
class OcrNutritionParser {
  OcrNutritionParser._();

  // ─── Patrones Regex (camino plano) ────────────────────────────────

  // Separación máxima entre la etiqueta y el valor: 25 caracteres no-dígito.
  // Antes era 10: insuficiente para etiquetas bilingües NOM-051 ("Proteina |
  // Protein 13g", "Sodio / Sodium 160mg") donde la parte en inglés queda entre
  // la etiqueta española y el número. `\D` también casa saltos de línea, así
  // que admite el valor en la línea siguiente. (Escrito literal: los raw
  // strings de Dart no interpolan `$`.)

  static final _energyKcal = RegExp(
    r'(?:valor\s+energ[eé]tico|energ[ií]a(?!\s+de\s+grasa)|calor[ií]as?)\D{0,15}'
    r'(\d+[.,]?\d*)\s*(?:kcal|cal)',
    multiLine: true,
    caseSensitive: false,
  );

  static final _energyKj = RegExp(
    r'(?:valor\s+energ[eé]tico|energ[ií]a(?!\s+de\s+grasa)|calor[ií]as?)\D{0,20}'
    r'(\d+[.,]?\d*)\s*kj',
    multiLine: true,
    caseSensitive: false,
  );

  static final _protein = RegExp(
    r'(?:prote[ií]nas?|prote[uú]?inas?)\D{0,25}(\d+[.,]?\d*)\s*g',
    multiLine: true,
    caseSensitive: false,
  );

  static final _carbs = RegExp(
    r'(?:hidratos?\s+de\s+carbono|carbohidratos?\s+total(?:es)?|carbohidratos?)\D{0,25}(\d+[.,]?\d*)\s*g',
    multiLine: true,
    caseSensitive: false,
  );

  static final _sugar = RegExp(
    r'(?:de\s+(?:los\s+cuales\s+)?az[uú]cares|az[uú]cares?)\D{0,25}(\d+[.,]?\d*)\s*g',
    multiLine: true,
    caseSensitive: false,
  );

  static final _fat = RegExp(
    r'(?:grasas?\s+total(?:es)?|grasas?|l[ií]pidos?\s+total(?:es)?)\D{0,25}(\d+[.,]?\d*)\s*g',
    multiLine: true,
    caseSensitive: false,
  );

  static final _fiber = RegExp(
    r'fibra\s+(?:alimentaria|diet[eé]tica)?\D{0,25}(\d+[.,]?\d*)\s*g',
    multiLine: true,
    caseSensitive: false,
  );

  static final _sodiumMg = RegExp(
    r'(?:sodio)\D{0,25}(\d+[.,]?\d*)\s*m[gq]',
    multiLine: true,
    caseSensitive: false,
  );

  static final _saltToSodium = RegExp(
    r'(?:sal)\D{0,25}(\d+[.,]?\d*)\s*g',
    multiLine: true,
    caseSensitive: false,
  );

  static final _serving = RegExp(
    r'(?:porci[oó]n|raci[oó]n|tama[nñ]o\s+de\s+porci[oó]n)\D{0,25}(\d+[.,]?\d*)\s*(?:g|ml)',
    multiLine: true,
    caseSensitive: false,
  );

  // ─── Patrones de fila (camino geométrico) ─────────────────────────────────
  // ML Kit agrupa cada COLUMNA de una tabla en un TextBlock distinto, así que
  // en el texto plano el valor aparece lejísimos de su etiqueta (§8.14).
  // Cuando disponemos de la geometría, reagrupamos las celdas por FILA (misma
  // banda vertical) y de cada fila tomamos el primer número tras la etiqueta.
  // El orden importa: las etiquetas específicas van ANTES que las genéricas.

  static const int _kKcal = 0;
  static const int _kKj = 1;
  static const int _kFat = 2;
  static const int _kCarbs = 3;
  static const int _kProtein = 4;
  static const int _kSodium = 5;
  static const int _kFiber = 6;
  static const int _kSugar = 7;

  /// Reglas por fila. El "unit" es el sufijo de unidad que se prefiere para
  /// ese nutriente (el número que lo lleva es más fiable que uno a secas).
  /// El orden importa: kcal (con su unidad) ANTES que kj, y las etiquetas
  /// específicas antes que las genéricas.
  static final List<({RegExp label, int kind, String unit})> _rowRules = [
    (label: RegExp(r'energ[ií]a(?!\s+de\s+grasa)'), kind: _kKcal, unit: r'(?:kcal|cal)\b'),
    (label: RegExp(r'energ[ií]a(?!\s+de\s+grasa)'), kind: _kKj, unit: r'kj\b'),
    (label: RegExp(r'grasas?\s+total(?:es)?'), kind: _kFat, unit: r'g\b'),
    (label: RegExp(r'carbohidratos?\s+total(?:es)?'), kind: _kCarbs, unit: r'g\b'),
    (label: RegExp(r'prote[ií]nas?'), kind: _kProtein, unit: r'g\b'),
    (label: RegExp(r'sodio'), kind: _kSodium, unit: r'm[gq]\b'),
    (
      label: RegExp(r'f[ií]?bra\s+(?:diet[eé]tica|alimentaria)?'),
      kind: _kFiber,
      unit: r'g\b',
    ),
    (label: RegExp(r'az[uú]cares?'), kind: _kSugar, unit: r'g\b'),
  ];

  /// Valor de la fila [row] para la etiqueta [label]:
  /// 1. Prefiere el primer número seguido de la unidad esperada ("130 kcal",
  ///    "8 g", "160mg") — el más fiable.
  /// 2. Si no, el primer número a secas (unidades truncadas por el OCR,
  ///    p. ej. "Energía (k) 364").
  /// Se rechazan los porcentajes ("43%"): en tablas con columna %VDR el
  /// porcentaje cae en la misma fila y no debe tomarse por valor (§8.14).
  static double? _captureValue(RegExp label, String row, String unitPattern) {
    final match = label.firstMatch(row);
    if (match == null) return null;
    final rest = row.substring(match.end);

    final withUnit =
        RegExp(r'(\d+(?:[.,]\d+)?)\s*' + unitPattern).firstMatch(rest);
    if (withUnit != null) {
      return double.tryParse(withUnit.group(1)!.replaceAll(',', '.'));
    }

    // Solo se rechaza si el número ES un porcentaje ("43%"): se busca un `%`
    // siguiendo solo por dígitos/punto: "4.5%" → null, pero "364 %VDR 43%" →
    // 364 (tras "364" hay espacio, no se llega a un % sin dígitos). Tampoco
    // se toma un número en kJ: "Energía / Energy 550 kJ" no son kcal (§8.14).
    // OJO backtracking: el guard debe cubrir TODOS los dígitos sobrantes
    // ("550 kJ" con (?!\s*kj) tras "55" dejaría "0 kj" y capturaría 55).
    final bare =
        RegExp(r'(\d+(?:[.,]\d+)?)(?![\d.,]*(?:%|\s*kj\b))').firstMatch(rest);
    if (bare != null) {
      return double.tryParse(bare.group(1)!.replaceAll(',', '.'));
    }
    return null;
  }

  /// Reconstruye filas de tabla a partir de celdas con geometría.
  ///
  /// IMPORTANTE: primero se ordena por (top, left). ML Kit agrupa cada COLUMNA
  /// de la tabla en bloques distintos (etiquetas, luego valores, luego %VDR),
  /// así que sin ordenar por coordenadas la etiqueta y su valor quedan en
  /// filas distintas a pesar de compartir banda vertical (§8.14).
  ///
  /// Estrategia por ANCLAS (etiquetas):
  /// 1. Las celdas de la columna más a la izquierda son las ETIQUETAS: definen
  ///    las filas. Se fusionan entre sí solo si se solapan (etiqueta
  ///    multilínea como "Carbohidrato Total / Total Carbohydrate 13g"), nunca
  ///    en cascada a través de una celda de valor.
  /// 2. Cada celda restante (valores, %VDR) se asigna a la fila ancla cuya
  ///    banda ampliada ± la altura de la celda contiene su centro, eligiendo
  ///    la ancla más cercana. Así el recuadro del valor (que ML Kit suele
  ///    dejar unos píxeles por debajo del de su etiqueta) se une a su fila
  ///    aunque el solape sea 0, mientras las filas contiguas no se mezclan.
  /// 3. Las celdas huérfanas (centro sin ancla cercana) se descartan: son
  ///    ruido (p. ej. cabecera "%VDR" que no cae en banda de ninguna etiqueta)
  ///    y no deben contaminar ninguna fila.
  static List<String> _groupRows(List<OcrTextLine> lines) {
    if (lines.isEmpty) return const [];

    final ordered = [...lines]..sort((a, b) {
        final dy = a.top.compareTo(b.top);
        return dy != 0 ? dy : a.left.compareTo(b.left);
      });

    var minLeft = double.infinity;
    var maxLeft = double.negativeInfinity;
    for (final l in lines) {
      if (l.left < minLeft) minLeft = l.left;
      if (l.left > maxLeft) maxLeft = l.left;
    }
    // Umbral de columna de etiquetas: hasta un 12% del ancho total desde la
    // celda más a la izquierda (los recuadros del OCR varían unos píxeles).
    final labelsCut = minLeft + (maxLeft - minLeft) * 0.12;

    // 1) Filas ancla a partir de la columna de etiquetas.
    final anchorBands = <({double top, double bottom, StringBuffer text})>[];
    for (final line in ordered.where((l) => l.left <= labelsCut)) {
      if (anchorBands.isNotEmpty) {
        final last = anchorBands.last;
        // Solo se fusionan etiquetas con solape REAL (multilínea); las filas
        // contiguas (gap de pocos px con celdas de 36px a paso 40px) NO deben
        // mezclarse. Si una etiqueta rota en dos líneas sin solape, la segunda
        // suele traer el valor inline ("Total Carbohydrate 13g") → la regla lo
        // captura igual desde su propia fila.
        if (line.top < last.bottom) {
          // Etiqueta multilínea de la misma fila → se une a la ancla actual.
          last.text.write(' ${line.text}');
          if (line.bottom > last.bottom) {
            anchorBands[anchorBands.length - 1] = (
              top: last.top,
              bottom: line.bottom,
              text: last.text,
            );
          }
          continue;
        }
      }
      anchorBands.add((
        top: line.top,
        bottom: line.bottom,
        text: StringBuffer(line.text),
      ));
    }

    // 2) Asignar cada celda de valor a la ancla de centro más cercano
    //    (techo: 1.5× la altura de la celda; sin la ventana dura anterior,
    //    que en paneles densos descartaba la celda legítima).
    for (final line in ordered.where((l) => l.left > labelsCut)) {
      final center = (line.top + line.bottom) / 2;
      final cap = line.height * 1.5;
      StringBuffer? best;
      double? bestGap;
      for (final band in anchorBands) {
        final gap = (center - (band.top + band.bottom) / 2).abs();
        if (gap > cap) continue;
        if (bestGap == null || gap < bestGap) {
          bestGap = gap;
          best = band.text;
        }
      }
      if (best != null) best.write(' ${line.text}');
    }

    return anchorBands.map((b) => b.text.toString()).toList();
  }

  // ─── Extracción de valores crudos ─────────────────────────────────────

  /// Valores sin normalizar extraídos del texto plano (regex legado).
  static ({
    String? name,
    String? brand,
    double? kcal,
    double? kj,
    double? protein,
    double? carbs,
    double? sugar,
    double? fat,
    double? fiber,
    double? sodiumMg,
    double? saltG,
    double? servingG,
  }) _extractFlatValues(String rawText) {
    final text = rawText.toLowerCase();
    return (
      name: _extractName(rawText),
      brand: _extractBrand(rawText),
      kcal: _extractDouble(_energyKcal, text),
      kj: _extractDouble(_energyKj, text),
      protein: _extractDouble(_protein, text),
      carbs: _extractDouble(_carbs, text),
      sugar: _extractDouble(_sugar, text),
      fat: _extractDouble(_fat, text),
      fiber: _extractDouble(_fiber, text),
      sodiumMg: _extractDouble(_sodiumMg, text),
      saltG: _extractDouble(_saltToSodium, text),
      servingG: _extractDouble(_serving, text),
    );
  }

  /// Valores sin normalizar extraídos fila a fila desde la geometría.
  static ({
    double? kcal,
    double? kj,
    double? protein,
    double? carbs,
    double? sugar,
    double? fat,
    double? fiber,
    double? sodiumMg,
  }) _extractRowValues(List<String> rows) {
    double? kcal;
    double? kj;
    double? protein;
    double? carbs;
    double? sugar;
    double? fat;
    double? fiber;
    double? sodiumMg;

    for (final row in rows) {
      final line = row.toLowerCase();
      for (final rule in _rowRules) {
        if (!rule.label.hasMatch(line)) continue;
        final value = _captureValue(rule.label, line, rule.unit);
        if (value == null) continue;
        switch (rule.kind) {
          case _kKcal:
            kcal ??= value;
            break;
          case _kKj:
            kj ??= value;
            break;
          case _kFat:
            fat ??= value;
            break;
          case _kCarbs:
            carbs ??= value;
            break;
          case _kProtein:
            protein ??= value;
            break;
          case _kSodium:
            sodiumMg ??= value;
            break;
          case _kFiber:
            fiber ??= value;
            break;
          case _kSugar:
            sugar ??= value;
            break;
        }
        break; // una sola regla por fila (la más específica gana)
      }
    }

    return (
      kcal: kcal,
      kj: kj,
      protein: protein,
      carbs: carbs,
      sugar: sugar,
      fat: fat,
      fiber: fiber,
      sodiumMg: sodiumMg,
    );
  }

  /// ¿La etiqueta trae columna "Por 100 g" (valores ya normalizados a 100)?
  /// Detecta la frase "por/per 100" o el token "100g"/"100ml" suelto (p. ej.
  /// el encabezado de columnas "Por 100g | Por porción" de las tablas FDA).
  static final _looksPer100g = RegExp(
    r'(?:por|per)\s+(?:cada\s+)?100(?:\s*(?:g|gr|ml))?\b'
    r'|\b100\s*(?:g|gr|ml)\b',
    caseSensitive: false,
  );

  /// Construye el resultado final: normaliza a 100 g y aplica cordura.
  static OcrParsedNutrition _buildNutrition({
    required String? name,
    required String? brand,
    required double? kcal,
    required double? kj,
    required double? protein,
    required double? carbs,
    required double? sugar,
    required double? fat,
    required double? fiber,
    required double? sodiumMg,
    required double? saltG,
    required double? servingG,
    required bool tablePer100g,
  }) {
    // Calorías: preferir kcal directo, fallback a kJ
    double? finalKcal = kcal;
    if (finalKcal == null && kj != null) {
      finalKcal = kj / 4.184; // Factor de conversión kJ → kcal
    }

    // Sodio: si viene en sal (g), convertir a mg (sal = sodio × 2.5)
    double? finalSodium = sodiumMg;
    if (finalSodium == null && saltG != null) {
      finalSodium = saltG * 2.5 * 1000; // g → mg
    }

    // Normalizar a 100g si la porción es diferente.
    double factor = 1.0;
    if (servingG != null && servingG > 0 && servingG != 100) {
      factor = 100 / servingG;
    }

    // Cordura (§8.14):
    // 1. Columna "Por 100 g" explícita (o token "100g") → la tabla ya está
    //    normalizada: NUNCA se reescala, aunque traiga "Tamaño de la porción".
    // 2. Sin esa pista, si escalar la porción daría una energía físicamente
    //    imposible (>1500 kcal/100 g), la tabla ya venía por 100 g.
    if (tablePer100g) {
      factor = 1;
    } else if (factor != 1 &&
        finalKcal != null &&
        finalKcal * factor > 1500) {
      factor = 1;
    }

    return OcrParsedNutrition(
      name: name,
      brand: brand,
      caloriesKcal: _scale(finalKcal, factor),
      proteinG: _scale(protein, factor),
      carbsG: _scale(carbs, factor),
      fatG: _scale(fat, factor),
      fiberG: _scale(fiber, factor),
      sugarG: _scale(sugar, factor),
      sodiumMg: _scale(finalSodium, factor),
      servingSizeG: servingG ?? 100,
    );
  }

  // ─── API pública ───────────────────────────────────────────────────────

  /// Parsea texto OCR plano y retorna datos normalizados a 100g.
  static OcrParsedNutrition parse(String rawText) {
    final flat = _extractFlatValues(rawText);
    return _buildNutrition(
      name: flat.name,
      brand: flat.brand,
      kcal: flat.kcal,
      kj: flat.kj,
      protein: flat.protein,
      carbs: flat.carbs,
      sugar: flat.sugar,
      fat: flat.fat,
      fiber: flat.fiber,
      sodiumMg: flat.sodiumMg,
      saltG: flat.saltG,
      servingG: flat.servingG,
      tablePer100g: _looksPer100g.hasMatch(rawText),
    );
  }

  /// Parsea celdas OCR con geometría (cajas delimitadoras). Reconstruye las
  /// filas de la tabla, extrae etiqueta→valor por fila y complementa con el
  /// camino plano (regex) para lo que la geometría no alcanzó a ver.
  static OcrParsedNutrition parseLines(List<OcrTextLine> lines) {
    if (lines.isEmpty) return parse('');

    if (kDebugMode) {
      // Volcado de geometría REAL de cada celda: imprescindible para
      // diagnosticar la asignación etiqueta→valor (p. ej. panel denso de la
      // leche donde "139" saltó a Azúcares y "<19" a Fibra).
      for (final l in lines) {
        final t = l.text.replaceAll('\n', ' ');
        debugPrint(
          '[geo] x=${l.left.round()} y=${l.top.round()}-${l.bottom.round()} '
          'h=${l.height.round()} "$t"',
        );
      }
    }

    final rows = _groupRows(lines);
    final rowValues = _extractRowValues(rows);
    final flatText = lines.map((l) => l.text).join('\n');
    final flat = _extractFlatValues(flatText);

    return _buildNutrition(
      name: _extractName(flatText),
      brand: flat.brand,
      kcal: rowValues.kcal ?? flat.kcal,
      kj: rowValues.kj ?? flat.kj,
      protein: rowValues.protein ?? flat.protein,
      carbs: rowValues.carbs ?? flat.carbs,
      sugar: rowValues.sugar ?? flat.sugar,
      fat: rowValues.fat ?? flat.fat,
      fiber: rowValues.fiber ?? flat.fiber,
      sodiumMg: rowValues.sodiumMg ?? flat.sodiumMg,
      saltG: flat.saltG,
      servingG: flat.servingG,
      tablePer100g: _looksPer100g.hasMatch(
        '$flatText ${rows.join(' ')}',
      ),
    );
  }

  // ─── Helpers ──────────────────────────────────────────────────────────

  static double? _extractDouble(RegExp pattern, String text) {
    final match = pattern.firstMatch(text);
    if (match == null) return null;
    final valueStr = match.group(1)?.replaceAll(',', '.') ?? '';
    return double.tryParse(valueStr);
  }

  static double? _scale(double? value, double factor) {
    if (value == null) return null;
    return (value * factor * 100).roundToDouble() / 100; // 2 decimales
  }

  /// Intenta extraer el nombre del producto del encabezado.
  static String? _extractName(String text) {
    // Buscar líneas que parezcan nombre de producto (primeras líneas, sin números)
    final lines = text.split('\n').take(5).toList();
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      // Si la línea tiene menos de 50 chars y no empieza con número
      if (trimmed.length < 50 && !RegExp(r'^\d').hasMatch(trimmed)) {
        // Y no es una línea de nutrientes
        if (!RegExp(r'(?:calor|energ|prote|hidrato|grasa|fibra|sodio|sal|porci)')
            .hasMatch(trimmed.toLowerCase())) {
          return trimmed;
        }
      }
    }
    return null;
  }

  /// Intenta extraer la marca del producto.
  static String? _extractBrand(String text) {
    // Buscar líneas con "marca:" o "brand:" o similar
    final brandPattern = RegExp(
      r'(?:marca|brand|fabricante|producto(?:\s+de)?)\s*:?\s*(.+)',
      caseSensitive: false,
    );
    final match = brandPattern.firstMatch(text);
    if (match != null) {
      final brand = match.group(1)?.trim();
      if (brand != null && brand.isNotEmpty && brand.length < 50) {
        return brand;
      }
    }
    return null;
  }
}

/// Línea de texto OCR con su caja delimitadora (coordenadas en píxeles).
/// La geometría permite reagrupar por FILA las celdas que ML Kit devuelve
/// agrupadas por COLUMNA (cada columna de la tabla es un TextBlock aparte).
class OcrTextLine {
  const OcrTextLine({
    required this.text,
    required this.top,
    required this.left,
    required this.bottom,
  });

  final String text;
  final double top;
  final double left;
  final double bottom;

  double get height => bottom - top;
}