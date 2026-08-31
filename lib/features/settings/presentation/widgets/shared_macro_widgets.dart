import 'package:flutter/material.dart';

/// Tarjeta resumen de macros (kcal objetivo + proteína/carbos/grasa).
/// Copiada de `_MacroSummaryCard` del onboarding (hecha pública).
class MacroSummaryCard extends StatelessWidget {
  const MacroSummaryCard({
    super.key,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.targetKcal,
  });

  final double proteinG;
  final double carbsG;
  final double fatG;
  final int targetKcal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text(
            '$targetKcal kcal/día',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              MacroColumn(
                label: 'Proteína',
                grams: proteinG,
                color: theme.colorScheme.error,
              ),
              MacroColumn(
                label: 'Carbos',
                grams: carbsG,
                color: Colors.orange,
              ),
              MacroColumn(
                label: 'Grasa',
                grams: fatG,
                color: theme.colorScheme.tertiary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Columna individual de un macro en la tarjeta resumen.
class MacroColumn extends StatelessWidget {
  const MacroColumn({
    super.key,
    required this.label,
    required this.grams,
    required this.color,
  });

  final String label;
  final double grams;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          '${grams.round()}g',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                color: color,
              ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      ],
    );
  }
}

/// Slider de g/kg de peso corporal para un macro.
class GKgSlider extends StatelessWidget {
  const GKgSlider({
    super.key,
    required this.label,
    required this.value,
    required this.grams,
    required this.color,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final double value; // g/kg
  final double grams; // total grams
  final Color color;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final divisions = ((max - min) * 10).round();
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '$label (${value.toStringAsFixed(1)} g/kg)',
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${grams.round()} g',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderThemeData(
            activeTrackColor: color,
            thumbColor: color,
            overlayColor: color.withValues(alpha: 0.2),
            inactiveTrackColor: color.withValues(alpha: 0.2),
          ),
          child: Slider(
            value: value,
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

/// Fila de "macro calculado" (display, sin edición).
class MacroCalcDisplay extends StatelessWidget {
  const MacroCalcDisplay({
    super.key,
    required this.label,
    required this.grams,
    required this.color,
  });

  final String label;
  final double grams;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                Icon(Icons.lock_outline, size: 16, color: color),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    '$label (calculado)',
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${grams.round()} g',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
          ),
        ],
      ),
    );
  }
}

/// Chip de preset de macros.
class PresetChip extends StatelessWidget {
  const PresetChip({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      label: Text(label),
      onPressed: onTap,
    );
  }
}