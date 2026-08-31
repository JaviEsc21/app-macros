import 'package:flutter_test/flutter_test.dart';
import 'package:app_macros/features/scanner/data/ocr_nutrition_parser.dart';

void main() {
  group('OcrNutritionParser', () {
    test('1. Etiqueta estándar mexicana (Coca-Cola 330ml)', () {
      const label = '''
Coca-Cola
Porción: 330 ml
Calorías 140 kcal
Grasas totales 0 g
Hidratos de carbono 39 g
de los cuales azúcares 39 g
Proteínas 0 g
Sal 0.04 g
''';
      final result = OcrNutritionParser.parse(label);

      expect(result.caloriesKcal, isNotNull);
      expect(result.caloriesKcal!, closeTo(42.42, 1)); // 140 / 3.3
      expect(result.carbsG, isNotNull);
      expect(result.carbsG!, closeTo(11.82, 1)); // 39 / 3.3
      expect(result.fatG, equals(0));
      expect(result.proteinG, equals(0));
    });

    test('2. Etiqueta con kJ y kcal', () {
      const label = '''
Datos de nutrición
Energía 1046 kJ / 250 kcal
Proteínas 12 g
Hidratos de carbono 45 g
Grasas totales 10 g
Fibra 3 g
Sodio 500 mg
Porción: 100g
''';
      final result = OcrNutritionParser.parse(label);

      expect(result.caloriesKcal, closeTo(250, 1));
      expect(result.proteinG, closeTo(12, 1));
      expect(result.carbsG, closeTo(45, 1));
      expect(result.fatG, closeTo(10, 1));
      expect(result.fiberG, closeTo(3, 1));
      expect(result.sodiumMg, closeTo(500, 1));
    });

    test('3. Etiqueta solo por porción (no por 100g)', () {
      const label = '''
Porción: 50g
Calorías 120 kcal
Proteínas 8 g
Carbohidratos 15 g
Grasas 4 g
''';
      final result = OcrNutritionParser.parse(label);

      // Debe escalar x2 (100/50)
      expect(result.caloriesKcal, closeTo(240, 1));
      expect(result.proteinG, closeTo(16, 1));
      expect(result.carbsG, closeTo(30, 1));
      expect(result.fatG, closeTo(8, 1));
    });

    test('4. Etiqueta con "de los cuales azúcares"', () {
      const label = '''
Valor energético: 180 kcal
Hidratos de carbono 22 g
de los cuales azúcares 12 g
Proteínas 6 g
Grasas 5 g
Porción: 100g
''';
      final result = OcrNutritionParser.parse(label);

      expect(result.caloriesKcal, closeTo(180, 1));
      expect(result.carbsG, closeTo(22, 1));
      expect(result.sugarG, closeTo(12, 1));
      expect(result.proteinG, closeTo(6, 1));
      expect(result.fatG, closeTo(5, 1));
    });

    test('5. Etiqueta con sal en gramos', () {
      const label = '''
Energía 350 kcal
Proteína 15 g
Carbohidratos 50 g
Grasa 8 g
Sal 2.5 g
Porción: 100g
''';
      final result = OcrNutritionParser.parse(label);

      expect(result.sodiumMg, closeTo(6250, 1)); // 2.5g × 2.5 × 1000
    });

    test('6. Etiqueta sin información suficiente (solo 1 macro)', () {
      const label = '''
Calorías 200 kcal
Carbohidratos 30 g
''';
      final result = OcrNutritionParser.parse(label);

      expect(result.isComplete, isFalse); // Solo 1 macro (carbs)
      expect(result.isSavable, isFalse);
    });

    test('7. Etiqueta con coma como separador decimal', () {
      const label = '''
Valor energético: 125,5 kcal
Proteínas 12,3 g
Carbohidratos 8,7 g
Grasas 4,1 g
Porción: 100g
''';
      final result = OcrNutritionParser.parse(label);

      expect(result.caloriesKcal, closeTo(125.5, 0.1));
      expect(result.proteinG, closeTo(12.3, 0.1));
      expect(result.carbsG, closeTo(8.7, 0.1));
      expect(result.fatG, closeTo(4.1, 0.1));
    });

    test('8. Etiqueta con sodio en mg directamente', () {
      const label = '''
Energía 100 kcal
Proteína 5 g
Carbohidratos 12 g
Grasa 3 g
Sodio 450 mg
Porción: 100g
''';
      final result = OcrNutritionParser.parse(label);

      expect(result.sodiumMg, closeTo(450, 1));
    });

    test('9. Etiqueta sin datos nutricionales', () {
      const label = '''
Producto natural
Sin conservadores
100% orgánico
''';
      final result = OcrNutritionParser.parse(label);

      expect(result.caloriesKcal, isNull);
      expect(result.proteinG, isNull);
      expect(result.isComplete, isFalse);
    });

    test('10. Etiqueta con nombre detectado', () {
      const label = '''
Leche Entera Lala
Porción: 240ml
Calorías 150 kcal
Proteínas 8 g
Carbohidratos 12 g
Grasa 8 g
''';
      final result = OcrNutritionParser.parse(label);

      expect(result.name, isNotNull);
      expect(result.name, contains('Leche'));
      expect(result.caloriesKcal, closeTo(62.5, 1)); // 150 / 2.4
    });

    test('11. Etiqueta con fibra alimentaria', () {
      const label = '''
Valor energético: 200 kcal
Proteínas 10 g
Hidratos de carbono 25 g
Fibra alimentaria 4 g
Grasas totales 6 g
Porción: 100g
''';
      final result = OcrNutritionParser.parse(label);

      expect(result.fiberG, closeTo(4, 1));
    });

    test('12. Conversión kJ → kcal', () {
      const label = '''
Energía 837 kJ
Proteínas 10 g
Hidratos de carbono 20 g
Grasas 5 g
''';
      final result = OcrNutritionParser.parse(label);

      // 837 / 4.184 ≈ 200
      expect(result.caloriesKcal, closeTo(200, 1));
    });

    test('13. Etiqueta con grasa y lúpidos', () {
      const label = '''
Energía 300 kcal
Lípidos totales 12 g
Proteínas 20 g
Carbohidratos 25 g
Porción: 100g
''';
      final result = OcrNutritionParser.parse(label);

      expect(result.fatG, closeTo(12, 1));
    });

    test('14. Parseo exitoso con 3 macros', () {
      const label = '''
Calorías 250 kcal
Proteínas 15 g
Carbohidratos 30 g
Grasas 10 g
''';
      final result = OcrNutritionParser.parse(label);

      expect(result.isComplete, isTrue);
      expect(result.isSavable, isTrue);
    });

    test('15. Etiqueta con porción 250g (escalar a 100g)', () {
      const label = '''
Porción: 250g
Calorías 500 kcal
Proteínas 25 g
Carbohidratos 50 g
Grasa 15 g
''';
      final result = OcrNutritionParser.parse(label);

      // Debe escalar x0.4 (100/250)
      expect(result.caloriesKcal, closeTo(200, 1));
      expect(result.proteinG, closeTo(10, 1));
      expect(result.carbsG, closeTo(20, 1));
      expect(result.fatG, closeTo(6, 1));
    });
  });
}
