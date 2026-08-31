import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/weight_entry.dart';
import '../data/weight_repository.dart';

/// Repositorio de peso. Como `Provider`, admite `ProviderOverride` en tests
/// con un fake del repositorio (patrón de `mealLogRepositoryProvider`).
final weightRepositoryProvider = Provider<WeightRepository>((ref) {
  return WeightRepository(supabase: Supabase.instance.client);
});

/// Último pesaje del usuario (`null` si aún no tiene ninguno).
/// Se invalida manualmente tras añadir/borrar y por el listener de Realtime.
final latestWeightProvider = FutureProvider<WeightEntry?>((ref) {
  return ref.watch(weightRepositoryProvider).getLatest();
});

/// Historial de los últimos 30 días (31 filas, DESC por `logged_at`).
/// La fuente de verdad de la lista y de la gráfica de la pantalla de peso.
final weightHistoryProvider = FutureProvider<List<WeightEntry>>((ref) {
  return ref.watch(weightRepositoryProvider).getLast30Days();
});