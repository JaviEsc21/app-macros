import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/burn_entry.dart';
import '../../../core/models/day_diary.dart';
import '../../../core/models/daily_targets.dart';
import '../../../core/models/meal_entry.dart';
import '../../../core/theme/app_theme.dart';
import '../../garmin/data/garmin_personal_api_service.dart';
import '../../garmin/domain/garmin_providers.dart';
import '../data/burn_log_repository.dart';
import '../domain/burn_providers.dart';
import '../domain/diary_providers.dart';
import 'add_entry_sheet.dart';
import 'meal_type_helper.dart';
import 'widgets/add_food_button.dart';

/// Diario alimentario: lista plana de comidas del día, añadir alimento/
/// platillo, resumen vs metas y navegación por fecha. Conectado a la tabla
/// `meal_logs`.
class DiaryScreen extends ConsumerStatefulWidget {
  const DiaryScreen({super.key});

  @override
  ConsumerState<DiaryScreen> createState() => _DiaryScreenState();
}

class _DiaryScreenState extends ConsumerState<DiaryScreen> {
  /// IDs de entradas cuyo borrado está en curso (optimista). Se ocultan de la
  /// UI en el MISMO frame del `onDismissed` — obligación del `Dismissible` —
  /// y solo se limpian cuando la re-consulta del diario confirma que la fila
  /// ya no existe en el servidor. Esto evita que un `Dismissible` dismissado
  /// vuelva a aparecer un frame y lance el assert de Flutter.
  final Set<String> _pendingDeletes = {};

