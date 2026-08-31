import 'package:flutter/material.dart';

/// Botón compartido para añadir un alimento, usado en el diario y en el
/// dashboard. Tarjeta con icono "+" y texto, estilo hogar.
class AddFoodButton extends StatelessWidget {
  const AddFoodButton({
    super.key,
    required this.onTap,
    this.margin = EdgeInsets.zero,
  });

  final VoidCallback onTap;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: margin,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(
                Icons.add_circle_outline_rounded,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 12),
              Text(
                'Agregar alimento',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
