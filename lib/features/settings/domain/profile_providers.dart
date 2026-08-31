import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/user_profile.dart';
import '../../weight/domain/weight_providers.dart';
import '../data/profile_repository.dart';

/// Repositorio del perfil. Como `Provider`, admite `ProviderOverride` en
/// tests con un fake (patrón de `mealLogRepositoryProvider`).
final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return ProfileRepository(supabase: Supabase.instance.client);
});

/// Perfil del usuario actual (`null` si aún no completó el onboarding).
final userProfileProvider = FutureProvider<UserProfile?>((ref) {
  return ref.watch(profileRepositoryProvider).get();
});

/// Datos para la edición de "Objetivos": el perfil y el último peso registrado
/// (`null` de peso si el usuario aún no ha registrado ningún pesaje).
final targetsEditDataProvider =
    FutureProvider<({UserProfile profile, double? weightKg})>((ref) async {
  final profile = await ref.watch(userProfileProvider.future);
  // La edición de objetivos requiere un perfil cargado (curva del onboarding).
  if (profile == null) {
    throw StateError('No se encontró el perfil');
  }

  final latestWeight = await ref.watch(latestWeightProvider.future);
  return (
    profile: profile,
    weightKg: latestWeight?.weightKg,
  );
});
