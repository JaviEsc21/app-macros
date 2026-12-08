import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/user_profile.dart';
import '../../../core/services/mifflin_st_jeor.dart';
import '../../diary/domain/diary_providers.dart';
import '../domain/profile_providers.dart';
import '../domain/settings_edit_state.dart';
import 'widgets/shared_form_widgets.dart';
import 'widgets/shared_macro_widgets.dart';

/// StateNotifierProvider local (autoDispose) de la edición de objetivos. Se
/// arranca con valores por defecto y se puebla cuando cargan los datos; al
/// salir de la pantalla se descarta (evita stale de sesiones anteriores).
final targetsEditProvider =
    StateNotifierProvider.autoDispose<TargetsEditNotifier, TargetsEditState>((
      ref,
    ) {
      final notifier = TargetsEditNotifier(
        const TargetsEditState(
          weightKg: 70.0,
          heightCm: 170.0,
          activityLevel: ActivityLevel.moderate,
          goal: Goal.recomp,
          macroSplit: MacroSplit.defaultSplit(),
        ),
      );
      // Si el perfil ya estaba en memoria (lo normal: el dashboard lo cargó),
      // `ref.listen` de la pantalla no se dispara porque el valor no cambia;
      // hay que sembrar el estado aquí o el formulario muestra los defaults.
      final data = ref.read(targetsEditDataProvider).valueOrNull;
      if (data != null) _loadTargets(notifier, data.profile, data.weightKg);
      return notifier;
    });

void _loadTargets(
  TargetsEditNotifier notifier,
  UserProfile profile,
  double? weightKg,
) {
  notifier.load(
    weightKg: weightKg ?? 70.0,
    heightCm: profile.heightCm,
    activityLevel: profile.activityLevel,
    goal: profile.goal,
    macroSplit: profile.macroSplit,
    targetWeightKg: profile.targetWeightKg,
    bodyFatPct: profile.bodyFatPct,
    calorieAdjustmentPct: profile.calorieAdjustmentPct,
  );
}

class TargetsEditScreen extends ConsumerWidget {
  const TargetsEditScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dataAsync = ref.watch(targetsEditDataProvider);

    // Mantener vivo el provider local mientras la pantalla esté montada: con
    // autoDispose, el `ref.read` del listener se descartaría si nadie lo
    // observa y el estado cargado se perdería antes de montar el formulario.
    ref.watch(targetsEditProvider);

    // Repoblar cuando los datos terminan de cargar (o recargan por alguna
    // invalidación externa), mientras el usuario NO esté editando (dirty).
    ref.listen(targetsEditDataProvider, (prev, next) {
      final data = next.valueOrNull;
      if (data == null) return;
      if (ref.read(targetsEditProvider).dirty) return;
      _loadTargets(
        ref.read(targetsEditProvider.notifier),
        data.profile,
        data.weightKg,
      );
    });

    return Scaffold(
      appBar: AppBar(title: const Text('Objetivos')),
      body: dataAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) =>
            const Center(child: Text('No se pudo cargar los objetivos')),
        data: (data) {
          // `originalWeightKg` = peso del perfil (null si no hay ninguno).
          return _TargetsForm(
            key: ValueKey(data.profile.id),
            profile: data.profile,
            originalWeightKg: data.weightKg,
          );
        },
      ),
    );
  }
}

class _TargetsForm extends ConsumerWidget {
  const _TargetsForm({
    super.key,
    required this.profile,
    required this.originalWeightKg,
  });

  final UserProfile profile;

  /// Peso del perfil (`null` si aún no se guardó ninguno). Se usa para no
  /// persistir el default 70.0 si el usuario no tocó el campo.
  final double? originalWeightKg;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(targetsEditProvider.notifier);
    final state = ref.watch(targetsEditProvider);
    final theme = Theme.of(context);

    // Recalcular en vivo (patrón del paso 3 del onboarding).
    final breakdown = MifflinStJeor.calculateBreakdown(
      sex: profile.sex,
      weightKg: state.weightKg,
      heightCm: state.heightCm,
      age: profile.age,
      activityLevel: state.activityLevel,
      goal: state.goal,
      bodyFatPct: state.bodyFatPct,
      adjustmentPct: state.effectiveAdjustmentPct,
    );
    final targets = MifflinStJeor.calculateAll(
      sex: profile.sex,
      weightKg: state.weightKg,
      heightCm: state.heightCm,
      age: profile.age,
      activityLevel: state.activityLevel,
      goal: state.goal,
      split: state.macroSplit,
      bodyFatPct: state.bodyFatPct,
      adjustmentPct: state.effectiveAdjustmentPct,
    );

