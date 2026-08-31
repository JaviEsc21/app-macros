import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/burn_entry.dart';
import '../data/burn_log_repository.dart';
import 'diary_providers.dart';

/// Repositorio de calorías gastadas del día. Como `Provider`, admite
/// `ProviderOverride` en tests con un fake del repositorio (patrón de
/// `mealLogRepositoryProvider`).
final burnLogRepositoryProvider = Provider<BurnLogRepository>((ref) {
  return BurnLogRepository(supabase: Supabase.instance.client);
});

/// Calorías gastadas (kcal) de la fecha seleccionada en el diario
/// (`null` si aún no hay registro para ese día).
///
/// Se invalida manualmente tras añadir/editar/borrar. Depende de
/// `selectedDateProvider` — al cambiar la fecha el provider recarga solo.
final dailyBurnProvider = FutureProvider<BurnEntry?>((ref) {
  final date = ref.watch(selectedDateProvider);
  return ref.watch(burnLogRepositoryProvider).getForDate(date);
});
