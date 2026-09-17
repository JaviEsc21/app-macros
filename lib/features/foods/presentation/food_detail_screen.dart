import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/food.dart';
import '../../../core/models/meal_entry.dart';
import '../../../core/theme/app_theme.dart';
import '../../diary/domain/diary_providers.dart';
import '../../diary/presentation/add_entry_sheet.dart';
import '../../dishes/data/dish_repository.dart';
import '../../scanner/data/food_repository.dart';

class FoodDetailScreen extends ConsumerStatefulWidget {
  const FoodDetailScreen({super.key, required this.food});

  final Food food;

  @override
  ConsumerState<FoodDetailScreen> createState() => _FoodDetailScreenState();
}

class _FoodDetailScreenState extends ConsumerState<FoodDetailScreen> {
  late final FoodRepository _foodRepo;
  late final DishRepository _dishRepo;
  late Food _food;
  bool _isDeleting = false;

  bool get _canDelete => _food.source == FoodSource.user;
  bool get _canEdit => _food.source == FoodSource.user;

  @override
  void initState() {
    super.initState();
    _food = widget.food;
    _foodRepo = FoodRepository(supabase: Supabase.instance.client);
    _dishRepo = DishRepository(supabase: Supabase.instance.client);
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar alimento'),
        content: Text(
          '¿Eliminar "${_food.name}"? Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    await _deleteFood();
  }

  Future<void> _deleteFood() async {
    setState(() => _isDeleting = true);
    try {
      await _foodRepo.deleteFood(_food.id);
      if (mounted) {
        // Refrescar el listado y volver
        context.pop();
      }
    } on FoodInUseException catch (_) {
      if (mounted) {
        await _showInUseDialog();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error al eliminar: $e')));
      }
    } finally {
      if (mounted) setState(() => _isDeleting = false);
    }
  }

  Future<void> _showInUseDialog() async {
    var count = 0;
    try {
      count = (await _dishRepo.getDishesUsingFood(_food.id)).length;
    } catch (_) {
      count = 0;
    }

    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Alimento en uso'),
        content: Text(
          count > 0
              ? 'Este alimento está en $count platillos. Debes quitarlo de ellos '
                    'antes de borrarlo.'
              : 'Este alimento está en uso por uno o más platillos. Debes '
                    'quitarlo de ellos antes de borrarlo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              context.push('/dishes');
            },
            child: const Text('Ver platillos'),
          ),
        ],
      ),
    );
  }

  /// Abre la hoja de añadir al diario con este alimento preseleccionado.
  /// Usa la fecha seleccionada en el diario (no la de hoy) para que cuadre
  /// con el día visible; la abre incluso aunque el diario no esté montado
  /// (por eso usamos el estado del provider, no del widget del diario).
  /// Comida por defecto 'snack'; el usuario puede cambiar cantidad/confirmar.
  Future<void> _addToDiary() async {
    final selectedDate = ref.read(selectedDateProvider);
    await showAddEntrySheet(
      context,
      mealType: MealType.snack,
      date: selectedDate,
      initialFood: _food,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final food = _food;

    return Scaffold(
      appBar: AppBar(
        title: Text(food.name),
        actions: [
          if (_canDelete)
            IconButton(
              onPressed: _isDeleting ? null : _confirmDelete,
              icon: _isDeleting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.delete_rounded),
              tooltip: 'Eliminar alimento',
            ),
          if (_canEdit)
            IconButton(
              onPressed: () async {
                final updated = await context.push<Food>(
                  '/foods/detail/edit',
                  extra: _food,
                );
                if (updated != null && mounted) {
                  setState(() => _food = updated);
                }
              },
              icon: const Icon(Icons.edit_rounded),
              tooltip: 'Editar alimento',
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ─── Header info ───
            if (food.brand != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  food.brand!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            Text(
              '${food.servingSizeG.round()} g por porción',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppMacroColors.resolve(
                  context,
                  AppColors.neonCyan,
                ).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Fuente: ${food.source.label}',
                style: TextStyle(
                  fontSize: 12,
                  color: AppMacroColors.resolve(context, AppColors.neonCyan),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(height: 24),

            // ─── Calorías grandes ───
            Center(
              child: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppMacroColors.resolve(
                    context,
                    AppColors.calories,
                  ).withValues(alpha: 0.1),
                  border: Border.all(
                    color: AppMacroColors.resolve(
                      context,
                      AppColors.calories,
                    ).withValues(alpha: 0.3),
                    width: 2,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '${food.caloriesKcal.round()}',
                      style: theme.textTheme.headlineLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppMacroColors.resolve(
                          context,
                          AppColors.calories,
                        ),
                      ),
                    ),
                    Text(
                      'kcal',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppMacroColors.resolve(
                          context,
                          AppColors.calories,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 32),

            // ─── Macros grandes ───
            Text(
              'Macronutrientes',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _BigMacroCard(
                    label: 'Proteína',
                    value: food.proteinG,
                    unit: 'g',
                    color: AppColors.protein,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _BigMacroCard(
                    label: 'Carbohidratos',
                    value: food.carbsG,
                    unit: 'g',
                    color: AppColors.carbs,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _BigMacroCard(
                    label: 'Grasa',
                    value: food.fatG,
                    unit: 'g',
                    color: AppColors.fat,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // ─── Otros nutrientes ───
            Text(
              'Otros nutrientes',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            _NutrientRow(label: 'Fibra', value: food.fiberG, unit: 'g'),
            _NutrientRow(label: 'Azúcares', value: food.sugarG, unit: 'g'),
            _NutrientRow(label: 'Sodio', value: food.sodiumMg, unit: 'mg'),

            const SizedBox(height: 32),

            // ─── Botón agregar ───
            FilledButton.icon(
              onPressed: () => _addToDiary(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Agregar al diario'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 52),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BigMacroCard extends StatelessWidget {
  const _BigMacroCard({
    required this.label,
    required this.value,
    required this.unit,
    required this.color,
  });

  final String label;
  final double value;
  final String unit;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final resolvedColor = AppMacroColors.resolve(context, color);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      decoration: BoxDecoration(
        color: resolvedColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: resolvedColor.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Column(
        children: [
          Text(
            value.toStringAsFixed(1),
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: resolvedColor,
            ),
          ),
          Text(unit, style: TextStyle(fontSize: 12, color: resolvedColor)),
          const SizedBox(height: 4),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _NutrientRow extends StatelessWidget {
  const _NutrientRow({
    required this.label,
    required this.value,
    required this.unit,
  });

  final String label;
  final double value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: theme.textTheme.bodyMedium),
          Text(
            '${value.toStringAsFixed(1)} $unit',
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