    final proteinG = targets.targetProteinG;
    final fatG = targets.targetFatG;
    final leanMass = breakdown.leanMassKg;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ─── Peso actual ───
          if (originalWeightKg == null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Sin peso guardado: consúltalo en Garmin Connect',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          NumberField(
            label: 'Peso actual',
            unit: 'kg',
            value: state.weightKg,
            min: 20,
            max: 300,
            decimals: 1,
            onChanged: notifier.setWeight,
          ),
          const SizedBox(height: 24),
          NumberField(
            label: 'Peso objetivo',
            unit: 'kg',
            value: state.targetWeightKg,
            min: 20,
            max: 300,
            decimals: 1,
            onChanged: notifier.setTargetWeight,
          ),
          const SizedBox(height: 24),
          NumberField(
            label: 'Altura',
            unit: 'cm',
            value: state.heightCm,
            min: 50,
            max: 250,
            decimals: 1,
            onChanged: notifier.setHeight,
          ),
          const SizedBox(height: 24),
          NumberField(
            label: 'Grasa corporal (opcional)',
            unit: '%',
            value: state.bodyFatPct,
            min: 3,
            max: 70,
            decimals: 1,
            onChanged: notifier.setBodyFatPct,
            onCleared: () => notifier.setBodyFatPct(null),
            hint: 'Con tu % de grasa se usa Katch-McArdle y los g/kg se '
                'calculan sobre tu masa magra.',
          ),
          const SizedBox(height: 32),
          ActivityGoalSelector(
            activityLevel: state.activityLevel,
            goal: state.goal,
            onActivityLevelChanged: notifier.setActivityLevel,
            onGoalChanged: notifier.setGoal,
          ),
          const SizedBox(height: 24),
          _AdjustmentSelector(
            goal: state.goal,
            selectedPct: state.effectiveAdjustmentPct,
            onChanged: notifier.setCalorieAdjustmentPct,
          ),
          const SizedBox(height: 16),
          _EnergyBreakdownCard(breakdown: breakdown),
          const SizedBox(height: 32),

          // ─── Macros por kilo ───
          MacroSummaryCard(
            proteinG: proteinG,
            carbsG: targets.targetCarbsG,
            fatG: fatG,
            targetKcal: targets.targetCaloriesKcal,
          ),
          const SizedBox(height: 24),
          Text(
            leanMass != null
                ? 'g/kg sobre masa magra (${leanMass.toStringAsFixed(1)} kg)'
                : 'g/kg sobre peso total',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          GKgSlider(
            label: 'Proteína',
            value: state.macroSplit.proteinGPerKg,
            grams: proteinG,
            color: theme.colorScheme.error,
            min: 1.0,
            max: 3.0,
            onChanged: notifier.setProteinGPerKg,
          ),
          const SizedBox(height: 16),
          GKgSlider(
            label: 'Grasa',
            value: state.macroSplit.fatGPerKg,
            grams: fatG,
            color: theme.colorScheme.tertiary,
            min: 0.5,
            max: 1.5,
            onChanged: notifier.setFatGPerKg,
          ),
          const SizedBox(height: 16),
          MacroCalcDisplay(
            label: 'Carbohidratos',
            grams: targets.targetCarbsG,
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
              PresetChip(
                label: 'Alto P (2.2/0.8)',
                onTap: () => notifier.setMacros(
                  const MacroSplit(proteinGPerKg: 2.2, fatGPerKg: 0.8),
                ),
              ),
              PresetChip(
                label: 'Equilibrado (2.0/1.0)',
                onTap: () => notifier.setMacros(
                  const MacroSplit(proteinGPerKg: 2.0, fatGPerKg: 1.0),
                ),
              ),
              PresetChip(
                label: 'Bajo carb (1.8/1.2)',
                onTap: () => notifier.setMacros(
                  const MacroSplit(proteinGPerKg: 1.8, fatGPerKg: 1.2),
                ),
              ),
              PresetChip(
                label: 'Alto carb (1.6/0.8)',
                onTap: () => notifier.setMacros(
                  const MacroSplit(proteinGPerKg: 1.6, fatGPerKg: 0.8),
                ),
              ),
            ],
          ),
          const SizedBox(height: 40),

          _SaveTargetsButton(
            profile: profile,
            originalWeightKg: originalWeightKg,
          ),
        ],
      ),
    );
  }
}

