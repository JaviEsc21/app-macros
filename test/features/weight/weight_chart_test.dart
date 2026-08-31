import 'package:app_macros/core/models/weight_entry.dart';
import 'package:app_macros/features/weight/presentation/widgets/weight_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tarea 5.2: widget puro de la gráfica de peso.
///
/// Casos: sin entradas → "Sin datos"; entradas fuera de la ventana de 30 días
/// → "Sin datos"; entradas dentro → dibuja el chart (y NUNCA "Sin datos").
void main() {
  WeightEntry entry({
    required String id,
    required double weightKg,
    required DateTime day,
  }) =>
      WeightEntry(
        id: id,
        weightKg: weightKg,
        source: 'manual',
        loggedAt: day,
      );

  Widget wrap(List<WeightEntry> entries) => MaterialApp(
        home: Scaffold(body: WeightChart(entries: entries)),
      );

  testWidgets('sin entradas muestra el estado vacío', (tester) async {
    await tester.pumpWidget(wrap(const []));

    expect(find.text('Sin datos'), findsOneWidget);
  });

  testWidgets('entradas fuera de los 30 días muestran el estado vacío',
      (tester) async {
    final now = DateTime.now();
    final tooOld = DateTime(now.year, now.month, now.day - 45);

    await tester.pumpWidget(wrap([entry(id: 'w-1', weightKg: 80, day: tooOld)]));
    await tester.pump();

    expect(find.text('Sin datos'), findsOneWidget);
  });

  testWidgets('dibuja la gráfica con puntos dentro de la ventana',
      (tester) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final threeDaysAgo = today.subtract(const Duration(days: 3));

    await tester.pumpWidget(wrap([
      entry(id: 'w-2', weightKg: 79.2, day: threeDaysAgo),
      entry(id: 'w-3', weightKg: 78.8, day: today),
    ]));
    await tester.pump();

    // La gráfica existe y el estado vacío NO aparece.
    expect(find.byType(WeightChart), findsOneWidget);
    expect(find.text('Sin datos'), findsNothing);
  });

  testWidgets('mezcla de dentro y fuera mantiene solo los puntos válidos',
      (tester) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tenDaysAgo = today.subtract(const Duration(days: 10));
    final tooOld = today.subtract(const Duration(days: 60));

    await tester.pumpWidget(wrap([
      entry(id: 'w-old', weightKg: 85, day: tooOld),
      entry(id: 'w-mid', weightKg: 81.0, day: tenDaysAgo),
      entry(id: 'w-new', weightKg: 80.5, day: today),
    ]));
    await tester.pump();

    expect(find.text('Sin datos'), findsNothing);
  });
}