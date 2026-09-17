import 'package:flutter/material.dart';

import '../../../../core/services/dish_calculator.dart';
import '../../../../core/theme/app_theme.dart';

/// Tarjeta reutilizable para mostrar macros de un platillo (totales o por
/// ración) a partir de un [DishMacroTotals]. Aislada de la red para poder
/// testearse sin tocar repositorios.
class DishMacroCard extends StatelessWidget {
  const DishMacroCard({
    super.key,
    required this.totals,
    required this.title,
    this.targets,
  });

  final DishMacroTotals totals;
  final String title;

  /// Metas diarias opcionales para colorear los valores (aún no usadas).
  final DishMacroTotals? targets;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                title,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Text(
                '${totals.calories.round()} kcal',
                style: TextStyle(
                  color: AppMacroColors.resolve(context, AppColors.calories),
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _DishMacroStat(
                'Proteína',
                totals.protein,
                'g',
                AppColors.protein,
              ),
              _DishMacroStat('Carbos', totals.carbs, 'g', AppColors.carbs),
              _DishMacroStat('Grasa', totals.fat, 'g', AppColors.fat),
              _DishMacroStat('Fibra', totals.fiber, 'g', AppColors.fiber),
            ],
          ),
        ],
      ),
    );
  }
}

class _DishMacroStat extends StatelessWidget {
  const _DishMacroStat(this.label, this.value, this.unit, this.color);

  final String label;
  final double value;
  final String unit;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final resolvedColor = AppMacroColors.resolve(context, color);
    return Column(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: resolvedColor.withValues(alpha: 0.1),
            border: Border.all(color: resolvedColor.withValues(alpha: 0.3)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                value.toStringAsFixed(2),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: resolvedColor,
                  height: 1,
                ),
              ),
              Text(
                unit,
                style: TextStyle(
                  fontSize: 8,
                  color: resolvedColor.withValues(alpha: 0.7),
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: TextStyle(
            fontSize: 9,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
