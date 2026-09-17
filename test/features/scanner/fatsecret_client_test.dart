import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as http_test;

import 'package:app_macros/core/config/api_config.dart';
import 'package:app_macros/core/models/food.dart';
import 'package:app_macros/features/scanner/data/fatsecret_client.dart';

void main() {
  group('FatSecretClient', () {
    test('Obtiene token OAuth y busca alimentos', () async {
      // Mock del token endpoint
      final mockClient = http_test.MockClient((request) async {
        if (request.url.toString().contains('oauth.fatsecret.com')) {
          return http.Response(
            jsonEncode({
              'access_token': 'mock_token_abc123',
              'expires_in': 3600,
              'token_type': 'Bearer',
            }),
            200,
          );
        }

        if (request.url.toString().contains('foods/search')) {
          return http.Response(
            jsonEncode({
              'foods': {
                'food': [
                  {
                    'food_id': '12345',
                    'food_name': 'Pechuga de pollo',
                    'food_description': 'Per 100g - Calories: 165kcal | Protein: 31g | Carbs: 0g | Fat: 3.6g',
                  },
                  {
                    'food_id': '67890',
                    'food_name': 'Arroz blanco',
                    'food_description': 'Per 100g - Calories: 130kcal | Protein: 2.7g | Carbs: 28g | Fat: 0.3g',
                  },
                ],
              },
            }),
            200,
          );
        }

        return http.Response('Not found', 404);
      });

      final client = FatSecretClient(
        clientId: ApiConfig.fatSecretClientId,
        clientSecret: ApiConfig.fatSecretClientSecret,
        httpClient: mockClient,
      );

      // Buscar "pollo"
      final results = await client.searchFoods('pollo');

      expect(results.length, 2);
      expect(results[0].name, 'Pechuga de pollo');
      expect(results[0].source, FoodSource.fatsecret);
      expect(results[0].source, isNot(FoodSource.user));
      expect(results[0].caloriesKcal, 165);
      expect(results[0].proteinG, 31);
      expect(results[0].carbsG, 0);
      expect(results[0].fatG, 3.6);
      expect(results[0].servingSizeG, 100);

      expect(results[1].name, 'Arroz blanco');
      expect(results[1].caloriesKcal, 130);
    });

    test('Parsea descripción con formato variable', () async {
      final mockClient = http_test.MockClient((request) async {
        if (request.url.toString().contains('oauth.fatsecret.com')) {
          return http.Response(
            jsonEncode({
              'access_token': 'mock_token',
              'expires_in': 3600,
              'token_type': 'Bearer',
            }),
            200,
          );
        }

        return http.Response(
          jsonEncode({
            'foods': {
              'food': [
                {
                  'food_id': '99999',
                  'food_name': 'Banana',
                  'food_description': 'Per 100g - Calories: 89kcal | Fat: 0.3g | Carbs: 22.8g | Protein: 1.1g',
                },
              ],
            },
          }),
          200,
        );
      });

      final client = FatSecretClient(
        clientId: 'test',
        clientSecret: 'test',
        httpClient: mockClient,
      );

      final results = await client.searchFoods('banana');
      expect(results.length, 1);
      expect(results[0].name, 'Banana');
      expect(results[0].caloriesKcal, 89);
      expect(results[0].proteinG, 1.1);
    });

    test('Retorna lista vacía si no hay resultados', () async {
      final mockClient = http_test.MockClient((request) async {
        if (request.url.toString().contains('oauth.fatsecret.com')) {
          return http.Response(
            jsonEncode({
              'access_token': 'mock_token',
              'expires_in': 3600,
              'token_type': 'Bearer',
            }),
            200,
          );
        }

        return http.Response(
          jsonEncode({
            'foods': {'food': []},
          }),
          200,
        );
      });

      final client = FatSecretClient(
        clientId: 'test',
        clientSecret: 'test',
        httpClient: mockClient,
      );

      final results = await client.searchFoods('xyzxyz_noexist');
      expect(results, isEmpty);
    });

    test('Error de auth lanza FatSecretAuthException', () async {
      final mockClient = http_test.MockClient((request) async {
        return http.Response('Unauthorized', 401);
      });

      final client = FatSecretClient(
        clientId: 'bad',
        clientSecret: 'bad',
        httpClient: mockClient,
      );

      expect(
        () => client.searchFoods('test'),
        throwsA(isA<FatSecretAuthException>()),
      );
    });
  });
}
