import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../../core/models/weight_entry.dart';
import '../../../../core/theme/app_theme.dart';

/// Gráfica de línea con la evolución del peso en los últimos 30 días.
///
/// Widget PURO: recibe las entradas ya cargadas (sin providers ni red), lo que
/// lo hace directamente testeable. Si no hay datos dentro de la ventana de
/// 30 días muestra un texto "Sin datos" en lugar de una gráfica vacía.
class WeightChart extends StatelessWidget {
  const WeightChart({super.key, required this.entries, this.height = 220});

  final List<WeightEntry> entries;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return _empty(context);

    // Puntos ordenados asc por loggedAt (eje temporal del gráfico).
    final sorted = [...entries]
      ..sort((a, b) => a.loggedAt.compareTo(b.loggedAt));

    // Ventana de 30 días calendario terminando HOY (día 0 = hoy - 29).
    final now = DateTime.now();
    final endDay = DateTime(now.year, now.month, now.day);
    final startDay = DateTime(endDay.year, endDay.month, endDay.day - 29);

    final spots = <FlSpot>[];
    for (final entry in sorted) {
      final day = DateTime(
          entry.loggedAt.year, entry.loggedAt.month, entry.loggedAt.day);
      if (day.isBefore(startDay)) continue;
      final x =
          day.difference(startDay).inDays.clamp(0, 29).toDouble();
      spots.add(FlSpot(x, entry.weightKg));
    }

    if (spots.isEmpty) return _empty(context);

    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
        child: LineChart(
          _buildData(context, spots, startDay),
          // Sin animación implícita: evita timers en tests y parpadeos.
          duration: Duration.zero,
        ),
      ),
    );
  }

  LineChartData _buildData(
    BuildContext context,
    List<FlSpot> spots,
    DateTime startDay,
  ) {
    final theme = Theme.of(context);
    final axisStyle = TextStyle(
      fontSize: 10,
      color: theme.colorScheme.onSurfaceVariant,
    );

    // Rango Y con margen: al menos ±1 kg si todos los puntos están juntos.
    var minY = spots.map((s) => s.y).reduce(math.min);
    var maxY = spots.map((s) => s.y).reduce(math.max);
    if (maxY - minY < 1) {
      minY -= 1;
      maxY += 1;
    } else {
      final pad = (maxY - minY) * 0.15;
      minY -= pad;
      maxY += pad;
    }

    return LineChartData(
      minX: 0,
      maxX: 29,
      minY: minY,
      maxY: maxY,
      gridData: FlGridData(
        show: true,
        drawVerticalLine: false,
        getDrawingHorizontalLine: (value) => FlLine(
          color: theme.colorScheme.outlineVariant,
          strokeWidth: 1,
        ),
      ),
      borderData: FlBorderData(show: false),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles:
            const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 36,
            getTitlesWidget: (value, meta) => SideTitleWidget(
              meta: meta,
              child: Text(value.toStringAsFixed(0), style: axisStyle),
            ),
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 26,
            interval: 5,
            getTitlesWidget: (value, meta) {
              final day = startDay.add(Duration(days: value.round()));
              return SideTitleWidget(
                meta: meta,
                child: Text('${day.day}', style: axisStyle),
              );
            },
          ),
        ),
      ),
      lineBarsData: [
        LineChartBarData(
          spots: spots,
          isCurved: true,
          color: AppMacroColors.macro(context, AppColors.neonCyan, LightColors.neonCyan),
          barWidth: 3,
          isStrokeCapRound: true,
          dotData: FlDotData(show: true),
          belowBarData: BarAreaData(
            show: true,
            color: AppMacroColors.macro(context, AppColors.neonCyan, LightColors.neonCyan)
                .withValues(alpha: 0.08),
          ),
        ),
      ],
    );
  }

  Widget _empty(BuildContext context) {
    return SizedBox(
      height: height,
      child: Center(
        child: Text(
          'Sin datos',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      ),
    );
  }
}