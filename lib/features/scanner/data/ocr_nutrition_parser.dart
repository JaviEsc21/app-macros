import '../domain/ocr_parsed_nutrition.dart';

/// Parser de texto OCR para extraer información nutricional de etiquetas.
/// Regex en español (decisión D1) para etiquetas mexicanas/españolas.
/// Normaliza SIEMPRE a "por 100g" antes de guardar.
class OcrNutritionParser {
  OcrNutritionParser._();

  // ─── Patrones Regex ───────────────────────────────────────────────

  static final _energyKcal = RegExp(
    r'(?:valor\s+energ[eé]tico|energ[ií]a|calor[ií]as?)\D{0,15}(\d+[.,]?\d*)\s*kcal',
    multiLine: true,
    caseSensitive: false,
  );

  static final _energyKj = RegExp(
    r'(\d+[.,]?\d*)\s*kj',
    multiLine: true,
    caseSensitive: false,
  );

  static final _protein = RegExp(
    r'(?:prote[ií]nas?|prote[uú]?inas?)\D{0,10}(\d+[.,]?\d*)\s*g',
    multiLine: true,
    caseSensitive: false,
  );

  static final _carbs = RegExp(
    r'(?:hidratos?\s+de\s+carbono|carbohidratos?|carbohidratos?\s+totales?)\D{0,10}(\d+[.,]?\d*)\s*g',
    multiLine: true,
    caseSensitive: false,
  );

  static final _sugar = RegExp(
    r'(?:de\s+(?:los\s+cuales\s+)?az[uú]cares|az[uú]cares?)\D{0,10}(\d+[.,]?\d*)\s*g',
    multiLine: true,
    caseSensitive: false,
  );

  static final _fat = RegExp(
    r'(?:grasas?\s+totales?|grasas?|l[ií]pidos?\s+totales?|grasa)\D{0,10}(\d+[.,]?\d*)\s*g',
    multiLine: true,
    caseSensitive: false,
  );

  static final _fiber = RegExp(
    r'fibra\s+(?:alimentaria|diet[eé]tica)?\D{0,10}(\d+[.,]?\d*)\s*g',
    multiLine: true,
    caseSensitive: false,
  );

  static final _sodiumMg = RegExp(
    r'(?:sodio)\D{0,10}(\d+[.,]?\d*)\s*mg',
    multiLine: true,
    caseSensitive: false,
  );

  static final _saltToSodium = RegExp(
    r'(?:sal)\D{0,10}(\d+[.,]?\d*)\s*g',
    multiLine: true,
    caseSensitive: false,
  );

  static final _serving = RegExp(
    r'(?:porci[oó]n|raci[oó]n|tama[nñ]o\s+de\s+porci[oó]n)\D{0,10}(\d+[.,]?\d*)\s*(?:g|ml)',
    multiLine: true,
    caseSensitive: false,
  );

  // ─── Métodos de parseo ────────────────────────────────────────────

  /// Parsea texto OCR y retorna datos nutricionales normalizados a 100g.
  static OcrParsedNutrition parse(String rawText) {
    final text = rawText.toLowerCase();

    // Extraer valores crudos
    final kcal = _extractDouble(_energyKcal, text);
    final kj = _extractDouble(_energyKj, text);
    final protein = _extractDouble(_protein, text);
    final carbs = _extractDouble(_carbs, text);
    final sugar = _extractDouble(_sugar, text);
    final fat = _extractDouble(_fat, text);
    final fiber = _extractDouble(_fiber, text);
    final sodiumMg = _extractDouble(_sodiumMg, text);
    final saltG = _extractDouble(_saltToSodium, text);
    final servingG = _extractDouble(_serving, text);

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

    // Normalizar a 100g si la porción es diferente
    double factor = 1.0;
    if (servingG != null && servingG > 0 && servingG != 100) {
      factor = 100 / servingG;
    }

    return OcrParsedNutrition(
      name: _extractName(rawText),
      brand: _extractBrand(rawText),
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

  // ─── Helpers ──────────────────────────────────────────────────────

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