class _SaveTargetsButton extends ConsumerStatefulWidget {
  const _SaveTargetsButton({
    required this.profile,
    required this.originalWeightKg,
  });

  final UserProfile profile;
  final double? originalWeightKg;

  @override
  ConsumerState<_SaveTargetsButton> createState() => _SaveTargetsButtonState();
}

class _SaveTargetsButtonState extends ConsumerState<_SaveTargetsButton> {
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(targetsEditProvider);
    final canSave = state.canSave && !_saving;

    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: canSave ? () => _save(state) : null,
        child: _saving
            ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Text('Guardar'),
      ),
    );
  }

  Future<void> _save(TargetsEditState state) async {
    setState(() => _saving = true);
    try {
      // 1. El peso se guarda en el perfil salvo que sea el default 70.0 sin
      // editar (perfil sin peso y campo intacto).
      final persistWeight =
          state.weightEdited || widget.originalWeightKg != null;

      // 2. Recalcular (Katch-McArdle si hay % de grasa, si no Mifflin).
      final targets = MifflinStJeor.calculateAll(
        sex: widget.profile.sex,
        weightKg: state.weightKg,
        heightCm: state.heightCm,
        age: widget.profile.age,
        activityLevel: state.activityLevel,
        goal: state.goal,
        split: state.macroSplit,
        bodyFatPct: state.bodyFatPct,
        adjustmentPct: state.effectiveAdjustmentPct,
      );

      // 3. Actualizar perfil.
      await ref
          .read(profileRepositoryProvider)
          .update(
            weightKg: persistWeight ? state.weightKg : null,
            heightCm: state.heightCm,
            activityLevel: state.activityLevel,
            goal: state.goal,
            targetWeightKg: state.targetWeightKg,
            bodyFatPct: state.bodyFatPct,
            clearBodyFatPct: state.bodyFatPct == null,
            calorieAdjustmentPct: state.effectiveAdjustmentPct,
            macroSplit: state.macroSplit,
          );

      // 4. Actualizar metas diarias.
      await ref.read(mealLogRepositoryProvider).updateDailyTargets(targets);

      // 5. Invalidar providers.
      ref.invalidate(userProfileProvider);
      ref.invalidate(dailyTargetsProvider);

      // 6. Feedback y cierre.
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Objetivos actualizados')));
      context.pop();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('No se pudo guardar')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

String _formatPct(int pct) =>
    pct == 0 ? '0 %' : '${pct > 0 ? '+' : '−'}${pct.abs()} %';

/// Chips del ajuste calórico (% del mantenimiento) para el objetivo actual.
class _AdjustmentSelector extends StatelessWidget {
  const _AdjustmentSelector({
    required this.goal,
    required this.selectedPct,
    required this.onChanged,
  });

  final Goal goal;
  final int selectedPct;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final options = {...goal.adjustmentOptions, selectedPct}.toList()
      ..sort((a, b) => a.abs().compareTo(b.abs()));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          goal == Goal.cleanBulk ? 'Superávit calórico' : 'Déficit calórico',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final pct in options)
              ChoiceChip(
                label: Text(pct == 0 ? 'Mantenimiento' : _formatPct(pct)),
                selected: pct == selectedPct,
                onSelected: (_) => onChanged(pct),
              ),
          ],
        ),
      ],
    );
  }
}

/// Desglose BMR → mantenimiento → objetivo, con aviso si la meta queda por
/// debajo del metabolismo basal.
class _EnergyBreakdownCard extends StatelessWidget {
  const _EnergyBreakdownCard({required this.breakdown});

  final EnergyBreakdown breakdown;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final b = breakdown;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final belowBmr = b.targetKcal < b.bmr.round();

    Widget row(String label, String value, {bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: bold ? theme.textTheme.bodyMedium : muted,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                value,
                style: bold
                    ? theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w700)
                    : muted,
              ),
            ],
          ),
        );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            row('Metabolismo basal (${b.formula.label})',
                '${b.bmr.round()} kcal'),
            row('Mantenimiento', '${b.maintenanceKcal} kcal'),
            row('Ajuste', _formatPct(b.adjustmentPct)),
            const Divider(),
            row('Meta diaria', '${b.targetKcal} kcal', bold: true),
            if (belowBmr) ...[
              const SizedBox(height: 8),
              Text(
                'La meta queda por debajo de tu metabolismo basal. '
                'Considera un déficit más suave.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