  /// Clave del formulario del diálogo de "Calorías gastadas".
  final GlobalKey<FormState> _burnFormKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    // Cuando el provider recarga tras un borrado (invalidate), limpia las
    // ids que ya no existen en el resultado. Si el dato aún contiene la
    // entrada, se mantiene oculta (el borrado aún no se confirmó).
    // `ref.listenManual` es la API de Riverpod v2 para ConsumerStatefulWidget
    // (ref.listen solo está disponible dentro de build).
    ref.listenManual<AsyncValue<DayDiary>>(dayDiaryProvider, (_, next) {
      next.whenData((diary) {
        if (_pendingDeletes.isEmpty) return;
        final existingIds = diary.entries.map((e) => e.id).toSet();
        final stale = _pendingDeletes
            .where((id) => !existingIds.contains(id))
            .toList();
        if (stale.isEmpty || !mounted) return;
        setState(() {
          _pendingDeletes.removeAll(stale);
        });
      });
    });
  }

  void _previousDay(DateTime selected) {
    // Normalizado a medianoche: DateTime(y, m, d-1) evita desviaciones por
    // horas (DST) que produce Duration(days: 1).
    ref.read(selectedDateProvider.notifier).state =
        DateTime(selected.year, selected.month, selected.day - 1);
  }

  void _nextDay(DateTime selected) {
    final today = DateTime.now();
    if (selected.isBefore(DateTime(today.year, today.month, today.day))) {
      ref.read(selectedDateProvider.notifier).state =
          DateTime(selected.year, selected.month, selected.day + 1);
    }
  }

  void _goToToday() {
    ref.read(selectedDateProvider.notifier).state = DateTime.now();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selectedDate = ref.watch(selectedDateProvider);
    final dayDiaryAsync = ref.watch(dayDiaryProvider);
    final targetsAsync = ref.watch(dailyTargetsProvider);
    final burnAsync = ref.watch(dailyBurnProvider);

    return Column(
      children: [
        // ─── Header + Selector de fecha ───
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Diario',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Botón "Hoy"
                  TextButton(
                    onPressed: _goToToday,
                    child: const Text('Hoy'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Navegación por fecha
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      onPressed: () => _previousDay(selectedDate),
                      icon: const Icon(Icons.chevron_left_rounded, size: 24),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _dateLabel(selectedDate),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      onPressed: _isToday(selectedDate)
                          ? null
                          : () => _nextDay(selectedDate),
                      icon: Icon(
                        Icons.chevron_right_rounded,
                        size: 24,
                        color: _isToday(selectedDate)
                            ? theme.colorScheme.onSurfaceVariant
                                .withValues(alpha: 0.3)
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // ─── Cuerpo ───
        Expanded(
          child: dayDiaryAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => _buildErrorState(theme, err),
            data: (dayDiary) => targetsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => _buildErrorState(theme, err),
              data: (targets) => _buildContent(
                context,
                theme,
                dayDiary,
                targets,
                burnAsync,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildContent(
    BuildContext context,
    ThemeData theme,
    DayDiary dayDiary,
    DailyTargets? targets,
    AsyncValue<BurnEntry?> burnAsync,
  ) {
    // Lista plana en orden cronológico: `dayDiary.entries` ya viene ordenada
    // por `logged_at` ascendente desde el repo.
    final visibleEntries = dayDiary.entries
        .where((e) => !_pendingDeletes.contains(e.id))
        .toList();
    // El botón de sincronizar solo aparece con la clave de Garmin guardada.
    final garminReady = ref.watch(garminStatusProvider).valueOrNull ?? false;

    return ListView(
      padding: const EdgeInsets.only(bottom: 80),
      children: [
        // ─── Resumen de macros + calorías gastadas ───
        DiarySummaryCard(
          dayDiary: dayDiary,
          targets: targets,
          burnedKcal: burnAsync.when(
            // Durante loading/error no conocemos las calorías gastadas: pasar
            // null evita un balance engañoso con 0 (corrección Reviewer 2).
            loading: () => null,
            error: (_, _) => null,
            // Con data resuelta, burnedKcal es no-null: 0 explícito cuando el
            // día no tiene registro (sin efecto sobre el balance).
            data: (burn) => burn?.caloriesKcal ?? 0,
          ),
          onEditBurn: burnAsync.hasValue
              ? () => _openBurnDialog(context, burnAsync.value)
              : null,
          onDeleteBurn: burnAsync.hasValue && burnAsync.value != null
              ? () => _deleteBurn(context)
              : null,
          onSyncBurn: garminReady && !_syncingBurn ? _syncGarminBurn : null,
          burnFromGarmin: burnAsync.valueOrNull?.source == 'garmin',
        ),
        const SizedBox(height: 16),

        // ─── Lista plana de comidas del día (estilo hogar) ───
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            'Comidas del día',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 8),

        if (visibleEntries.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
            child: Center(
              child: Text(
                'Sin comidas registradas',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          ...visibleEntries.map(
            (e) => Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: _MealEntryTile(
                entry: e,
                onDelete: () => _deleteEntry(e),
              ),
            ),
          ),

        const SizedBox(height: 12),

        // ─── Botón único para añadir ───
        AddFoodButton(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          onTap: () => _openAddSheet(
            context,
            inferredMealTypeFor(DateTime.now()),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Future<void> _openAddSheet(BuildContext context, MealType mealType) async {
    final date = ref.read(selectedDateProvider);
    final added = await showAddEntrySheet(
      context,
      mealType: mealType,
      date: date,
    );
    if (added == true) {
      ref.invalidate(dayDiaryProvider);
    }
  }

  /// Borra una entrada: la oculta de la UI en el mismo frame (optimista) y
  /// borra en BD. La limpieza de [_pendingDeletes] la hace el listener del
  /// provider cuando la re-consulta confirma que la fila ya no existe.
  /// Si el borrado falla, revierte y avisa.
  Future<void> _deleteEntry(MealEntry entry) async {
    setState(() => _pendingDeletes.add(entry.id));
    try {
      await ref.read(mealLogRepositoryProvider).deleteLog(entry.id);
      ref.invalidate(dayDiaryProvider);
    } catch (_) {
      if (mounted) {
        setState(() => _pendingDeletes.remove(entry.id));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo eliminar la entrada')),
        );
      }
    }
  }

  bool _syncingBurn = false;

  /// Importa de Garmin las calorías activas de los últimos 7 días.
  Future<void> _syncGarminBurn() async {
    setState(() => _syncingBurn = true);
    String message;
    try {
      final result = await ref
          .read(garminPersonalApiServiceProvider)
          .syncActiveCalories();
      ref.invalidate(dailyBurnProvider);
      message = result.failed > 0
          ? 'Garmin: ${result.imported} días importados, '
              '${result.failed} con error'
          : 'Calorías activas actualizadas desde Garmin';
    } on GarminPersonalApiException catch (e) {
      message = e.message;
    } catch (_) {
      message = 'No se pudo sincronizar con Garmin';
    }
    if (!mounted) return;
    setState(() => _syncingBurn = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  /// Abre el diálogo para añadir/editar las calorías activas del día.
  ///
  /// [burn] es `null` cuando aún no hay registro (alta) y un objeto cuando
  /// se edita (pre-carga el valor actual). Al guardar hace un upsert manual y
  /// solo invalida `dailyBurnProvider` (no el diario ni las metas).
  Future<void> _openBurnDialog(BuildContext dialogContext, BurnEntry? burn) async {
    final controller = TextEditingController(
      text: burn != null ? '${burn.caloriesKcal}' : '',
    );

    final saved = await showDialog<bool>(
      context: dialogContext,
      builder: (dialogContext) => AlertDialog(
        title: Text(burn == null ? 'Añadir gasto' : 'Editar gasto'),
        content: Form(
          key: _burnFormKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Calorías activas (kcal)',
              hintText: 'p. ej. 450',
              helperText: 'Solo actividad, sin el metabolismo basal',
            ),
            validator: _validateBurnField,
            onFieldSubmitted: (_) => _submitBurn(dialogContext, controller),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => _submitBurn(dialogContext, controller),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );

    if (saved != true || !mounted) return;

    final date = ref.read(selectedDateProvider);
    final caloriesKcal = int.parse(
      controller.text.trim().replaceAll(',', '.'),
    );
    try {
      await ref
          .read(burnLogRepositoryProvider)
          .upsertManual(caloriesKcal: caloriesKcal, date: date);
      if (!mounted) return;
      ref.invalidate(dailyBurnProvider);
    } on BurnRepoException catch (e) {
      _showBurnError(e.message);
    } catch (_) {
      _showBurnError('No se pudo guardar el gasto del día');
    }
  }

  void _submitBurn(
    BuildContext dialogContext,
    TextEditingController controller,
  ) {
    if (!(_burnFormKey.currentState?.validate() ?? false)) return;
    Navigator.of(dialogContext).pop(true);
  }

  /// Valida el campo de calorías: número entero válido (acepta coma decimal
  /// como separador de entrada) y rango 0–10000, alineado con el CHECK de la
  /// tabla `burn_logs`.
  String? _validateBurnField(String? value) {
    final text = value?.trim().replaceAll(',', '.') ?? '';
    final parsed = int.tryParse(text);
    if (parsed == null) return 'Ingresa un número válido';
    if (parsed < 0 || parsed > 10000) {
      return 'Debe estar entre 0 y 10000 kcal';
    }
    return null;
  }

  /// Elimina el registro de actividad del día con confirmación previa.
  Future<void> _deleteBurn(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quitar actividad'),
        content: const Text('¿Eliminar las calorías activas de este día?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final date = ref.read(selectedDateProvider);
    try {
      await ref.read(burnLogRepositoryProvider).deleteForDate(date);
      if (!mounted) return;
      ref.invalidate(dailyBurnProvider);
    } catch (_) {
      _showBurnError('No se pudo eliminar el gasto del día');
    }
  }

  void _showBurnError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget _buildErrorState(ThemeData theme, Object err) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 56,
              color: theme.colorScheme.error.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 12),
            Text(
              'No se pudo cargar el diario',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '$err',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _dateLabel(DateTime selectedDate) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final selected = DateTime(
        selectedDate.year, selectedDate.month, selectedDate.day);
    final diff = today.difference(selected).inDays;

    if (diff == 0) return 'Hoy';
    if (diff == 1) return 'Ayer';
    if (diff == -1) return 'Mañana';

    const days = [
      '', 'Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'
    ];
    const months = [
      '', 'Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun',
      'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'
    ];
    return '${days[selectedDate.weekday]} ${selectedDate.day} ${months[selectedDate.month]}';
  }

  bool _isToday(DateTime selectedDate) {
    final now = DateTime.now();
    return selectedDate.year == now.year &&
        selectedDate.month == now.month &&
        selectedDate.day == now.day;
  }
}

// ═══════════════════════════════════════════════════════
// Resumen: consumido vs metas
// ═══════════════════════════════════════════════════════

class DiarySummaryCard extends StatelessWidget {
  const DiarySummaryCard({
    super.key,
    required this.dayDiary,
    required this.targets,
    this.burnedKcal,
    this.onEditBurn,
    this.onDeleteBurn,
    this.onSyncBurn,
    this.burnFromGarmin = false,
  });

  final DayDiary dayDiary;
  final DailyTargets? targets;

  /// Calorías gastadas del día (kcal quemadas por actividad), para el balance.
  ///
  /// `null` = no disponibles (p.ej. provider en loading/error): la tarjeta
  /// muestra un placeholder neutral ('… kcal') sin afirmar 0. Cuando es
  /// no-null (dato resuelto; `0` si el día no tiene registro) se aplica
  /// `remaining = meta − consumidas + burnedKcal`. No altera las barras.
  final int? burnedKcal;

  /// Abre el diálogo añadir/editar del gasto. `null` oculta el icono de
  /// edición (p.ej. mientras el provider está en loading/error).
  final VoidCallback? onEditBurn;

  /// Elimina el gasto del día. `null` oculta el icono; además solo se muestra
  /// cuando hay un valor registrado ([burnedKcal] no-null).
  final VoidCallback? onDeleteBurn;

  /// Sincroniza con Garmin. `null` oculta el icono (sin clave o sincronizando).
  final VoidCallback? onSyncBurn;

  /// `true` si el gasto del día viene de Garmin (se indica en la fila).
  final bool burnFromGarmin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Sin metas → tarjeta informativa.
    if (targets == null) {
      return Card(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Text(
                dayDiary.totalCaloriesKcal.toStringAsFixed(0),
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppMacroColors.resolve(context, AppColors.calories),
                ),
              ),
              Text('kcal consumidas',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  )),
              const SizedBox(height: 8),
              Text(
                'Completa tu onboarding para ver tus metas',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              _BurnedRow(
                burnedKcal: burnedKcal,
                onEditBurn: onEditBurn,
                onDeleteBurn: onDeleteBurn,
                onSyncBurn: onSyncBurn,
                fromGarmin: burnFromGarmin,
              ),
            ],
          ),
        ),
      );
    }

    final targetCalories = targets!.targetCaloriesKcal;
    // `remaining` es null solo cuando `burnedKcal` es null (datos no
    // disponibles durante loader/error). Con dato resuelto aplica la fórmula.
    final int? remaining = burnedKcal == null
        ? null
        : targetCalories - dayDiary.totalCaloriesKcal.round() + burnedKcal!;
    // Paleta/balance: con datos desconocidos se muestra un placeholder neutral
    // ('… kcal') sin afirmar 0 kcal.
    final headlineColor = remaining == null
        ? AppMacroColors.resolve(context, AppColors.calories)
        : (remaining >= 0
            ? AppMacroColors.resolve(context, AppColors.calories)
            : AppMacroColors.resolve(context, AppColors.error));
    final balanceText = remaining == null
        ? '… kcal'
        : (remaining >= 0
            ? '$remaining kcal restantes'
            : '${-remaining} kcal de más');
    final balanceColor = remaining == null
        ? theme.colorScheme.onSurfaceVariant
        : (remaining >= 0
            ? AppMacroColors.resolve(context, AppColors.neonGreen)
            : AppMacroColors.resolve(context, AppColors.error));

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  dayDiary.totalCaloriesKcal.toStringAsFixed(0),
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: headlineColor,
                  ),
                ),
                Text(
                  ' / $targetCalories kcal',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              balanceText,
              style: theme.textTheme.bodySmall?.copyWith(
                color: balanceColor,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),

            // ─── Calorías gastadas del día (compacto) ───
            _BurnedRow(
              burnedKcal: burnedKcal,
              onEditBurn: onEditBurn,
              onDeleteBurn: onDeleteBurn,
              onSyncBurn: onSyncBurn,
              fromGarmin: burnFromGarmin,
            ),
            const SizedBox(height: 16),

            // Barras de progreso
            _MacroProgressBar(
              label: 'Calorías',
              value: dayDiary.totalCaloriesKcal,
              target: targetCalories.toDouble(),
              color: AppColors.calories,
              unit: 'kcal',
            ),
            const SizedBox(height: 8),
            _MacroProgressBar(
              label: 'Proteína',
              value: dayDiary.totalProteinG,
              target: targets!.targetProteinG,
              color: AppColors.protein,
              unit: 'g',
            ),
            const SizedBox(height: 8),
            _MacroProgressBar(
              label: 'Carbohidratos',
              value: dayDiary.totalCarbsG,
              target: targets!.targetCarbsG,
              color: AppColors.carbs,
              unit: 'g',
            ),
            const SizedBox(height: 8),
            _MacroProgressBar(
              label: 'Grasa',
              value: dayDiary.totalFatG,
              target: targets!.targetFatG,
              color: AppColors.fat,
              unit: 'g',
            ),
          ],
        ),
      ),
    );
  }
}

class _BurnedRow extends StatelessWidget {
  const _BurnedRow({
    required this.burnedKcal,
    required this.onEditBurn,
    required this.onDeleteBurn,
    this.onSyncBurn,
    this.fromGarmin = false,
  });

  /// Calorías activas; `null` muestra el placeholder '…' (loading/error).
  final int? burnedKcal;

  /// Abre el diálogo añadir/editar del gasto. `null` oculta el icono.
  final VoidCallback? onEditBurn;

  /// Elimina el gasto del día. `null` oculta el icono; solo se muestra con un
  /// valor registrado.
  final VoidCallback? onDeleteBurn;

  /// Sincroniza con Garmin. `null` oculta el icono.
  final VoidCallback? onSyncBurn;

  /// Indica que el valor viene de Garmin.
  final bool fromGarmin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'Calorías activas: ${burnedKcal ?? '…'} kcal'
          '${fromGarmin && burnedKcal != null ? ' · Garmin' : ''}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (onSyncBurn != null) ...[
          const SizedBox(width: 4),
          _BurnIconButton(
            icon: Icons.sync_rounded,
            tooltip: 'Sincronizar con Garmin',
            onPressed: onSyncBurn,
          ),
        ],
        if (onEditBurn != null) ...[
          const SizedBox(width: 4),
          _BurnIconButton(
            icon: Icons.edit_rounded,
            tooltip: 'Editar gasto',
            onPressed: onEditBurn,
          ),
        ],
        if (onDeleteBurn != null && burnedKcal != null) ...[
          const SizedBox(width: 4),
          _BurnIconButton(
            icon: Icons.delete_rounded,
            tooltip: 'Eliminar gasto',
            onPressed: onDeleteBurn,
          ),
        ],
      ],
    );
  }
}

class _BurnIconButton extends StatelessWidget {
  const _BurnIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      icon: Icon(icon, size: 16),
      iconSize: 16,
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
  }
}

