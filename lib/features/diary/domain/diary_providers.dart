import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/daily_targets.dart';
import '../../../core/models/day_diary.dart';
import '../data/meal_log_repository.dart';

/// Fecha seleccionada en el diario (día calendario local).
final selectedDateProvider = StateProvider<DateTime>((ref) => DateTime.now());

/// Repositorio del diario. Como `Provider`, permite `ProviderOverride`
/// en tests con un mock del repositorio.
final mealLogRepositoryProvider = Provider<MealLogRepository>((ref) {
  return MealLogRepository(supabase: Supabase.instance.client);
});

/// Diario del día seleccionado. Se invalidará automáticamente al cambiar
/// la fecha (por `watch(selectedDateProvider)`) y tras añadir/eliminar.
final dayDiaryProvider = FutureProvider<DayDiary>((ref) async {
  final date = ref.watch(selectedDateProvider);
  final entries = await ref.watch(mealLogRepositoryProvider).getLogsForDate(date);
  return DayDiary(date: date, entries: entries);
});

/// Metas diarias del usuario (puede ser `null` si no completó onboarding).
final dailyTargetsProvider = FutureProvider<DailyTargets?>((ref) {
  return ref.watch(mealLogRepositoryProvider).getDailyTargets();
});
