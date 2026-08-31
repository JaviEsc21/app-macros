import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/food.dart';
import 'open_food_facts_client.dart';

/// Orquesta: buscar en caché (Supabase) → si no, consultar OFF → guardar en caché.
/// El UNIQUE(source, external_id) garantiza idempotencia.
class OffCacheService {
  OffCacheService({
    required SupabaseClient supabase,
    OpenFoodFactsClient? client,
  })  : _supabase = supabase,
        _client = client ?? OpenFoodFactsClient();

  final SupabaseClient _supabase;
  final OpenFoodFactsClient _client;

  /// Busca un producto por código de barras.
  /// 1. Busca en caché local (Supabase)
  /// 2. Si no está, consulta Open Food Facts
  /// 3. Si OFF responde, guarda en caché
  /// Retorna Food o null si no encontrado.
  Future<Food?> getFoodByBarcode(String barcode) async {
    // 1. Buscar en caché local
    final cached = await _getCached(barcode);
    if (cached != null) return cached;

    // 2. Consultar OFF
    final food = await _client.fetchByBarcode(barcode);
    if (food == null) return null;

    // 3. Guardar en caché (ON CONFLICT DO NOTHING)
    final savedId = await _cacheFood(barcode, food);

    // Retornar con el ID de Supabase
    return food.copyWith(id: savedId ?? '');
  }

  /// Busca en caché local de Supabase.
  Future<Food?> _getCached(String barcode) async {
    try {
      final data = await _supabase
          .from('foods')
          .select()
          .eq('source', 'openfoodfacts')
          .eq('external_id', barcode)
          .maybeSingle();

      if (data == null) return null;
      return Food(
        id: data['id'] as String,
        name: data['name'] as String,
        brand: data['brand'] as String?,
        source: FoodSource.openfoodfacts,
        externalId: barcode,
        servingSizeG: (data['serving_size_g'] as num?)?.toDouble() ?? 100,
        caloriesKcal: (data['calories_kcal'] as num?)?.toDouble() ?? 0,
        proteinG: (data['protein_g'] as num?)?.toDouble() ?? 0,
        carbsG: (data['carbs_g'] as num?)?.toDouble() ?? 0,
        fatG: (data['fat_g'] as num?)?.toDouble() ?? 0,
        fiberG: (data['fiber_g'] as num?)?.toDouble() ?? 0,
        sugarG: (data['sugar_g'] as num?)?.toDouble() ?? 0,
        sodiumMg: (data['sodium_mg'] as num?)?.toDouble() ?? 0,
        imageUrl: data['image_url'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  /// Guarda en caché con ON CONFLICT DO NOTHING.
  /// Retorna el ID si se insertó, o el ID existente si ya estaba en caché.
  Future<String?> _cacheFood(String barcode, Food food) async {
    try {
      // Intentar insertar
      final result = await _supabase.from('foods').upsert(
        {
          'source': 'openfoodfacts',
          'external_id': barcode,
          'name': food.name,
          'brand': food.brand,
          'serving_size_g': food.servingSizeG,
          'calories_kcal': food.caloriesKcal,
          'protein_g': food.proteinG,
          'carbs_g': food.carbsG,
          'fat_g': food.fatG,
          'fiber_g': food.fiberG,
          'sugar_g': food.sugarG,
          'sodium_mg': food.sodiumMg,
          'image_url': food.imageUrl,
          'user_id': null, // Caché global
        },
        onConflict: 'source,external_id',
      ).select('id').maybeSingle();

      return result?['id'] as String?;
    } catch (_) {
      return null;
    }
  }
}

/// Extensión para copiar Food con id modificado.
extension _FoodCopy on Food {
  Food copyWith({String? id}) {
    return Food(
      id: id ?? this.id,
      name: name,
      brand: brand,
      source: source,
      externalId: externalId,
      servingSizeG: servingSizeG,
      caloriesKcal: caloriesKcal,
      proteinG: proteinG,
      carbsG: carbsG,
      fatG: fatG,
      fiberG: fiberG,
      sugarG: sugarG,
      sodiumMg: sodiumMg,
      imageUrl: imageUrl,
    );
  }
}
