import 'package:flutter/material.dart';

import '../../../../core/models/user_profile.dart';

/// Campo numérico con soporte de coma decimal y doc de rango.
/// Copiado de `_NumberField` del onboarding (hecho público para reuso).
class NumberField extends StatefulWidget {
  const NumberField({
    super.key,
    required this.label,
    required this.unit,
    this.value,
    required this.min,
    required this.max,
    this.decimals = 0,
    required this.onChanged,
    this.onCleared,
    this.hint,
  });

  final String label;
  final String unit;
  final double? value;
  final double min;
  final double max;
  final int decimals;
  final ValueChanged<double> onChanged;

  /// Si se indica, el campo es opcional: vaciarlo llama a este callback.
  final VoidCallback? onCleared;

  /// Texto de ayuda opcional bajo el rango.
  final String? hint;

  @override
  State<NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<NumberField> {
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.value != null
          ? widget.value!.toStringAsFixed(widget.decimals)
          : '',
    );
  }

  @override
  void didUpdateWidget(covariant NumberField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value) {
      final newText = widget.value != null
          ? widget.value!.toStringAsFixed(widget.decimals)
          : '';
      if (_controller.text != newText) {
        _controller.text = newText;
        _controller.selection = TextSelection.fromPosition(
          TextPosition(offset: newText.length),
        );
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.label,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _controller,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            suffixText: widget.unit,
          ),
          onChanged: (value) {
            if (value.trim().isEmpty) {
              widget.onCleared?.call();
              return;
            }
            final parsed = double.tryParse(value.replaceAll(',', '.'));
            if (parsed != null &&
                parsed >= widget.min &&
                parsed <= widget.max) {
              widget.onChanged(parsed);
            }
          },
        ),
        const SizedBox(height: 8),
        Text(
          'Rango: ${widget.min.toStringAsFixed(widget.decimals)} – ${widget.max.toStringAsFixed(widget.decimals)} ${widget.unit}',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
        if (widget.hint != null) ...[
          const SizedBox(height: 4),
          Text(
            widget.hint!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ],
      ],
    );
  }
}

/// Selector de sexo binario + fecha de nacimiento con datepicker.
/// Copiado de `_StepGenderBirthDate` del onboarding (sin header ni títulos).
class SexBirthDateField extends StatelessWidget {
  const SexBirthDateField({
    super.key,
    required this.sex,
    required this.birthDate,
    required this.onSexChanged,
    required this.onBirthDateChanged,
  });

  final Sex? sex;
  final DateTime? birthDate;
  final ValueChanged<Sex> onSexChanged;
  final ValueChanged<DateTime> onBirthDateChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Sexo',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: Sex.values.map((s) {
            final isSelected = sex == s;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: OutlinedButton.icon(
                  onPressed: () => onSexChanged(s),
                  icon: Icon(
                    s == Sex.male
                        ? Icons.male_rounded
                        : Icons.female_rounded,
                    size: 28,
                  ),
                  label: Text(s.label),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    backgroundColor: isSelected
                        ? theme.colorScheme.primaryContainer
                        : null,
                    foregroundColor: isSelected
                        ? theme.colorScheme.onPrimaryContainer
                        : null,
                    side: BorderSide(
                      color: isSelected
                          ? theme.colorScheme.primary
                          : theme.colorScheme.outline,
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 32),

        // ─── Fecha de nacimiento ───
        Text(
          'Fecha de nacimiento',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () async {
            final now = DateTime.now();
            final picked = await showDatePicker(
              context: context,
              initialDate: birthDate ??
                  DateTime(now.year - 25, now.month, now.day),
              firstDate: DateTime(1920),
              lastDate: DateTime(now.year - 18, now.month, now.day),
              locale: const Locale('es', 'MX'),
            );
            if (picked != null) {
              onBirthDateChanged(picked);
            }
          },
          icon: const Icon(Icons.calendar_today_rounded),
          label: Text(
            birthDate != null
                ? '${birthDate!.day}/${birthDate!.month}/${birthDate!.year} (${birthDate!.ageYears} años)'
                : 'Seleccionar fecha',
          ),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 56),
            alignment: Alignment.centerLeft,
          ),
        ),
      ],
    );
  }
}

/// Selector de nivel de actividad + objetivo (sin header).
/// Copiado de `_StepActivityGoal` del onboarding (solo la sección de datos).
class ActivityGoalSelector extends StatelessWidget {
  const ActivityGoalSelector({
    super.key,
    required this.activityLevel,
    required this.goal,
    required this.onActivityLevelChanged,
    required this.onGoalChanged,
  });

  final ActivityLevel activityLevel;
  final Goal goal;
  final ValueChanged<ActivityLevel> onActivityLevelChanged;
  final ValueChanged<Goal> onGoalChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Nivel de actividad',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        ...ActivityLevel.values.map((level) {
          final isSelected = activityLevel == level;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton(
              onPressed: () => onActivityLevelChanged(level),
              style: OutlinedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                backgroundColor: isSelected
                    ? theme.colorScheme.primaryContainer
                    : null,
                foregroundColor: isSelected
                    ? theme.colorScheme.onPrimaryContainer
                    : null,
                side: BorderSide(
                  color: isSelected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outline,
                  width: isSelected ? 2 : 1,
                ),
                alignment: Alignment.centerLeft,
              ),
              child: Text(level.label),
            ),
          );
        }),
        const SizedBox(height: 24),

        // ─── Objetivo ───
        Text(
          '¿Cuál es tu objetivo?',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: Goal.values.map((g) {
            final isSelected = goal == g;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: OutlinedButton(
                  onPressed: () => onGoalChanged(g),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    backgroundColor: isSelected
                        ? theme.colorScheme.primaryContainer
                        : null,
                    foregroundColor: isSelected
                        ? theme.colorScheme.onPrimaryContainer
                        : null,
                    side: BorderSide(
                      color: isSelected
                          ? theme.colorScheme.primary
                          : theme.colorScheme.outline,
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                  child: Text(
                    g.label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}
