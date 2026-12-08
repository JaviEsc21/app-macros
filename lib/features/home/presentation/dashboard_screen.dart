import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'dart:math' as math;

import '../../../core/models/daily_targets.dart';
import '../../../core/models/day_diary.dart';
import '../../../core/theme/app_theme.dart';
import '../../diary/domain/burn_providers.dart';
import '../../diary/domain/diary_providers.dart';
import '../../diary/presentation/meal_type_helper.dart';
import '../../diary/presentation/widgets/add_food_button.dart';
import '../../diary/presentation/add_entry_sheet.dart';
import '../../settings/domain/profile_providers.dart';

/// Pantalla de inicio (dashboard): resumen del día (anillo de calorías y
/// macros) y acciones rápidas, conectada a datos reales de Supabase a través
/// de los providers del diario. Sin onboarding (sin metas) muestra una
/// tarjeta informativa.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  Future<void> _openAddSheet(BuildContext context, WidgetRef ref) async {
    final added = await showAddEntrySheet(
      context,
      mealType: inferredMealTypeFor(DateTime.now()),
      date: ref.read(selectedDateProvider),
    );
    if (added == true) {
      ref.invalidate(dayDiaryProvider);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    // Fecha seleccionada en el diario (compartida): el dashboard muestra los
    // datos de ese día, no los de hoy necesariamente.
    final selectedDate = ref.watch(selectedDateProvider);
    final dayDiaryAsync = ref.watch(dayDiaryProvider);
    final targetsAsync = ref.watch(dailyTargetsProvider);
    final burnAsync = ref.watch(dailyBurnProvider);
    final burnedKcal = burnAsync.when(
      loading: () => null,
      error: (_, _) => null,
      data: (burn) => burn?.caloriesKcal ?? 0,
    );

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ─── Header ───
              // La línea de fecha usa `selectedDate` (compartida con el
              // diario); solo el saludo temporal usa `DateTime.now()`.
              _GreetingHeader(
                userName: _firstName(
                  ref.watch(userProfileProvider).valueOrNull?.fullName,
                ),
                date: selectedDate,
              ),
              const SizedBox(height: 24),

              // ─── Resumen del día (depende de datos del diario) ───
              _buildSummary(context, theme, dayDiaryAsync, targetsAsync,
                  burnedKcal),
              const SizedBox(height: 28),

              // ─── Acciones rápidas ───
              Text(
                'Acciones rápidas',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _QuickAction(
                      icon: Icons.add_rounded,
                      label: 'Agregar\nalimento',
                      color: AppColors.calories,
                      onTap: () => _openAddSheet(context, ref),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _QuickAction(
                      icon: Icons.camera_alt_rounded,
                      label: 'Escanear\netiqueta',
                      color: AppColors.neonGreen,
                      onTap: () => context.push('/scanner?mode=ocr'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _QuickAction(
                      icon: Icons.qr_code_scanner_rounded,
                      label: 'Código\nde barras',
                      color: AppColors.neonPurple,
                      onTap: () => context.push('/scanner?mode=barcode'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // ─── Comidas de hoy ───
              Text(
                'Comidas de hoy',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              _buildFoodLog(theme, dayDiaryAsync),
              const SizedBox(height: 12),
              AddFoodButton(
                onTap: () => _openAddSheet(context, ref),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummary(
    BuildContext context,
    ThemeData theme,
    AsyncValue<DayDiary> dayDiaryAsync,
    AsyncValue<DailyTargets?> targetsAsync,
    int? burnedKcal,
  ) {
    return dayDiaryAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => _buildNoData(context, theme),
      data: (dayDiary) => targetsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => _buildNoData(context, theme),
        data: (targets) => targets == null
            ? _buildNoTargets(context, theme, dayDiary)
            : _buildRingAndMacros(theme, dayDiary, targets, burnedKcal),
      ),
    );
  }

  Widget _buildNoData(BuildContext context, ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(
          'No se pudo cargar el dashboard',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _buildNoTargets(
      BuildContext context, ThemeData theme, DayDiary dayDiary) {
    return Center(
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                dayDiary.totalCaloriesKcal.toStringAsFixed(0),
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppMacroColors.resolve(context, AppColors.calories),
                ),
              ),
              const SizedBox(height: 4),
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRingAndMacros(
    ThemeData theme,
    DayDiary dayDiary,
    DailyTargets targets,
    int? burnedKcal,
  ) {
    return Column(
      children: [
        Center(
          child: _CalorieRing(
            consumed: dayDiary.totalCaloriesKcal.round(),
            target: targets.targetCaloriesKcal,
            burnedKcal: burnedKcal,
          ),
        ),
        const SizedBox(height: 28),
        _MacroBar(
          label: 'Proteína',
          consumed: dayDiary.totalProteinG,
          target: targets.targetProteinG,
          color: AppColors.protein,
          unit: 'g',
        ),
        const SizedBox(height: 12),
        _MacroBar(
          label: 'Carbohidratos',
          consumed: dayDiary.totalCarbsG,
          target: targets.targetCarbsG,
          color: AppColors.carbs,
          unit: 'g',
        ),
        const SizedBox(height: 12),
        _MacroBar(
          label: 'Grasa',
          consumed: dayDiary.totalFatG,
          target: targets.targetFatG,
          color: AppColors.fat,
          unit: 'g',
        ),
      ],
    );
  }

  Widget _buildFoodLog(
    ThemeData theme,
    AsyncValue<DayDiary> dayDiaryAsync,
  ) {
    return dayDiaryAsync.when(
      // loading/error: el resumen (_buildSummary) ya informa del estado, así
      // que aquí no se repite spinner ni mensaje (evita el doble spinner).
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (dayDiary) {
        final entries = dayDiary.entries;
        if (entries.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Center(
              child: Text(
                'Sin comidas registradas',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          );
        }
        return Column(
          children: entries.map((e) {
            return _FoodLogItem(
              name: e.name,
              calories: e.loggedCaloriesKcal.round(),
              protein: e.loggedProteinG,
              carbs: e.loggedCarbsG,
              fat: e.loggedFatG,
            );
          }).toList(),
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════
// Greeting Header
// ═══════════════════════════════════════════════════════

/// Primer nombre de `full_name` ("Ana López" → "Ana").
String _firstName(String? fullName) {
  final trimmed = fullName?.trim() ?? '';
  if (trimmed.isEmpty) return '';
  return trimmed.split(RegExp(r'\s+')).first;
}

class _GreetingHeader extends StatelessWidget {
  const _GreetingHeader({required this.userName, required this.date});

  /// Nombre de pila; vacío si el perfil no tiene nombre (o aún carga).
  final String userName;

  /// Fecha seleccionada en el diario. El dashboard muestra los datos de este
  /// día (compartida con la pantalla Diario); solo el saludo (Buenos días/
  /// tardes/noches) se calcula con `DateTime.now()`.
  final DateTime date;

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Buenos días';
    if (hour < 18) return 'Buenas tardes';
    return 'Buenas noches';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final months = [
      '', 'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
      'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'
    ];
    final days = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              userName.isEmpty ? '$_greeting 👋' : '$_greeting, $userName 👋',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${days[date.weekday - 1]} ${date.day} de ${months[date.month]}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        CircleAvatar(
          radius: 24,
          backgroundColor: theme.colorScheme.primaryContainer,
          child: Icon(
            Icons.person_rounded,
            color: theme.colorScheme.onPrimaryContainer,
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════
// Calorie Ring (anillo grande central)
// ═══════════════════════════════════════════════════════

class _CalorieRing extends StatelessWidget {
  const _CalorieRing({
    required this.consumed,
    required this.target,
    this.burnedKcal,
  });

  final int consumed;
  final int target;

  /// Calorías gastadas (kcal quemadas por actividad) para el balance.
  /// `null` = no disponibles (provider en loading/error): se muestra un
  /// placeholder neutral ('… kcal') sin afirmar 0. Cuando es no-null
  /// (`0` si el día no tiene registro) se aplica
  /// `remaining = meta − consumidas + burnedKcal`.
  final int? burnedKcal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // El anillo de progreso representa solo consumed/target (igual que la
    // barra de calorías del diario); el balance (gasto incluido) es texto
    // aparte y no debe confundirse con el avance visual del anillo.
    final progress = target > 0 ? (consumed / target).clamp(0.0, 1.0) : 0.0;
    final int? remaining = burnedKcal == null
        ? null
        : target - consumed + burnedKcal!;
    final paletteColor = remaining == null
        ? AppMacroColors.resolve(context, AppColors.calories)
        : (remaining >= 0
            ? AppMacroColors.resolve(context, AppColors.calories)
            : AppMacroColors.resolve(context, AppColors.error));
    // Copy y color del balance alineados con el diario: "X kcal restantes"
    // en verde neón cuando queda margen, "X kcal de más" en rojo al superar
    // la meta, y placeholder "… kcal" mientras las calorías gastadas no se
    // conocen (loading/error) para no afirmar un balance engañoso.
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

    return SizedBox(
      width: 200,
      height: 200,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Anillo de fondo
          SizedBox(
            width: 200,
            height: 200,
            child: CustomPaint(
              painter: _RingPainter(
                progress: 1.0,
                color: theme.colorScheme.surfaceContainerHighest,
                strokeWidth: 14,
              ),
            ),
          ),
          // Anillo de progreso
          SizedBox(
            width: 200,
            height: 200,
            child: CustomPaint(
              painter: _RingPainter(
                progress: progress,
                color: paletteColor,
                strokeWidth: 14,
              ),
            ),
          ),
          // Texto central
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$consumed',
                style: theme.textTheme.headlineLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: paletteColor,
                ),
              ),
              Text(
                'de $target kcal',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                balanceText,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: balanceColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.color,
    required this.strokeWidth,
  });

  final double progress;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      rect,
      -math.pi / 2, // Empezar desde arriba
      2 * math.pi * progress,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.color != color;
  }
}

// ═══════════════════════════════════════════════════════
// Macro Bar (barra horizontal de progreso)
// ═══════════════════════════════════════════════════════

class _MacroBar extends StatelessWidget {
  const _MacroBar({
    required this.label,
    required this.consumed,
    required this.target,
    required this.color,
    required this.unit,
  });

  final String label;
  final double consumed;
  final double target;
  final Color color;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Resolver acentos según brightness: en claro se usan los oscurecidos.
    final resolvedColor = AppMacroColors.resolve(context, color);
    final progress = target > 0 ? (consumed / target).clamp(0.0, 1.0) : 0.0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${consumed.toStringAsFixed(0)} / ${target.toStringAsFixed(0)} $unit',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 10,
                backgroundColor: resolvedColor.withValues(alpha: 0.15),
                valueColor: AlwaysStoppedAnimation<Color>(resolvedColor),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════
// Quick Action Card
// ═══════════════════════════════════════════════════════

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final resolvedColor = AppMacroColors.resolve(context, color);
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: resolvedColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: resolvedColor, size: 28),
              ),
              const SizedBox(height: 10),
              Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w500,
                      height: 1.3,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════
// Food Log Item (alimento individual con macros)
// ═══════════════════════════════════════════════════════

class _FoodLogItem extends StatelessWidget {
  const _FoodLogItem({
    required this.name,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
  });

  final String name;
  final int calories;
  final double protein;
  final double carbs;
  final double fat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            // ─── Nombre: Expanded + ellipsis (sin ancho fijo, no desborda) ───
            Expanded(
              child: Text(
                name,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            // ─── Macros circulares (chips encadenados, como el diario) ───
            _MacroChip(
              label: 'P',
              value: protein,
              color: AppColors.protein,
            ),
            const SizedBox(width: 6),
            _MacroChip(
              label: 'C',
              value: carbs,
              color: AppColors.carbs,
            ),
            const SizedBox(width: 6),
            _MacroChip(
              label: 'G',
              value: fat,
              color: AppColors.fat,
            ),
            const SizedBox(width: 10),
            // ─── Calorías (ancho fijo pequeño, alineado al final) ───
            SizedBox(
              width: 55,
              child: Text(
                '$calories kcal',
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

class _MacroChip extends StatelessWidget {
  const _MacroChip({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final resolvedColor = AppMacroColors.resolve(context, color);
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: resolvedColor.withValues(alpha: 0.15),
        border: Border.all(color: resolvedColor.withValues(alpha: 0.4), width: 1.5),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w800,
              color: resolvedColor,
              height: 1,
            ),
          ),
          Text(
            value.toStringAsFixed(0),
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: resolvedColor,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

