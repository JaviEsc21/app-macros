import 'package:flutter/material.dart';

import '../utils/macro_math.dart';

/// Modelo de alimento (catálogo personal + caché OFF + OCR).
class Food {
  const Food({
    required this.id,
    required this.name,
    this.brand,
    required this.source,
    this.externalId,
    this.servingSizeG = 100,
    required this.caloriesKcal,
    this.proteinG = 0,
    this.carbsG = 0,
    this.fatG = 0,
    this.fiberG = 0,
    this.sugarG = 0,
    this.sodiumMg = 0,
    this.imageUrl,
    this.category = 'other',
  });

  final String id;
  final String name;
  final String? brand;
  final FoodSource source;
  final String? externalId;
  final double servingSizeG;
  final double caloriesKcal;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final double fiberG;
  final double sugarG;
  final double sodiumMg;
  final String? imageUrl;
  final String category;

  /// Macros por porción específica (no por 100g).
  /// Misma fórmula que el trigger SQL `(grams / serving_size_g) * macro`
  /// con redondeo a 2 decimales (ver [round2]).
  double caloriesFor(double grams) =>
      round2((grams / servingSizeG) * caloriesKcal);
  double proteinFor(double grams) =>
      round2((grams / servingSizeG) * proteinG);
  double carbsFor(double grams) =>
      round2((grams / servingSizeG) * carbsG);
  double fatFor(double grams) =>
      round2((grams / servingSizeG) * fatG);
}

enum FoodSource {
  user('Personal'),
  openfoodfacts('Open Food Facts'),
  ocr('OCR'),
  fatsecret('FatSecret');

  const FoodSource(this.label);
  final String label;
}

enum FoodCategory {
  protein('Proteinas', Icons.local_fire_department_rounded, Color(0xFFFF6B6B)),
  carbs('Carbohidratos', Icons.grain_rounded, Color(0xFFFFBE0B)),
  fruits('Frutas', Icons.apple_rounded, Color(0xFF06D6A0)),
  vegetables('Verduras', Icons.eco_rounded, Color(0xFF52B788)),
  other('Otros', Icons.kitchen_rounded, Color(0xFF778DA9));

  const FoodCategory(this.label, this.icon, this.color);
  final String label;
  final IconData icon;
  final Color color;
}

/// Convierte string de BD a enum FoodCategory.
FoodCategory categoryFromDb(String? value) {
  return FoodCategory.values.firstWhere(
    (c) => c.name == value,
    orElse: () => FoodCategory.other,
  );
}