class _MacroProgressBar extends StatelessWidget {
  const _MacroProgressBar({
    required this.label,
    required this.value,
    required this.target,
    required this.color,
    required this.unit,
  });

  final String label;
  final double value;
  final double target;
  final Color color;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final progress = target > 0 ? (value / target).clamp(0.0, 1.0) : 0.0;
    final over = target > 0 && value > target;
    final resolvedColor = AppMacroColors.resolve(context, color);
    final resolvedError = AppMacroColors.resolve(context, AppColors.error);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    )),
            Text(
              '${value.toStringAsFixed(0)}/${target.toStringAsFixed(0)} $unit'
              '${over ? '  ▲' : ''}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: over ? resolvedColor : null,
                  ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 8,
            backgroundColor: resolvedColor.withValues(alpha: 0.15),
            valueColor: AlwaysStoppedAnimation(
              over ? resolvedError : resolvedColor,
            ),
          ),
        ),
      ],
    );
  }
}

class _MealEntryTile extends StatelessWidget {
  const _MealEntryTile({required this.entry, required this.onDelete});

  final MealEntry entry;
  final VoidCallback onDelete;

  /// Pide confirmación antes de descartar la entrada (anti borrado accidental).
  Future<bool> _confirmDelete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar entrada'),
        content: Text(
          '¿Seguro que quieres eliminar "${entry.name.isEmpty ? 'Elemento' : entry.name}" del diario?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Dismissible(
      key: ValueKey(entry.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: AppMacroColors.resolve(context, AppColors.error)
            .withValues(alpha: 0.8),
        child: const Icon(Icons.delete_rounded, color: Colors.white),
      ),
      confirmDismiss: (_) => _confirmDelete(context),
      onDismissed: (_) => onDelete(),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            // Nombre + cantidad
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.name.isEmpty ? 'Elemento' : entry.name,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    entry.formatQuantity,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // Macros circulares
            _CircleMacro('P', entry.loggedProteinG, AppColors.protein),
            const SizedBox(width: 6),
            _CircleMacro('C', entry.loggedCarbsG, AppColors.carbs),
            const SizedBox(width: 6),
            _CircleMacro('G', entry.loggedFatG, AppColors.fat),
            const SizedBox(width: 10),
            // kcal
            SizedBox(
              width: 55,
              child: Text(
                '${entry.loggedCaloriesKcal.round()} kcal',
                textAlign: TextAlign.end,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppMacroColors.resolve(context, AppColors.calories),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CircleMacro extends StatelessWidget {
  const _CircleMacro(this.label, this.value, this.color);

  final String label;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final resolvedColor = AppMacroColors.resolve(context, color);
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: resolvedColor.withValues(alpha: 0.15),
        border: Border.all(color: resolvedColor.withValues(alpha: 0.4), width: 1.2),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 8,
                  fontWeight: FontWeight.w800,
                  color: resolvedColor,
                  height: 1)),
          Text(value.toStringAsFixed(0),
              style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: resolvedColor,
                  height: 1.1)),
        ],
      ),
    );
  }
}

