import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../diary/data/burn_log_repository.dart';

/// Cliente de la API Personal oficial de Garmin. Importa las **calorías
/// activas** de cada día (resumen diario) a `burn_logs` para compararlas con
/// las calorías ingeridas en el diario.
///
/// La clave y los tokens se mantienen en el almacenamiento seguro del
/// dispositivo; nunca se envían a Supabase.
class GarminPersonalApiService {
  GarminPersonalApiService({
    required SupabaseClient supabase,
    required BurnLogRepository burnRepository,
    FlutterSecureStorage? storage,
    http.Client? httpClient,
  }) : _supabase = supabase,
       _burnRepository = burnRepository,
       _storage = storage ?? const FlutterSecureStorage(),
       _http = httpClient ?? http.Client();

  static const _apiKeyStorageKey = 'garmin_personal_api_key';
  static final _apiBase = Uri.parse('https://personal.connectapi.garmin.com');
  static final _tokenEndpoint = Uri.parse(
    'https://personal.connectapi.garmin.com/personalapitoken-service/'
    'personal-api/personal-api-key/token',
  );

  /// Días que se sincronizan por defecto (hoy incluido).
  static const defaultSyncDays = 7;

  final SupabaseClient _supabase;
  final BurnLogRepository _burnRepository;
  final FlutterSecureStorage _storage;
  final http.Client _http;

  Future<bool> hasApiKey() async =>
      (await _storage.read(key: _apiKeyStorageKey))?.isNotEmpty ?? false;

  Future<void> saveApiKey(String apiKey) async {
    final normalized = apiKey.trim();
    if (normalized.isEmpty) {
      throw const GarminPersonalApiException(
        'Ingresa tu clave personal de Garmin.',
      );
    }
    // Garmin rechaza una clave inválida antes de que la guardemos o mostremos
    // la conexión como configurada.
    await _obtainAccessToken(normalized);
    await _storage.write(key: _apiKeyStorageKey, value: normalized);
  }

  Future<void> disconnect() => _storage.delete(key: _apiKeyStorageKey);

  /// Importa las calorías activas de los últimos [days] días (hoy incluido)
  /// a `burn_logs` con fuente `garmin`. El valor de Garmin reemplaza al que
  /// hubiera ese día (también uno manual). Los días sin dato se omiten.
  Future<GarminCaloriesSyncResult> syncActiveCalories({
    int days = defaultSyncDays,
    DateTime? today,
  }) async {
    if (_supabase.auth.currentUser?.id == null) {
      throw const GarminPersonalApiException(
        'Inicia sesión antes de sincronizar.',
      );
    }

    final apiKey = (await _storage.read(key: _apiKeyStorageKey))?.trim();
    if (apiKey == null || apiKey.isEmpty) {
      throw const GarminPersonalApiException(
        'Primero guarda tu clave personal de Garmin.',
      );
    }

    final accessToken = await _obtainAccessToken(apiKey);
    final ref = today ?? DateTime.now();
    final end = DateTime(ref.year, ref.month, ref.day);

    var imported = 0;
    var skipped = 0;
    var failed = 0;
    for (var i = days - 1; i >= 0; i--) {
      final day = DateTime(end.year, end.month, end.day - i);
      final uri = _apiBase.replace(
        path: '/usersummary-service/usersummary/daily',
        queryParameters: {'calendarDate': dateOnly(day)},
      );
      final response = await _send(
        uri,
        headers: {'Authorization': 'Bearer $accessToken'},
      );
      final kcal = parseActiveKilocalories(_decode(response));
      if (kcal == null) {
        skipped++;
        continue;
      }
      try {
        await _burnRepository.upsertGarmin(caloriesKcal: kcal, date: day);
        imported++;
      } catch (_) {
        // Sigue con los demás días; el resumen informa los fallos parciales.
        failed++;
      }
    }
    return GarminCaloriesSyncResult(
      imported: imported,
      skipped: skipped,
      failed: failed,
    );
  }

  /// Extrae las calorías activas de un resumen diario de Garmin.
  ///
  /// El resumen trae `totalKilocalories` (incluye el metabolismo basal),
  /// `bmrKilocalories` y `activeKilocalories`. Se usa SOLO la parte activa: el
  /// metabolismo basal ya está dentro de la meta diaria (BMR × 1.2), así que
  /// sumar el total lo contaría dos veces. Devuelve `null` si no hay dato.
  @visibleForTesting
  static int? parseActiveKilocalories(dynamic payload) {
    if (payload is List && payload.isNotEmpty) {
      return parseActiveKilocalories(payload.first);
    }
    if (payload is! Map) return null;
    final map = Map<String, dynamic>.from(payload);

    num? active = map['activeKilocalories'] as num?;
    if (active == null) {
      final total = map['totalKilocalories'] as num?;
      final bmr = map['bmrKilocalories'] as num?;
      if (total != null && bmr != null) active = total - bmr;
    }
    if (active == null) {
      debugPrint('[garmin] resumen sin calorías activas: ${map.keys.join('|')}');
      return null;
    }
    final kcal = active.round();
    if (kcal < 0 || kcal > 10000) return null; // CHECK de burn_logs
    return kcal;
  }

  Future<String> _obtainAccessToken(String apiKey) async {
    final response = await _send(
      _tokenEndpoint,
      method: 'POST',
      headers: {'Authorization': 'ApiKey $apiKey'},
    );
    final body = _decode(response);
    final token = body is String
        ? body
        : body is Map<String, dynamic>
        ? (body['access_token'] ?? body['token']) as String?
        : null;
    if (token == null || token.isEmpty) {
      throw const GarminPersonalApiException(
        'Garmin no devolvió un token válido.',
      );
    }
    return token;
  }

  Future<http.Response> _send(
    Uri uri, {
    String method = 'GET',
    Map<String, String> headers = const {},
  }) async {
    try {
      final response = method == 'POST'
          ? await _http.post(uri, headers: headers)
          : await _http.get(uri, headers: headers);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        if (response.statusCode == 401 || response.statusCode == 403) {
          throw const GarminPersonalApiException(
            'Garmin rechazó la clave o el token. Revisa la clave guardada.',
          );
        }
        throw GarminPersonalApiException(
          'Garmin respondió con error (${response.statusCode}).',
        );
      }
      return response;
    } on GarminPersonalApiException {
      rethrow;
    } catch (_) {
      throw const GarminPersonalApiException(
        'No se pudo contactar a Garmin. Revisa tu conexión e inténtalo de nuevo.',
      );
    }
  }

  dynamic _decode(http.Response response) {
    if (response.body.trim().isEmpty) return null;
    try {
      return jsonDecode(response.body);
    } catch (_) {
      // Algunas versiones devuelven el token como texto plano.
      return response.body.trim();
    }
  }

  /// Fecha calendario local 'YYYY-MM-DD' (Garmin usa el día local).
  @visibleForTesting
  static String dateOnly(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

class GarminCaloriesSyncResult {
  const GarminCaloriesSyncResult({
    required this.imported,
    required this.skipped,
    required this.failed,
  });

  final int imported;
  final int skipped;
  final int failed;
}

class GarminPersonalApiException implements Exception {
  const GarminPersonalApiException(this.message);
  final String message;
  @override
  String toString() => 'GarminPersonalApiException($message)';
}
