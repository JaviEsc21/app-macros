/// Modelo de datos nutricionales parseados desde OCR.
/// Los valores están normalizados a "por 100g" para guardar en BD.
class OcrParsedNutrition {
  const OcrParsedNutrition({
    this.name,
    this.brand,
    this.caloriesKcal,
    this.proteinG,
    this.carbsG,
    this.fatG,
    this.fiberG,
    this.sugarG,
    this.sodiumMg,
    this.servingSizeG,
  });

  final String? name;
  final String? brand;
  final double? caloriesKcal;
  final double? proteinG;
  final double? carbsG;
  final double? fatG;
  final double? fiberG;
  final double? sugarG;
  final double? sodiumMg;
  final double? servingSizeG;

  /// ¿Parseo exitoso? Si faltan kcal O (protein+carbs+fat) → false
  bool get isComplete {
    if (caloriesKcal == null) return false;
    final macrosCount = [proteinG, carbsG, fatG]
        .where((m) => m != null && m > 0)
        .length;
    return macrosCount >= 2;
  }

  /// ¿Se puede guardar? isComplete + al menos un macro
  bool get isSavable => isComplete;

  /// Convertir a Map para guardar en Supabase
  Map<String, dynamic> toMap() {
    return {
      if (name != null) 'name': name,
      if (brand != null) 'brand': brand,
      'calories_kcal': caloriesKcal ?? 0,
      'protein_g': proteinG ?? 0,
      'carbs_g': carbsG ?? 0,
      'fat_g': fatG ?? 0,
      'fiber_g': fiberG ?? 0,
      'sugar_g': sugarG ?? 0,
      'sodium_mg': sodiumMg ?? 0,
      'serving_size_g': servingSizeG ?? 100,
    };
  }
}
