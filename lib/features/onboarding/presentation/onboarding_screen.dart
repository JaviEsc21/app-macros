import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../main.dart';
import '../../../core/models/user_profile.dart';
import '../../../core/services/mifflin_st_jeor.dart';
import '../../../router.dart';

/// Estado del onboarding (step actual + datos acumulados).
class OnboardingState {
  OnboardingState({
    this.currentStep = 0,
    this.sex,
    this.birthDate,
    this.heightCm,
    this.weightKg,
    this.activityLevel,
    this.goal,
    this.macroSplit = const MacroSplit.defaultSplit(),
  });

  final int currentStep;
  final Sex? sex;
  final DateTime? birthDate;
  final double? heightCm;
  final double? weightKg;
  final ActivityLevel? activityLevel;
  final Goal? goal;
  final MacroSplit macroSplit;

  static const totalSteps = 4;

  bool get canAdvance {
    return switch (currentStep) {
      0 => sex != null && birthDate != null,
      1 => heightCm != null && weightKg != null,
      2 => activityLevel != null && goal != null,
      3 => true, // Sliders siempre válidos
      _ => false,
    };
  }

  bool get isLastStep => currentStep == totalSteps - 1;

  int get age {
    if (birthDate == null) return 0;
    final now = DateTime.now();
    int age = now.year - birthDate!.year;
    if (now.month < birthDate!.month ||
        (now.month == birthDate!.month && now.day < birthDate!.day)) {
      age--;
    }
    return age;
  }

  OnboardingState copyWith({
    int? currentStep,
    Sex? sex,
    DateTime? birthDate,
    double? heightCm,
    double? weightKg,
    ActivityLevel? activityLevel,
    Goal? goal,
    MacroSplit? macroSplit,
  }) {
    return OnboardingState(
      currentStep: currentStep ?? this.currentStep,
      sex: sex ?? this.sex,
      birthDate: birthDate ?? this.birthDate,
      heightCm: heightCm ?? this.heightCm,
      weightKg: weightKg ?? this.weightKg,
      activityLevel: activityLevel ?? this.activityLevel,
      goal: goal ?? this.goal,
      macroSplit: macroSplit ?? this.macroSplit,
    );
  }
}

final onboardingProvider =
    StateNotifierProvider<OnboardingNotifier, OnboardingState>((ref) {
  return OnboardingNotifier();
});

class OnboardingNotifier extends StateNotifier<OnboardingState> {
  OnboardingNotifier() : super(OnboardingState());

  void nextStep() {
    if (state.currentStep < OnboardingState.totalSteps - 1) {
      state = state.copyWith(currentStep: state.currentStep + 1);
    }
  }

  void previousStep() {
    if (state.currentStep > 0) {
      state = state.copyWith(currentStep: state.currentStep - 1);
    }
  }

  void setSex(Sex? sex) => state = state.copyWith(sex: sex);
  void setBirthDate(DateTime? date) => state = state.copyWith(birthDate: date);
  void setHeight(double? h) => state = state.copyWith(heightCm: h);
  void setWeight(double? w) => state = state.copyWith(weightKg: w);
  void setActivityLevel(ActivityLevel? l) =>
      state = state.copyWith(activityLevel: l);
  void setGoal(Goal? g) => state = state.copyWith(goal: g);

  void setMacros(MacroSplit split) => state = state.copyWith(macroSplit: split);

  void setProteinGPerKg(double value) {
    state = state.copyWith(
      macroSplit: MacroSplit(
        proteinGPerKg: value,
        fatGPerKg: state.macroSplit.fatGPerKg,
      ),
    );
  }

  void setFatGPerKg(double value) {
    state = state.copyWith(
      macroSplit: MacroSplit(
        proteinGPerKg: state.macroSplit.proteinGPerKg,
        fatGPerKg: value,
      ),
    );
  }

