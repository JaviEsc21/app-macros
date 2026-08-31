import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/garmin_oauth_service.dart';
import 'garmin_connection_state.dart';

/// Servicio de OAuth Garmin. Como `Provider`, admite `ProviderOverride` en
/// tests con un servicio fake/inyectado (patrón de `weightRepositoryProvider`).
final garminOAuthServiceProvider = Provider<GarminOAuthService>((ref) {
  return GarminOAuthService(supabase: Supabase.instance.client);
});

/// Estado actual de la conexión Garmin, mutable por la UI (conectar/desconectar).
///
/// Se usa junto a [garminStatusProvider] (que arranca en [GarminConnectionUnknown]
/// y luego se rellena con el estado real del perfil). La UI conmuta entre el
/// valor persistido y los estados transitorios (conectando / error).
final garminConnectionStateProvider =
    StateProvider<GarminConnectionState>((ref) {
  return const GarminConnectionUnknown();
});

/// Estado persistido de la conexión: lee `profiles.garmin_user_id` del usuario.
/// `true` = conectado (tiene un garmin_user_id asignado).
final garminStatusProvider = FutureProvider<bool>((ref) async {
  final service = ref.watch(garminOAuthServiceProvider);
  final garminUserId = await service.currentGarminUserId();
  return garminUserId != null;
});
