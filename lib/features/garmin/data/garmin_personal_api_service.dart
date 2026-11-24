import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../weight/data/weight_repository.dart';

/// Cliente de la API Personal oficial de Garmin. La clave y los tokens se
/// mantienen en el almacenamiento seguro del dispositivo; nunca se envían a
/// Supabase.
class GarminPersonalApiService {
  GarminPersonalApiService({
    required SupabaseClient supabase,
    required WeightRepository weightRepository,
    FlutterSecureStorage? storage,
    http.Client? httpClient,
  }) : _supabase = supabase,
       _weightRepository = weightRepository,
       _storage = storage ?? const FlutterSecureStorage(),
       _http = httpClient ?? http.Client();

  static const _apiKeyStorageKey = 'garmin_personal_api_key';
  static final _apiBase = Uri.parse('https://personal.connectapi.garmin.com');
  static final _tokenEndpoint = Uri.parse(
    'https://personal.connectapi.garmin.com/personalapitoken-service/'
    'personal-api/personal-api-key/token',
  );

  final SupabaseClient _supabase;
  final WeightRepository _weightRepository;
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

  /// Importa los pesajes del último año (máximo documentado por Garmin) y
  /// devuelve el número de lecturas recibidas.
  Future<GarminWeightSyncResult> syncWeight({DateTime? today}) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) {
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

    final referenceDate = today ?? DateTime.now();
    final end = _dateOnly(referenceDate);
    // El endpoint de pesos limita las consultas a 52 semanas.
    final start = _dateOnly(referenceDate.subtract(const Duration(days: 363)));
    final uri = _apiBase.replace(
      path: '/weight-service/weight/range/$start/$end',
      queryParameters: const {'includeAll': 'true'},
    );
    final response = await _send(
      uri,
      headers: {'Authorization': 'Bearer $accessToken'},
    );
    final decoded = _decode(response);
    final records = _weightRecords(decoded);
    if (records.isNotEmpty) {
      final r = records.first;
      // ignore: avoid_print
      print('GARMIN_KEYS:${r.keys.join('|')}');
      // ignore: avoid_print
      print('GARMIN_SAMPLE:${jsonEncode(r)}');
    } else {
      // ignore: avoid_print
      print('GARMIN_NO_RECORDS_TYPE:${decoded.runtimeType} BODY:${jsonEncode(decoded)}');
    }
    var imported = 0;
    var skipped = 0;
    var failed = 0;
    for (final record in records) {
      final parsed = _parseWeight(record);
      if (parsed == null) {
        skipped++;
        continue;
      }
      try {
        await _weightRepository.upsertGarminWeight(
          weightKg: parsed.weightKg,
          loggedAt: parsed.loggedAt,
          summaryId: parsed.summaryId,
        );
        imported++;
      } catch (_) {
        // Sigue con los demás pesajes; el resumen informa los fallos parciales.
        failed++;
      }
    }
    return GarminWeightSyncResult(
      imported: imported,
      skipped: skipped,
      failed: failed,
    );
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

  List<Map<String, dynamic>> _weightRecords(dynamic payload) {
    if (payload is List) {
      // Puede ser una lista de resúmenes diarios o directamente una lista de pesajes
      if (payload.isEmpty) return const [];
      final first = payload.first;
      if (first is Map<String, dynamic>) {
        // Si es lista de resúmenes diarios con allWeightMetrics
        final all = <Map<String, dynamic>>[];
        for (final item in payload) {
          if (item is Map<String, dynamic>) {
            if (item['allWeightMetrics'] is List) {
              all.addAll(
                (item['allWeightMetrics'] as List)
                    .whereType<Map>()
                    .map((row) => Map<String, dynamic>.from(row))
                    .where((row) => row.isNotEmpty),
              );
              continue;
            }
            if (item['latestWeight'] is Map) {
              final latest =
                  Map<String, dynamic>.from(item['latestWeight'] as Map);
              if (latest.isNotEmpty) all.add(latest);
              continue;
            }
            // Si ya parece un registro de peso
            if (item.containsKey('weight') ||
                item.containsKey('weightInGrams')) {
              all.add(Map<String, dynamic>.from(item));
            }
          }
        }
        if (all.isNotEmpty) {
          return all;
        }
      }
      return payload
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .where((row) => row.isNotEmpty)
          .toList();
    }
    if (payload is Map<String, dynamic>) {
      // Formato resumen diario de Garmin Personal API
      if (payload['allWeightMetrics'] is List &&
          (payload['allWeightMetrics'] as List).isNotEmpty) {
        final list = payload['allWeightMetrics'] as List;
        final extracted = list
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .where((row) => row.isNotEmpty)
            .toList();
        if (extracted.isNotEmpty) return extracted;
      }
      if (payload['latestWeight'] is Map) {
        final latest = Map<String, dynamic>.from(payload['latestWeight'] as Map);
        if (latest.isNotEmpty) {
          // Si hay allWeightMetrics lo preferimos, si no al menos latestWeight
          if (payload['allWeightMetrics'] == null) return [latest];
        }
      }

      const keys = [
        'dateWeightList',
        'weightList',
        'weighIns',
        'dailyWeightSummaries',
        'dailyWeights',
        'weightSummaries',
        'weights',
        'weightData',
        'measurements',
        'items',
        'results',
        'data',
      ];
      for (final key in keys) {
        final value = payload[key];
        if (value is List && value.isNotEmpty) {
          final extracted = value
              .whereType<Map>()
              .map((row) => Map<String, dynamic>.from(row))
              .where((row) => row.isNotEmpty)
              .toList();
          if (extracted.isNotEmpty) {
            return extracted;
          }
        }
      }
      // Buscar cualquier lista de mapas que parezca contener pesajes
      for (final value in payload.values) {
        if (value is List && value.isNotEmpty && value.first is Map) {
          final first = Map<String, dynamic>.from(value.first as Map);
          if (first.containsKey('weight') ||
              first.containsKey('weightInGrams') ||
              first.containsKey('value') ||
              first.containsKey('mass') ||
              first.containsKey('calendarDate') ||
              first.containsKey('timestampGMT') ||
              first.containsKey('timestamp') ||
              first.containsKey('date') ||
              first.containsKey('weightPk') ||
              first.containsKey('samplePk')) {
            final extracted = value
                .whereType<Map>()
                .map((row) => Map<String, dynamic>.from(row))
                .where((row) => row.isNotEmpty)
                .toList();
            if (extracted.isNotEmpty) {
              return extracted;
            }
          }
        }
        if (value is Map<String, dynamic>) {
          // Recursivo superficial para casos anidados
          final nested = _weightRecords(value);
          if (nested.isNotEmpty) {
            return nested;
          }
        }
      }
    }
    if (payload == null) return const [];
    throw const GarminPersonalApiException(
      'Garmin devolvió un formato de pesajes inesperado; no se guardó ningún dato.',
    );
  }

  _GarminWeight? _parseWeight(Map<String, dynamic> row) {
    // Buscar peso en cualquier nivel
    num? rawWeight;
    final candidates = ['weight', 'weightInGrams', 'value', 'mass', 'weightKg', 'gramWeight'];
    for (final key in candidates) {
      final v = row[key];
      if (v is num) {
        rawWeight = v;
        break;
      }
    }
    if (rawWeight == null) {
      // Buscar recursivamente en mapas anidados
      void search(Map<String, dynamic> map) {
        if (rawWeight != null) return;
        for (final entry in map.entries) {
          final v = entry.value;
          if (v is num && candidates.contains(entry.key)) {
            rawWeight = v;
            return;
          }
          if (v is Map<String, dynamic>) {
            search(v);
          }
          if (v is List && v.isNotEmpty && v.first is Map<String, dynamic>) {
            search(v.first as Map<String, dynamic>);
          }
        }
      }
      search(row);
    }
    if (rawWeight == null) return null;

    double kg;
    final val = rawWeight!.toDouble();
    if (val > 1000) {
      kg = val / 1000;
    } else if (val > 20 && val < 300) {
      kg = val;
    } else {
      // Intentar convertir como gramos por defecto para la API Personal
      kg = val / 1000;
    }
    if (kg < 20 || kg > 300) return null;

    // Buscar fecha/hora
    String? timestampStr;
    DateTime? resolvedDate;
    final tsKeys = ['timestampGMT', 'startTimeGMT', 'endTimeGMT', 'timestamp', 'timeStamp', 'dateTime', 'sampleTime', 'measurementTime'];
    for (final key in tsKeys) {
      final v = row[key];
      if (v is String && v.isNotEmpty) {
        timestampStr = v;
        resolvedDate = DateTime.tryParse(v);
        if (resolvedDate != null) break;
      }
      if (v is int) {
        // Unix timestamp (segundos o ms)
        try {
          if (v > 1000000000000) {
            resolvedDate = DateTime.fromMillisecondsSinceEpoch(v);
          } else {
            resolvedDate = DateTime.fromMillisecondsSinceEpoch(v * 1000);
          }
          timestampStr = resolvedDate.toIso8601String();
          break;
        } catch (_) {}
      }
    }
    if (resolvedDate == null) {
      final calDate = row['calendarDate'] ?? row['date'] ?? row['day'];
      if (calDate is String && calDate.isNotEmpty) {
        resolvedDate = DateTime.tryParse('${calDate}T12:00:00Z') ??
            DateTime.tryParse(calDate) ??
            DateTime.tryParse('${calDate.replaceAll('/', '-')}T12:00:00Z');
      }
    }
    if (resolvedDate == null) {
      // Último recurso: usar hoy
      resolvedDate = DateTime.now().toUtc();
    }

    final weightPk = row['weightPk'] ?? row['samplePk'] ?? row['id'] ?? row['measurementId'];
    final stableId = weightPk != null && weightPk.toString().isNotEmpty
        ? weightPk.toString()
        : timestampStr != null && timestampStr.isNotEmpty
        ? timestampStr
        : '${_dateOnly(resolvedDate)}-${kg.toStringAsFixed(3)}';
    return _GarminWeight(kg, resolvedDate.toUtc(), 'personal-$stableId');
  }

  String _dateOnly(DateTime date) {
    final d = date.toUtc();
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }
}

class GarminWeightSyncResult {
  const GarminWeightSyncResult({
    required this.imported,
    required this.skipped,
    required this.failed,
  });

  final int imported;
  final int skipped;
  final int failed;
}

class _GarminWeight {
  const _GarminWeight(this.weightKg, this.loggedAt, this.summaryId);
  final double weightKg;
  final DateTime loggedAt;
  final String summaryId;
}

class GarminPersonalApiException implements Exception {
  const GarminPersonalApiException(this.message);
  final String message;
  @override
  String toString() => 'GarminPersonalApiException($message)';
}