  Future<void> complete() async {
    // Calcular metas usando Mifflin-St Jeor
    final targets = MifflinStJeor.calculateAll(
      sex: state.sex!,
      weightKg: state.weightKg!,
      heightCm: state.heightCm!,
      age: state.age,
      activityLevel: state.activityLevel!,
      goal: state.goal!,
      split: state.macroSplit,
    );

    // Persistir en Supabase
    final user = supabase.auth.currentUser;
    if (user == null) return;

    // 1. Crear perfil
    await supabase.from('profiles').upsert({
      'id': user.id,
      'email': user.email ?? '',
      'full_name': user.userMetadata?['full_name'],
      'sex': state.sex!.name,
      'birth_date': state.birthDate!.toIso8601String().split('T').first,
      'height_cm': state.heightCm,
      'weight_kg': state.weightKg,
      'activity_level': state.activityLevel!.name,
      'goal': state.goal!.toDbValue(),
      'macro_split': state.macroSplit.toMap(),
    });

    // 2. Guardar metas diarias
    await supabase.from('daily_targets').upsert({
      'user_id': user.id,
      'target_calories_kcal': targets.targetCaloriesKcal,
      'target_protein_g': targets.targetProteinG,
      'target_carbs_g': targets.targetCarbsG,
      'target_fat_g': targets.targetFatG,
      'bmr_kcal': targets.bmrKcal,
      'tdee_kcal': targets.tdeeKcal,
    });
  }
}

// ═══════════════════════════════════════════════════════
// Onboarding Screen
// ═══════════════════════════════════════════════════════

class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(onboardingProvider);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // ─── Progress indicator ───
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
              child: Row(
                children: [
                  if (state.currentStep > 0)
                    IconButton(
                      onPressed: () =>
                          ref.read(onboardingProvider.notifier).previousStep(),
                      icon: const Icon(Icons.arrow_back_ios_new_rounded),
                    )
                  else
                    const SizedBox(width: 48),
                  Expanded(
                    child: LinearProgressIndicator(
                      value: (state.currentStep + 1) /
                          OnboardingState.totalSteps,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '${state.currentStep + 1}/${OnboardingState.totalSteps}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),

            // ─── Step content ───
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: switch (state.currentStep) {
                  0 => const _StepGenderBirthDate(key: ValueKey(0)),
                  1 => const _StepBodyMeasurements(key: ValueKey(1)),
                  2 => const _StepActivityGoal(key: ValueKey(2)),
                  3 => const _StepMacroSplit(key: ValueKey(3)),
                  _ => const SizedBox.shrink(),
                },
              ),
            ),

            // ─── Next / Complete button ───
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: _OnboardingButton(ref: ref),
            ),
          ],
        ),
      ),
    );
  }
}

class _OnboardingButton extends ConsumerStatefulWidget {
  const _OnboardingButton({required this.ref});
  final WidgetRef ref;

  @override
  ConsumerState<_OnboardingButton> createState() => _OnboardingButtonState();
}

class _OnboardingButtonState extends ConsumerState<_OnboardingButton> {
  bool _isSaving = false;
  String? _saveError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = ref.watch(onboardingProvider);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_saveError != null) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.error.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: theme.colorScheme.error.withValues(alpha: 0.3),
              ),
            ),
            child: Text(
              _saveError!,
              style: TextStyle(color: theme.colorScheme.error, fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ),
        ],
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: (state.canAdvance && !_isSaving)
                ? () async {
                    final notifier = ref.read(onboardingProvider.notifier);
                    if (state.isLastStep) {
                      setState(() {
                        _isSaving = true;
                        _saveError = null;
                      });
                      try {
                        await notifier.complete();
                        if (context.mounted) {
                          ref.read(authStateProvider.notifier).state =
                              AuthStatus.authenticated;
                        }
                      } catch (e) {
                        if (mounted) {
                          setState(() {
                            _isSaving = false;
                            _saveError = 'Error: ${e.toString()}';
                          });
                        }
                      }
                    } else {
                      notifier.nextStep();
                    }
                  }
                : null,
            child: _isSaving
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    state.isLastStep ? '¡Comenzar!' : 'Siguiente',
                  ),
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════
// Step 0: Sexo y Fecha de nacimiento
// ═══════════════════════════════════════════════════════

