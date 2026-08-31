import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/models/food.dart';

/// Cliente HTTP para la API pública de Open Food Facts.
/// GET https://world.openfoodfacts.org/api/v0/product/{barcode}.json
/// Rate limit: ~100 req/min (público, sin API key).
class OpenFoodFactsClient {
  OpenFoodFactsClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const _baseUrl = 'https://world.openfoodfacts.org/api/v0';

  /// Consulta un producto por código de barras.
  /// Retorna un [Food] con source='openfoodfacts' o null si no se encuentra.
  Future<Food?> fetchByBarcode(String barcode) async {
    try {
      final uri = Uri.parse('$_baseUrl/product/$barcode.json');
      final response = await _client.get(uri).timeout(
            const Duration(seconds: 10),
          );

      if (response.statusCode != 200) return null;

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final status = json['status'] as int?;

      if (status != 1) return null; // Producto no encontrado

      final product = json['product'] as Map<String, dynamic>?;
      if (product == null) return null;

      return _parseProduct(barcode, product);
    } catch (_) {
      // Error de red o parsing → retornar null (no lanzar excepción)
      return null;
    }
  }

  Food? _parseProduct(String barcode, Map<String, dynamic> product) {
    final name = product['product_name'] as String?;
    if (name == null || name.isEmpty) return null;

    final nutriments =
        product['nutriments'] as Map<String, dynamic>? ?? {};

    // Extraer valores por 100g
    final calories = _toDouble(nutriments['energy-kcal_100g']) ??
        _toDouble(nutriments['energy-kcal_serving']);
    final protein = _toDouble(nutriments['proteins_100g']) ??
        _toDouble(nutriments['proteins_serving']);
    final carbs = _toDouble(nutriments['carbohydrates_100g']) ??
        _toDouble(nutriments['carbohydrates_serving']);
    final fat = _toDouble(nutriments['fat_100g']) ??
        _toDouble(nutriments['fat_serving']);
    final fiber = _toDouble(nutriments['fiber_100g']) ??
        _toDouble(nutriments['fiber_serving']);
    final sugars = _toDouble(nutriments['sugars_100g']) ??
        _toDouble(nutriments['sugars_serving']);

    // Sodio viene en g en OFF, convertir a mg
    final sodiumG = _toDouble(nutriments['sodium_100g']) ??
        _toDouble(nutriments['sodium_serving']);
    final sodiumMg = sodiumG != null ? sodiumG * 1000 : null;

    // Marca
    final brands = product['brands'] as String?;

    // Porción
    final servingStr = product['serving_size'] as String?;
    final servingG = _parseServingSize(servingStr);

    // Imagen
    final imageUrl = product['image_front_url'] as String?;

    return Food(
      id: '', // Se asigna al guardar en Supabase
      name: name,
      brand: brands?.isNotEmpty == true ? brands : null,
      source: FoodSource.openfoodfacts,
      externalId: barcode,
      servingSizeG: servingG ?? 100,
      caloriesKcal: calories ?? 0,
      proteinG: protein ?? 0,
      carbsG: carbs ?? 0,
      fatG: fat ?? 0,
      fiberG: fiber ?? 0,
      sugarG: sugars ?? 0,
      sodiumMg: sodiumMg ?? 0,
      imageUrl: imageUrl,
    );
  }

  double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  /// Parsea "30g (1/4 taza)" → 30.0
  double? _parseServingSize(String? serving) {
    if (serving == null || serving.isEmpty) return null;
    final match = RegExp(r'(\d+[.,]?\d*)\s*g').firstMatch(serving);
    if (match != null) {
      final valueStr = match.group(1)?.replaceAll(',', '.') ?? '';
      return double.tryParse(valueStr);
    }
    return null;
  }
}
