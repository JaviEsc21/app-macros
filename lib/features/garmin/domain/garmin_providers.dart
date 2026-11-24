import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../diary/domain/burn_providers.dart';
import '../data/garmin_personal_api_service.dart';
import 'garmin_connection_state.dart';

/// Integración para uso personal mediante Garmin Connect Personal API:
/// importa las calorías activas del día a `burn_logs`.
final garminPersonalApiServiceProvider = Provider<GarminPersonalApiService>((
  ref,
) {
  return GarminPersonalApiService(
    supabase: Supabase.instance.client,
    burnRepository: ref.watch(burnLogRepositoryProvider),
  );
});

/// Estado actual de la conexión Garmin, mutable por la UI (conectar/desconectar).
///
/// Se usa junto a [garminStatusProvider] (que arranca en [GarminConnectionUnknown]
/// y luego se rellena con el estado real del perfil). La UI conmuta entre el
/// valor persistido y los estados transitorios (conectando / error).
final garminConnectionStateProvider = StateProvider<GarminConnectionState>((
  ref,
) {
  return const GarminConnectionUnknown();
});

/// Estado persistido de conexión: `true` si hay una clave personal guardada.
final garminStatusProvider = FutureProvider<bool>((ref) async {
  return ref.watch(garminPersonalApiServiceProvider).hasApiKey();
});