class _StepGenderBirthDate extends ConsumerWidget {
  const _StepGenderBirthDate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(onboardingProvider);
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Cuéntanos sobre ti',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Necesitamos estos datos para calcular tus calorías objetivo.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 32),

          // ─── Sexo ───
          Text(
            'Sexo',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: Sex.values.map((sex) {
              final isSelected = state.sex == sex;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        ref.read(onboardingProvider.notifier).setSex(sex),
                    icon: Icon(
                      sex == Sex.male
                          ? Icons.male_rounded
                          : Icons.female_rounded,
                      size: 28,
                    ),
                    label: Text(sex.label),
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
                initialDate: state.birthDate ??
                    DateTime(now.year - 25, now.month, now.day),
                firstDate: DateTime(1920),
                lastDate: DateTime(now.year - 18, now.month, now.day),
                locale: const Locale('es', 'MX'),
              );
              if (picked != null) {
                ref
                    .read(onboardingProvider.notifier)
                    .setBirthDate(picked);
              }
            },
            icon: const Icon(Icons.calendar_today_rounded),
            label: Text(
              state.birthDate != null
                  ? '${state.birthDate!.day}/${state.birthDate!.month}/${state.birthDate!.year} (${state.age} años)'
                  : 'Seleccionar fecha',
            ),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 56),
              alignment: Alignment.centerLeft,
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════
// Step 1: Altura y Peso
// ═══════════════════════════════════════════════════════

class _StepBodyMeasurements extends ConsumerWidget {
  const _StepBodyMeasurements({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(onboardingProvider);
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tus medidas',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Estos datos nos ayudan a calcular tu metabolismo basal.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 32),

          // ─── Altura ───
          _NumberField(
            label: 'Altura',
            unit: 'cm',
            value: state.heightCm,
            min: 50,
            max: 250,
            decimals: 1,
            onChanged: (v) =>
                ref.read(onboardingProvider.notifier).setHeight(v),
          ),
          const SizedBox(height: 24),

          // ─── Peso ───
          _NumberField(
            label: 'Peso actual',
            unit: 'kg',
            value: state.weightKg,
            min: 20,
            max: 300,
            decimals: 1,
            onChanged: (v) =>
                ref.read(onboardingProvider.notifier).setWeight(v),
          ),
        ],
      ),
    );
  }
}

class _NumberField extends StatefulWidget {
  const _NumberField({
    required this.label,
    required this.unit,
    this.value,
    required this.min,
    required this.max,
    this.decimals = 0,
    required this.onChanged,
  });

  final String label;
  final String unit;
  final double? value;
  final double min;
  final double max;
  final int decimals;
  final ValueChanged<double> onChanged;

