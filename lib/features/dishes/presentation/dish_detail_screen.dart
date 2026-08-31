import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/dish.dart';
import '../../../core/models/food.dart';
import '../../../core/services/dish_calculator.dart';
import '../../../core/theme/app_theme.dart';
import '../data/dish_repository.dart';
import 'widgets/dish_macro_card.dart';

/// Pantalla de detalle de un platillo con ingredientes y macros.
class DishDetailScreen extends StatefulWidget {
  const DishDetailScreen({super.key, required this.dishId});

  final String dishId;

  @override
  State<DishDetailScreen> createState() => _DishDetailScreenState();
}

class _DishDetailScreenState extends State<DishDetailScreen> {
  late final DishRepository _repo;
  Dish? _dish;
  bool _isLoading = true;
  bool _showPerServing = false;

  @override
  void initState() {
    super.initState();
    _repo = DishRepository(supabase: Supabase.instance.client);
    _loadDish();
  }

  Future<void> _loadDish() async {
    setState(() => _isLoading = true);
    final dish = await _repo.getDishById(widget.dishId);
    if (mounted) {
      setState(() {
        _dish = dish;
        _isLoading = false;
      });
    }
  }

  /// Totales (o por ración) del platillo, según el estado del toggle.
  DishMacroTotals get _dishTotals {
    final d = _dish!;
    final totals = DishMacroTotals(
      calories: d.totalCaloriesKcal,
      protein: d.totalProteinG,
      carbs: d.totalCarbsG,
      fat: d.totalFatG,
      fiber: d.totalFiberG,
      sugar: d.totalSugarG,
      sodium: d.totalSodiumMg,
    );
    return _showPerServing
        ? totals.perServing(d.servings)
        : totals;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(_dish?.name ?? 'Platillo'),
        actions: [
          if (_dish != null) ...[
            // Toggle favorito
            IconButton(
              onPressed: () async {
                await _repo.toggleFavorite(
                    _dish!.id, _dish!.isFavorite);
                _loadDish();
              },
              icon: Icon(
                _dish!.isFavorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: _dish!.isFavorite ? Colors.redAccent : null,
              ),
            ),
            // Editar
            IconButton(
              onPressed: () => context
                  .push('/dishes/edit/${_dish!.id}')
                  .then((_) => _loadDish()),
              icon: const Icon(Icons.edit_rounded),
            ),
            // Más opciones
            PopupMenuButton<String>(
              onSelected: (value) async {
                if (value == 'duplicate') {
                  try {
                    await _repo.duplicateDish(_dish!.id);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text('Platillo duplicado')),
                      );
                      context.pop();
                    }
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error: $e')),
                      );
                    }
                  }
                } else if (value == 'delete') {
                  _showDeleteDialog();
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'duplicate',
                  child: Row(
                    children: [
                      Icon(Icons.copy_rounded, size: 20),
                      SizedBox(width: 8),
                      Text('Duplicar'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'delete',
                  child: Row(
                    children: [
                      Icon(Icons.delete_rounded,
                          size: 20, color: Colors.redAccent),
                      SizedBox(width: 8),
                      Text('Eliminar',
                          style: TextStyle(color: Colors.redAccent)),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _dish == null
              ? const Center(child: Text('Platillo no encontrado'))
              : RefreshIndicator(
                  onRefresh: _loadDish,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      // ─── Info general ───
                      if (_dish!.description != null &&
                          _dish!.description!.isNotEmpty) ...[
                        Text(
                          _dish!.description!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],

                      // ─── Toggle Totales ↔ Por ración ───
                      if (_dish!.servings > 1) ...[
                        const SizedBox(height: 12),
                        SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(
                              value: false,
                              label: Text('Totales'),
                              icon: Icon(Icons.restaurant_rounded, size: 16),
                            ),
                            ButtonSegment(
                              value: true,
                              label: Text('Por ración'),
                              icon: Icon(Icons.restaurant_menu_rounded,
                                  size: 16),
                            ),
                          ],
                          selected: {_showPerServing},
                          onSelectionChanged: (selection) {
                            setState(() {
                              _showPerServing = selection.first;
                            });
                          },
                        ),
                        const SizedBox(height: 12),
                      ],

                      // ─── Macros (totales o por ración) ───
                      DishMacroCard(
                        title: _showPerServing
                            ? 'Por ración (${_dish!.servings})'
                            : 'Totales',
                        totals: _dishTotals,
                      ),

                      const SizedBox(height: 20),

                      // ─── Ingredientes ───
                      Row(
                        children: [
                          Text(
                            'Ingredientes',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${_dish!.ingredients.length}',
                            style: TextStyle(
                              color: AppColors.neonPurple,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      if (_dish!.ingredients.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'Sin ingredientes',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      else
                        ...List.generate(_dish!.ingredients.length, (i) {
                          final ing = _dish!.ingredients[i];
                          return _IngredientDetailTile(
                            ingredient: ing,
                            onRemove: () async {
                              await _repo.removeIngredient(ing.id);
                              _loadDish();
                            },
                            onEditGrams: (newGrams) async {
                              await _repo.updateIngredientQuantity(
                                  ing.id, newGrams);
                              _loadDish();
                            },
                          );
                        }),
                    ],
                  ),
                ),
    );
  }

  void _showDeleteDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar platillo'),
        content:
            Text('¿Eliminar "${_dish!.name}" y todos sus ingredientes?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () async {
              await _repo.deleteDish(_dish!.id);
              if (mounted) {
                Navigator.pop(ctx);
                context.pop();
              }
            },
            style: FilledButton.styleFrom(
              backgroundColor: Colors.redAccent,
            ),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
  }
}

// ─── Widgets internos ───

class _IngredientDetailTile extends StatelessWidget {
  const _IngredientDetailTile({
    required this.ingredient,
    required this.onRemove,
    required this.onEditGrams,
  });

  final DishIngredient ingredient;
  final VoidCallback onRemove;
  final ValueChanged<double> onEditGrams;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final food = ingredient.food;
    final cat = food != null ? categoryFromDb(food.category) : null;

    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            // Icono
            if (cat != null)
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: cat.color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(cat.icon, color: cat.color, size: 18),
              )
            else
              const SizedBox(width: 32),
            const SizedBox(width: 10),

            // Nombre
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    food?.name ?? 'Alimento',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${ingredient.quantityG.toStringAsFixed(0)}g  ·  ${ingredient.calcCaloriesKcal.round()} kcal',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),

            // Mini macros
            SizedBox(
              width: 72,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.center,
                      child:
                          _Micro('P', ingredient.calcProteinG, AppColors.protein),
                    ),
                  ),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.center,
                      child:
                          _Micro('C', ingredient.calcCarbsG, AppColors.carbs),
                    ),
                  ),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.center,
                      child: _Micro('G', ingredient.calcFatG, AppColors.fat),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Micro extends StatelessWidget {
  const _Micro(this.label, this.value, this.color);

  final String label;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label,
            style: TextStyle(
                fontSize: 7,
                fontWeight: FontWeight.w800,
                color: color,
                height: 1)),
        Text(value.toStringAsFixed(1),
            style: TextStyle(
                fontSize: 8,
                fontWeight: FontWeight.w600,
                color: color,
                height: 1.2)),
      ],
    );
  }
}
