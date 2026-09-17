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
  test('16. Etiqueta bilingüe NOM-051 (formato real NUTRITION FACTS)', () {
      const label = '''
DATOS DE NUTRICIÓN / NUTRITION FACTS
Tamaño por Ración / Serving Size 250 mL
Raciones por Envase / Serving per Container 3.8
Cantidad por Ración / Amount per Serving
Energía / Energy 550 kJ (130 Cal)
Grasa Total / Total Fat 5 g
Sodio / Sodium 160 mg
Carbohidrato Total / Total Carbohydrate 13 g
Azúcares / Sugars 13 g
Proteína | Protein 8 g
''';
      final result = OcrNutritionParser.parse(label);

      // La parte en inglés entre etiqueta y valor (~10-22 chars) entra en
      // el gap de 25. Porción 250 mL → factor 0.4 (100/250).
      expect(result.servingSizeG, closeTo(250, 1));
      expect(result.caloriesKcal, closeTo(52.58, 1)); // 550 kJ → 131.45 × 0.4
      expect(result.proteinG, closeTo(3.2, 0.1)); // 8 × 0.4
      expect(result.carbsG, closeTo(5.2, 0.1)); // 13 × 0.4
      expect(result.fatG, closeTo(2, 0.1)); // 5 × 0.4
      expect(result.sodiumMg, closeTo(64, 1)); // 160 × 0.4
      expect(result.isSavable, isTrue);
    });

    test('17. Valor en la línea siguiente (OCR separa etiqueta y valor)', () {
      const label = '''
Energía / Energy
130 Cal
Proteína / Protein
8 g
Hidratos de carbono / Total Carbohydrate
13 g
Grasa Total / Total Fat
5 g
''';
      final result = OcrNutritionParser.parse(label);

      // `\D{0,25}` casa el salto de línea.
      expect(result.caloriesKcal, closeTo(130, 1));
      expect(result.proteinG, closeTo(8, 1));
      expect(result.carbsG, closeTo(13, 1));
      expect(result.fatG, closeTo(5, 1));
      expect(result.isSavable, isTrue);
    });

    test('18. Ruido OCR del sodio: "160mq" en vez de "160mg"', () {
      const label = '''
Energía 80 kcal
Sodio / Sodium 160mq
Proteína 8 g
Carbohidrato Total 13 g
Grasa Total 5 g
''';
      final result = OcrNutritionParser.parse(label);

      expect(result.sodiumMg, closeTo(160, 1));
      expect(result.isSavable, isTrue);
    });

    test('19. Geometría: ML Kit agrupa por columnas (galleta real, §8.14)', () {
      // ML Kit devuelve cada celda como línea aparte, agrupada por COLUMNA:
      // todas las etiquetas primero, luego todos los valores, luego %VDR.
      // Las celdas de una misma FILA comparten banda vertical (Y).
      OcrTextLine cell(String text, int row, {int col = 0}) => OcrTextLine(
            text: text,
            top: row * 40.0,
            left: col * 200.0,
            bottom: row * 40.0 + 36,
          );

      final lines = <OcrTextLine>[
        cell('DE AVENA', 0),
        cell('GALLEThocolate', 1),
        cell('rormación Nutriciond', 2),
        cell('Tamaño de la porción: 22 g', 3),
        cell('Porciones por envase: 2', 4),
        cell('Energía (k)', 5, col: 0),
        cell('Grasa total (a)', 6, col: 0),
        cell('Grasa saturada (g)', 7, col: 0),
        cell('Grasa trans (a)', 8, col: 0),
        cell('Sodio (mg)', 9, col: 0),
        cell('Carbohidratos totales (g)', 10, col: 0),
        cell('Azúcares añadidos (g)', 11, col: 0),
        cell('Fbra dietética (g)', 12, col: 0),
        cell('Proteina (g)', 13, col: 0),
        cell('Potasio (mg)', 14, col: 0),
        cell('364', 5, col: 1),
        cell('3.5', 6, col: 1),
        cell('0.9', 7, col: 1),
        cell('0.0', 8, col: 1),
        cell('53.1', 9, col: 1),
        cell('13.2', 10, col: 1),
        cell('5.5', 11, col: 1),
        cell('0.5', 12, col: 1),
        cell('1.2', 13, col: 1),
        cell('22.3', 14, col: 1),
        cell('%VDR', 5, col: 2),
        cell('43%', 5, col: 2),
      ];

      final result = OcrNutritionParser.parseLines(lines);

      expect(result.caloriesKcal, closeTo(364, 1));
      expect(result.fatG, closeTo(3.5, 1));
      expect(result.sodiumMg, closeTo(53.1, 1));
      expect(result.carbsG, closeTo(13.2, 1));
      expect(result.sugarG, closeTo(5.5, 1));
      expect(result.fiberG, closeTo(0.5, 1));
      expect(result.proteinG, closeTo(1.2, 1));
      expect(result.isSavable, isTrue);
    });

    test('20. Cordura: tabla "Por 100 g" no se reescala con la porción 22 g',
        () {
      // La tabla de la galleta trae columna "Por 100 g" junto a "Tamaño de la
      // porción: 22 g". Reescalar daría 1654 kcal/100 g (imposible): el parser
      // debe dejar los valores tal cual (factor = 1).
      OcrTextLine cell(String text, int row, {int col = 0}) => OcrTextLine(
            text: text,
            top: row * 40.0,
            left: col * 200.0,
            bottom: row * 40.0 + 36,
          );

      final lines = <OcrTextLine>[
        cell('Tamaño de la porción: 22 g', 0),
        cell('Energía (k)', 1, col: 0),
        cell('Proteina (g)', 2, col: 0),
        cell('Carbohidratos totales (g)', 3, col: 0),
        cell('364', 1, col: 1),
        cell('1.2', 2, col: 1),
        cell('13.2', 3, col: 1),
      ];

      final result = OcrNutritionParser.parseLines(lines);

      expect(result.caloriesKcal, closeTo(364, 1)); // NO 1654
      expect(result.proteinG, closeTo(1.2, 1)); // NO 5.45
      expect(result.carbsG, closeTo(13.2, 1)); // NO 60
    });

    test('21. Geometría: fila con etiqueta y valor en la MISMA celda', () {
      // Variante donde ML Kit une etiqueta y valor en un solo TextLine.
      final lines = <OcrTextLine>[
        OcrTextLine(
          text: 'Datos de nutrición',
          top: 0,
          left: 0,
          bottom: 30,
        ),
        OcrTextLine(
          text: 'Energía 250 kcal',
          top: 40,
          left: 0,
          bottom: 70,
        ),
        OcrTextLine(
          text: 'Grasa Total 5 g',
          top: 80,
          left: 0,
          bottom: 110,
        ),
        OcrTextLine(
          text: 'Proteína 8 g',
          top: 120,
          left: 0,
          bottom: 150,
        ),
        OcrTextLine(
          text: 'Carbohidrato Total 13 g',
          top: 160,
          left: 0,
          bottom: 190,
        ),
      ];

      final result = OcrNutritionParser.parseLines(lines);

      expect(result.caloriesKcal, closeTo(250, 1));
      expect(result.fatG, closeTo(5, 1));
      expect(result.proteinG, closeTo(8, 1));
      expect(result.carbsG, closeTo(13, 1));
      expect(result.isSavable, isTrue);
    });

    test('22. La fila de energía prefiere kcal sobre kJ (leche real, §8.14)',
        () {
      // "Energía / Energy 550 kJ (130 KCal)": el primer número es kJ, pero la
      // kcal anotada como tal debe ganar (130, no 550/4.184 ni 550 como kcal).
      final lines = <OcrTextLine>[
        OcrTextLine(
          text: 'Tamaño por Ración / Serving Size (250 mL)',
          top: 0,
          left: 0,
          bottom: 30,
        ),
        OcrTextLine(
          text: 'Energía / Energy 550 kJ',
          top: 40,
          left: 0,
          bottom: 70,
        ),
        OcrTextLine(
          text: '(130 KCal)',
          top: 40,
          left: 300,
          bottom: 70,
        ),
        OcrTextLine(
          text: 'Grasa Total / Total Fat',
          top: 80,
          left: 0,
          bottom: 110,
        ),
        OcrTextLine(
          text: 'Proteina / Protein',
          top: 120,
          left: 0,
          bottom: 150,
        ),
        OcrTextLine(
          text: '8g',
          top: 120,
          left: 300,
          bottom: 150,
        ),
        OcrTextLine(
          text: 'Carbohidrato Total / Total Carbohydrate 13g',
          top: 160,
          left: 0,
          bottom: 190,
        ),
      ];

      final result = OcrNutritionParser.parseLines(lines);

      // 130 kcal por porción de 250 mL → 52 kcal/100 mL.
      expect(result.caloriesKcal, closeTo(52, 1));
      expect(result.proteinG, closeTo(3.2, 1)); // 8 g × 0.4
      expect(result.carbsG, closeTo(5.2, 1)); // 13 g × 0.4
      expect(result.isSavable, isTrue);
    });

    test('23. Los porcentajes %VDR no se toman como valores', () {
      OcrTextLine cell(String text, int row, {int col = 0}) => OcrTextLine(
            text: text,
            top: row * 40.0,
            left: col * 200.0,
            bottom: row * 40.0 + 36,
          );

      // Solo se capturó la columna %VDR de la galleta: energía 43%, grasa 4.5%.
      final lines = <OcrTextLine>[
        cell('Energía (k)', 0),
        cell('Grasa total (a)', 1),
        cell('43%', 0, col: 2),
        cell('4.5%', 1, col: 2),
      ];

      final result = OcrNutritionParser.parseLines(lines);

      expect(result.caloriesKcal, isNull);
      expect(result.fatG, isNull);
      expect(result.isSavable, isFalse);
    });

    test('24. Cabecera "Por 100 g" evita reescalar aunque haya porción', () {
      OcrTextLine cell(String text, int row, {int col = 0}) => OcrTextLine(
            text: text,
            top: row * 40.0,
            left: col * 200.0,
            bottom: row * 40.0 + 36,
          );

      final lines = <OcrTextLine>[
        cell('Tamaño de la porción: 22 g', 0),
        cell('Por 100g', 1),
        cell('Por porción', 1, col: 1),
        cell('Energía (k)', 2),
        cell('Grasa total (a)', 3),
        cell('Proteina (g)', 4),
        cell('364', 2, col: 1),
        cell('3.5', 3, col: 1),
        cell('1.2', 4, col: 1),
      ];

      final result = OcrNutritionParser.parseLines(lines);

      // Con energía=364 por porción de 22 g, el guard de cordura (>1500)
      // TAMBIÉN daría factor=1; este test confirma que es la cabecera "Por
      // 100g" la que lo fuerza (valores ya normalizados, porción ignorada).
      expect(result.caloriesKcal, closeTo(364, 1));
      expect(result.fatG, closeTo(3.5, 1));
      expect(result.proteinG, closeTo(1.2, 1));
      expect(result.servingSizeG, 22);
      expect(result.isSavable, isTrue);
    });

    test('25. "Energía de Grasa / Fat Energy" no se toma como energía', () {
      OcrTextLine cell(String text, int row, {int col = 0}) => OcrTextLine(
            text: text,
            top: row * 40.0,
            left: col * 200.0,
            bottom: row * 40.0 + 36,
          );

      // Leche real (§8.14): el recorte cae en la parte BAJA de la etiqueta y
      // la única fila tipo "energía" visible es "Energía de Grasa / Fat
      // Energy 200 kJ (50 KCal)". OJO: "50" es la energía SOLO de la grasa,
      // no la energía total → debe ignorarse (kcal null, tabla incompleta).
      final lines = <OcrTextLine>[
        cell('Energia de Grasa / Fat Energy 200 kJ', 0),
        cell(
          '(50 KCal)',
          0,
          col: 2,
        ),
        cell('Proteina / Protein', 1),
        cell('Carbohidrato Total / Total Carbohydrate 13g', 2),
        cell('8g', 1, col: 1),
        cell('13g', 2, col: 1),
      ];

      final result = OcrNutritionParser.parseLines(lines);

      expect(result.caloriesKcal, isNull);
      expect(result.proteinG, closeTo(8, 1));
      expect(result.carbsG, closeTo(13, 1));
      // Sin energía no se puede guardar: la tabla visble está incompleta.
      expect(result.isSavable, isFalse);
    });

    test('26. La celda del valor se une a su etiqueta aunque no se solape', () {
      // Galleta real (§8.14): el recuadro del valor ("13.2") empieza unos
      // píxeles DEBAJO de donde termina la etiqueta (solape 0) y el criterio
      // antiguo (ratio ≥ 25%) lo perdía → carbs=null. El criterio por centro
      // (dentro de ± media altura) debe fusionarlos sin mezclar la fila
      // siguiente (que queda 40 px más abajo).
      final lines = <OcrTextLine>[
        OcrTextLine(text: 'Carbohidratos totales (g)', top: 0, left: 0, bottom: 16),
        OcrTextLine(text: '13.2', top: 18, left: 200, bottom: 34),
        OcrTextLine(text: 'Proteina (g)', top: 40, left: 0, bottom: 56),
        OcrTextLine(text: '1.2', top: 58, left: 200, bottom: 74),
        OcrTextLine(text: 'Energía (k)', top: 80, left: 0, bottom: 96),
        // Mismo "desfase" de solape 0 en la fila de energía (value justo debajo).
        OcrTextLine(text: '364', top: 98, left: 200, bottom: 114),
      ];

      final result = OcrNutritionParser.parseLines(lines);

      expect(result.carbsG, closeTo(13.2, 1));
      expect(result.proteinG, closeTo(1.2, 1));
      expect(result.caloriesKcal, closeTo(364, 1));
      expect(result.isSavable, isTrue); // kcal + carbs + protein
    });

    test('27. Panel denso: cada valor se une a la ETIQUETA más cercana (leche)', () {
      // Leche real (§8.14): el panel es denso (filas cada 40 px) y hay una
      // columna %VD. Celdas "extraviadas" ("139" del calcio, "<1g" de fibra)
      // comparten banda Y con otros nutrientes; la asignación por centro más
      // cercano debe dejar cada valor en su propia fila.
      OcrTextLine cell(String text, int row, {int col = 0}) => OcrTextLine(
            text: text,
            top: row * 40.0,
            left: col * 200.0,
            bottom: row * 40.0 + 36,
          );

      final lines = <OcrTextLine>[
        cell('Energía / Energy 550 kJ', 0),
        cell('Grasa Total / Total Fat', 1),
        cell('Fibra Dietética / Dietary Fiber', 2),
        cell('Azúcares / Sugars', 3),
        cell('Proteina / Protein', 4),
        cell('Calcio /Calcium', 5),
        // Columna de valores (algunas con su centro desplazado ~+8px).
        cell('5g', 1, col: 1),
        cell('<1g', 2, col: 1),
        // El "139" del calcio quedó desplazado hacia ABAJO (como en el OCR
        // real) y comparte banda con azúcares; debe ir a calcio igualmente.
        OcrTextLine(
          text: '139',
          top: 174,
          left: 200,
          bottom: 210,
        ),
        cell('8g', 3, col: 1),
        cell('8g', 4, col: 1),
      ];

      final result = OcrNutritionParser.parseLines(lines);

      expect(result.caloriesKcal, closeTo(550 / 4.184, 1)); // kJ → kcal
      expect(result.fatG, closeTo(5, 1));
      expect(result.sugarG, closeTo(8, 1));
      expect(result.proteinG, closeTo(8, 1));
      expect(result.isSavable, isTrue); // kcal + fat + sugar + protein
    });
  });
}