  @override
  State<_NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<_NumberField> {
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
  void didUpdateWidget(covariant _NumberField oldWidget) {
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
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════
// Step 2: Nivel de actividad y objetivo
// ═══════════════════════════════════════════════════════

class _StepActivityGoal extends ConsumerWidget {
  const _StepActivityGoal({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(onboardingProvider);
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Actividad y objetivo',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '¿Qué tan activo eres y qué buscas lograr?',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),

          // ─── Nivel de actividad ───
          Text(
            'Nivel de actividad',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          ...ActivityLevel.values.map((level) {
            final isSelected = state.activityLevel == level;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton(
                onPressed: () => ref
                    .read(onboardingProvider.notifier)
                    .setActivityLevel(level),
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
            children: Goal.values.map((goal) {
              final isSelected = state.goal == goal;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: OutlinedButton(
                    onPressed: () =>
                        ref.read(onboardingProvider.notifier).setGoal(goal),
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
                      goal.label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════
// Step 3: Macros por g/kg de peso corporal
// ═══════════════════════════════════════════════════════

class _StepMacroSplit extends ConsumerWidget {
  const _StepMacroSplit({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(onboardingProvider);
    final notifier = ref.read(onboardingProvider.notifier);
    final theme = Theme.of(context);
    final split = state.macroSplit;
    final weight = state.weightKg ?? 70;

    // Calcular gramos preview
    final proteinG = weight * split.proteinGPerKg;
    final fatG = weight * split.fatGPerKg;
    final proteinKcal = proteinG * 4;
    final fatKcal = fatG * 9;

    // Usar targetKcal real si existe, sino estimar
    final targetKcal = state.weightKg != null
        ? MifflinStJeor.calculateAll(
            sex: state.sex!,
            weightKg: state.weightKg!,
            heightCm: state.heightCm!,
            age: state.age,
            activityLevel: state.activityLevel!,
            goal: state.goal!,
            split: split,
          ).targetCaloriesKcal
        : 2000;

    final carbsKcal = targetKcal - proteinKcal - fatKcal;
    final carbsG = carbsKcal > 0 ? carbsKcal / 4 : 0.0;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Macros por kilo',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Ajusta la proteína y grasa por kg de peso. Los carbohidratos se calculan automáticamente.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),

          // ─── Resumen visual ───
          _MacroSummaryCard(
            proteinG: proteinG,
            carbsG: carbsG,
            fatG: fatG,
            targetKcal: targetKcal,
          ),
          const SizedBox(height: 24),

          // ─── Proteína slider ───
          _GKgSlider(
            label: 'Proteína',
            value: split.proteinGPerKg,
            grams: proteinG,
            color: theme.colorScheme.error,
            min: 1.0,
            max: 3.0,
            onChanged: (v) => notifier.setProteinGPerKg(v),
          ),
          const SizedBox(height: 16),

          // ─── Grasa slider ───
          _GKgSlider(
            label: 'Grasa',
            value: split.fatGPerKg,
            grams: fatG,
            color: theme.colorScheme.tertiary,
            min: 0.5,
            max: 1.5,
            onChanged: (v) => notifier.setFatGPerKg(v),
          ),
          const SizedBox(height: 16),

          // ─── Carbohidratos (calculado, solo display) ───
          _MacroCalcDisplay(
            label: 'Carbohidratos',
            grams: carbsG,
            color: Colors.orange,
          ),
          const SizedBox(height: 24),

          // ─── Presets ───
          Text(
            'Presets',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _PresetChip(
                label: 'Alto P (2.2/0.8)',
                onTap: () => notifier.setMacros(
                  const MacroSplit(proteinGPerKg: 2.2, fatGPerKg: 0.8),
                ),
              ),
              _PresetChip(
                label: 'Equilibrado (2.0/1.0)',
                onTap: () => notifier.setMacros(
                  const MacroSplit(proteinGPerKg: 2.0, fatGPerKg: 1.0),
                ),
              ),
              _PresetChip(
                label: 'Bajo carb (1.8/1.2)',
                onTap: () => notifier.setMacros(
                  const MacroSplit(proteinGPerKg: 1.8, fatGPerKg: 1.2),
                ),
              ),
              _PresetChip(
                label: 'Alto carb (1.6/0.8)',
                onTap: () => notifier.setMacros(
                  const MacroSplit(proteinGPerKg: 1.6, fatGPerKg: 0.8),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MacroSummaryCard extends StatelessWidget {
  const _MacroSummaryCard({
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
              _MacroColumn(
                label: 'Proteína',
                grams: proteinG,
                color: theme.colorScheme.error,
              ),
              _MacroColumn(
                label: 'Carbos',
                grams: carbsG,
                color: Colors.orange,
              ),
              _MacroColumn(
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

class _MacroColumn extends StatelessWidget {
  const _MacroColumn({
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

class _GKgSlider extends StatelessWidget {
  const _GKgSlider({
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
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '$label (${value.toStringAsFixed(1)} g/kg)',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
            ),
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

class _MacroCalcDisplay extends StatelessWidget {
  const _MacroCalcDisplay({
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
          Row(
            children: [
              Icon(Icons.lock_outline, size: 16, color: color),
              const SizedBox(width: 8),
              Text(
                '$label (calculado)',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
              ),
            ],
          ),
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

class _PresetChip extends StatelessWidget {
  const _PresetChip({required this.label, required this.onTap});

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
