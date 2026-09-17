import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/models/food.dart';

/// Cliente para FatSecret Platform API (OAuth 2.0).
/// Usa client_credentials para obtener access tokens.
/// Endpoint: https://platform.fatsecret.com/rest/foods/search/v1
///
/// IMPORTANTE: Requiere client_id y client_secret de FatSecret Platform.
/// Registrar en: https://platform.fatsecret.com
class FatSecretClient {
  FatSecretClient({
    required String clientId,
    required String clientSecret,
    http.Client? httpClient,
  }) : _clientId = clientId,
       _clientSecret = clientSecret,
       _httpClient = httpClient ?? http.Client();

  final String _clientId;
  final String _clientSecret;
  final http.Client _httpClient;

  String? _accessToken;
  DateTime? _tokenExpiry;

  static const _tokenUrl = 'https://oauth.fatsecret.com/connect/token';
  static const _baseUrl = 'https://platform.fatsecret.com/rest';

  /// Obtiene un access token válido (renueva si expiró).
  Future<String> _getAccessToken() async {
    if (_accessToken != null &&
        _tokenExpiry != null &&
        DateTime.now().isBefore(_tokenExpiry!)) {
      return _accessToken!;
    }

    final response = await _httpClient.post(
      Uri.parse(_tokenUrl),
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {
        'grant_type': 'client_credentials',
        'client_id': _clientId,
        'client_secret': _clientSecret,
        'scope': 'basic',
      },
    );

    if (response.statusCode != 200) {
      throw FatSecretAuthException(
        'Error al obtener token: ${response.statusCode}',
      );
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    _accessToken = json['access_token'] as String;
    final expiresIn = json['expires_in'] as int;
    _tokenExpiry = DateTime.now().add(Duration(seconds: expiresIn - 60));

    return _accessToken!;
  }

  /// Busca alimentos por nombre.
  /// Retorna una lista de foods encontrados.
  Future<List<Food>> searchFoods(String query, {int maxResults = 20}) async {
    final token = await _getAccessToken();

    final uri = Uri.parse('$_baseUrl/foods/search/v1').replace(
      queryParameters: {
        'search_expression': query,
        'max_results': maxResults.toString(),
        'format': 'json',
      },
    );

    final response = await _httpClient.get(
      uri,
      headers: {'Authorization': 'Bearer $token'},
    );

    if (response.statusCode != 200) {
      return [];
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final foodsData = json['foods'] as Map<String, dynamic>?;
    final foodList = foodsData?['food'] as List?;

    if (foodList == null || foodList.isEmpty) {
      return [];
    }

    return foodList
        .map((item) => _parseFoodSearchResult(item as Map<String, dynamic>))
        .whereType<Food>()
        .toList();
  }

  /// Parsea un resultado de búsqueda de FatSecret.
  /// La respuesta de búsqueda solo incluye info básica (nombre + descripción).
  Food? _parseFoodSearchResult(Map<String, dynamic> item) {
    try {
      final foodId = item['food_id'] as String?;
      final foodName = item['food_name'] as String?;
      final foodDescription = item['food_description'] as String?;

      if (foodId == null || foodName == null) return null;

      // Parsear descripción: "Per 100g - Calories: 89kcal | Fat: 0.3g | Carbs: 22.8g | Protein: 1.1g"
      final parsed = _parseDescription(foodDescription ?? '');

      return Food(
        id: 'fatsecret_$foodId',
        name: foodName,
        brand: item['brand_name'] as String?,
        // source=fatsecret: los resultados de búsqueda NO se persisten en el
        // catálogo (id `fatsecret_*`), así que en el detalle no son
        // editables/eliminables (correcto, `_canEdit`/`_canDelete` = user).
        source: FoodSource.fatsecret,
        externalId: foodId,
        servingSizeG: 100,
        caloriesKcal: parsed['calories'] ?? 0,
        proteinG: parsed['protein'] ?? 0,
        carbsG: parsed['carbs'] ?? 0,
        fatG: parsed['fat'] ?? 0,
        fiberG: 0,
        sugarG: 0,
        sodiumMg: 0,
      );
    } catch (_) {
      return null;
    }
  }

  /// Parsea la descripción de FatSecret.
  /// Ejemplo: "Per 100g - Calories: 89kcal | Fat: 0.3g | Carbs: 22.8g | Protein: 1.1g"
  Map<String, double> _parseDescription(String description) {
    final result = <String, double>{};

    // Calories
    final calMatch = RegExp(r'Calories:\s*(\d+\.?\d*)\s*kcal')
        .firstMatch(description);
    if (calMatch != null) {
      result['calories'] = double.tryParse(calMatch.group(1) ?? '') ?? 0;
    }

    // Protein
    final protMatch = RegExp(r'Protein:\s*(\d+\.?\d*)\s*g')
        .firstMatch(description);
    if (protMatch != null) {
      result['protein'] = double.tryParse(protMatch.group(1) ?? '') ?? 0;
    }

    // Carbs
    final carbMatch = RegExp(r'Carbs:\s*(\d+\.?\d*)\s*g')
        .firstMatch(description);
    if (carbMatch != null) {
      result['carbs'] = double.tryParse(carbMatch.group(1) ?? '') ?? 0;
    }

    // Fat
    final fatMatch = RegExp(r'Fat:\s*(\d+\.?\d*)\s*g').firstMatch(description);
    if (fatMatch != null) {
      result['fat'] = double.tryParse(fatMatch.group(1) ?? '') ?? 0;
    }

    return result;
  }
}

/// Excepción de autenticación de FatSecret.
class FatSecretAuthException implements Exception {
  FatSecretAuthException(this.message);
  final String message;

  @override
  String toString() => 'FatSecretAuthException: $message';
}
