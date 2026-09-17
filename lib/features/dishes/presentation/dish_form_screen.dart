import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/food.dart';
import '../../../core/services/dish_calculator.dart';
import '../../../core/theme/app_theme.dart';
import '../../scanner/data/food_search_service.dart';
import '../data/dish_repository.dart';

/// Pantalla para crear un platillo buscando alimentos y poniendo gramos.
class DishFormScreen extends StatefulWidget {
  const DishFormScreen({super.key, this.editDishId});

  /// Si se pasa un ID, se está editando un platillo existente.
  final String? editDishId;

  @override
  State<DishFormScreen> createState() => _DishFormScreenState();
}

class _DishFormScreenState extends State<DishFormScreen> {
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _servingsController = TextEditingController(text: '1');
  final _searchController = TextEditingController();

  late final DishRepository _repo;
  late final FoodSearchService _searchService;

  bool _isLoading = false;
  bool _isSaving = false;

  /// Alimentos seleccionados (food + gramos).
  final List<_IngredientItem> _ingredients = [];

  /// Resultados de búsqueda.
  List<Food> _searchResults = [];

  bool get _isEditing => widget.editDishId != null;

  @override
  void initState() {
    super.initState();
    _repo = DishRepository(supabase: Supabase.instance.client);
    _searchService = FoodSearchService(supabase: Supabase.instance.client);

    if (_isEditing) {
      _loadExistingDish();
    } else {
      _loadInitialFoods();
    }
  }

  Future<void> _loadExistingDish() async {
    setState(() => _isLoading = true);
    final dish = await _repo.getDishById(widget.editDishId!);
    if (dish == null || !mounted) return;

    _nameController.text = dish.name;
    _descriptionController.text = dish.description ?? '';
    _servingsController.text = '${dish.servings}';

    for (final ing in dish.ingredients) {
      if (ing.food != null) {
        _ingredients.add(
          _IngredientItem(
            food: ing.food!,
            grams: ing.quantityG,
            ingredientId: ing.id,
          ),
        );
      }
    }

    setState(() => _isLoading = false);
  }

  Future<void> _loadInitialFoods() async {
    final foods = await _searchService.search('');
    if (mounted) {
      setState(() => _searchResults = foods);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _servingsController.dispose();
    _searchController.dispose();
    _searchService.dispose();
    super.dispose();
  }

  // ─── Búsqueda ───

  Future<void> _onSearchChanged(String query) async {
    final foods = await _searchService.search(query);
    if (mounted) {
      setState(() => _searchResults = foods);
    }
  }

  // ─── Agregar ingrediente ───

  void _addIngredient(Food food) {
    // Verificar si ya está
    final exists = _ingredients.any((i) => i.food.id == food.id);
    if (exists) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${food.name} ya está en el platillo'),
          duration: const Duration(seconds: 1),
        ),
      );
      return;
    }

    // Mostrar diálogo para poner gramos
    _showGramsDialog(food);
  }

  void _showGramsDialog(Food food) {
    final gramsController = TextEditingController(text: '100');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(food.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Porción base: ${food.servingSizeG.toStringAsFixed(0)}g',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: gramsController,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Gramos',
                suffixText: 'g',
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,1}')),
              ],
            ),
            const SizedBox(height: 8),
            // Preview rápido de macros para 100g
            _MacroPreview(food: food, grams: 100),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final grams = double.tryParse(gramsController.text) ?? 100;
              if (grams > 0) {
                setState(() {
                  _ingredients.add(_IngredientItem(food: food, grams: grams));
                });
              }
              Navigator.pop(ctx);
            },
            child: const Text('Agregar'),
          ),
        ],
      ),
    );
  }

  void _removeIngredient(int index) {
    setState(() => _ingredients.removeAt(index));
  }

  void _updateGrams(int index, double newGrams) {
    setState(() => _ingredients[index].grams = newGrams);
  }

  // ─── Calcular macros (optimista local, replica del trigger SQL) ───

  DishMacroTotals get _totals {
    return DishCalculator.sumIngredients([
      for (final i in _ingredients) (food: i.food, grams: i.grams),
    ]);
  }

  int get _servings => int.tryParse(_servingsController.text) ?? 1;

  // ─── Guardar ───

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ponle un nombre al platillo')),
      );
      return;
    }
    if (_ingredients.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Agrega al menos un ingrediente')),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      String dishId;

      if (_isEditing) {
        dishId = widget.editDishId!;
        await _repo.updateDish(
          dishId: dishId,
          name: name,
          description: _descriptionController.text.trim().isNotEmpty
              ? _descriptionController.text.trim()
              : null,
          servings: _servings,
        );

        // Eliminar ingredientes viejos y re-agregar
        final existing = await _repo.getDishById(dishId);
        if (existing != null) {
          for (final ing in existing.ingredients) {
            await _repo.removeIngredient(ing.id);
          }
        }
      } else {
        dishId = await _repo.createDish(
          name: name,
          description: _descriptionController.text.trim().isNotEmpty
              ? _descriptionController.text.trim()
              : null,
          servings: _servings,
        );
      }

      // Agregar ingredientes
      for (final ing in _ingredients) {
        await _repo.addIngredient(
          dishId: dishId,
          foodId: ing.food.id,
          quantityG: ing.grams,
        );
      }

      // ─── Reconciliación con el servidor (fuente de verdad) ───
      // Compara los totales calculados por los triggers de BD con el cálculo
      // local optimista. Si difieren (redondeo en BD), no bloquea el pop,
      // solo informa.
      var recomputeNotice = false;
      try {
        final serverDish = await _repo.getDishById(dishId);
        if (serverDish != null) {
          final local = _totals;
          final diff = (serverDish.totalCaloriesKcal - local.calories).abs();
          if (diff > 0.05) recomputeNotice = true;
        }
      } catch (_) {
        // Si falla la verificación, no bloqueamos el guardado.
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          recomputeNotice
              ? const SnackBar(
                  content: Text(
                    'Los totales del servidor pueden diferir ligeramente del '
                    'cálculo local (redondeo en BD)',
                  ),
                  duration: Duration(seconds: 3),
                )
              : SnackBar(
                  content: Text(
                    _isEditing
                        ? 'Platillo actualizado'
                        : 'Platillo creado con ${_ingredients.length} ingredientes',
                  ),
                ),
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Editar platillo' : 'Nuevo platillo'),
        actions: [
          TextButton(
            onPressed: _isSaving ? null : _save,
            child: _isSaving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text(
                    'Guardar',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      // ─── Nombre ───
                      TextField(
                        controller: _nameController,
                        decoration: const InputDecoration(
                          labelText: 'Nombre del platillo',
                          hintText: 'Ej: Tacos de pollo',
                        ),
                        textCapitalization: TextCapitalization.sentences,
                      ),
                      const SizedBox(height: 12),

                      // ─── Descripción ───
                      TextField(
                        controller: _descriptionController,
                        decoration: const InputDecoration(
                          labelText: 'Descripción (opcional)',
                        ),
                        textCapitalization: TextCapitalization.sentences,
                        maxLines: 2,
                      ),
                      const SizedBox(height: 12),

                      // ─── Raciones ───
                      Row(
                        children: [
                          const Text('Raciones: '),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 60,
                            child: TextField(
                              controller: _servingsController,
                              keyboardType: TextInputType.number,
                              textAlign: TextAlign.center,
                              decoration: const InputDecoration(
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 10,
                                ),
                              ),
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Botones +/-
                          IconButton(
                            onPressed: () {
                              final current =
                                  int.tryParse(_servingsController.text) ?? 1;
                              if (current > 1) {
                                _servingsController.text = '${current - 1}';
                                setState(() {});
                              }
                            },
                            icon: const Icon(
                              Icons.remove_circle_outline,
                              size: 28,
                            ),
                          ),
                          IconButton(
                            onPressed: () {
                              final current =
                                  int.tryParse(_servingsController.text) ?? 1;
                              _servingsController.text = '${current + 1}';
                              setState(() {});
                            },
                            icon: const Icon(
                              Icons.add_circle_outline,
                              size: 28,
                            ),
                          ),
                        ],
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
                          if (_ingredients.isNotEmpty)
                            Text(
                              '${_ingredients.length}',
                              style: TextStyle(
                                color: AppMacroColors.resolve(
                                  context,
                                  AppColors.neonPurple,
                                ),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      if (_ingredients.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: theme.colorScheme.outline,
                              width: 0.5,
                            ),
                          ),
                          child: Column(
                            children: [
                              Icon(
                                Icons.add_shopping_cart_rounded,
                                size: 40,
                                color: theme.colorScheme.onSurfaceVariant
                                    .withValues(alpha: 0.4),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Busca y agrega alimentos',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        ...List.generate(_ingredients.length, (i) {
                          final ing = _ingredients[i];
                          return _IngredientTile(
                            food: ing.food,
                            grams: ing.grams,
                            onGramsChanged: (g) => _updateGrams(i, g),
                            onRemove: () => _removeIngredient(i),
                          );
                        }),

                      const SizedBox(height: 20),

                      // ─── Resumen de macros ───
                      if (_ingredients.isNotEmpty) ...[
                        Text(
                          'Resumen',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _MacroSummary(totals: _totals, servings: _servings),
                      ],

                      const SizedBox(height: 20),

                      // ─── Buscador de alimentos ───
                      Text(
                        'Agregar alimento',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _searchController,
                        decoration: InputDecoration(
                          hintText: 'Buscar alimento...',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear_rounded),
                                  onPressed: () {
                                    _searchController.clear();
                                    _onSearchChanged('');
                                  },
                                )
                              : null,
                        ),
                        onChanged: _onSearchChanged,
                      ),
                      const SizedBox(height: 8),

                      // Lista de resultados de búsqueda
                      if (_searchResults.isEmpty &&
                          _searchController.text.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Text(
                            'No se encontraron alimentos',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      else
                        ..._searchResults.take(20).map((food) {
                          final alreadyAdded = _ingredients.any(
                            (i) => i.food.id == food.id,
                          );
                          return _FoodSearchTile(
                            food: food,
                            isAdded: alreadyAdded,
                            onTap: () => _addIngredient(food),
                          );
                        }),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

// ─── Modelos internos ───

class _IngredientItem {
  _IngredientItem({required this.food, required this.grams, this.ingredientId});

  final Food food;
  double grams;
  final String? ingredientId;
}

// ─── Widgets internos ───

class _IngredientTile extends StatelessWidget {
  const _IngredientTile({
    required this.food,
    required this.grams,
    required this.onGramsChanged,
    required this.onRemove,
  });

  final Food food;
  final double grams;
  final ValueChanged<double> onGramsChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cat = categoryFromDb(food.category);

    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            // Icono categoría
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: cat.color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(cat.icon, color: cat.color, size: 18),
            ),
            const SizedBox(width: 10),

            // Nombre
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    food.name,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${food.caloriesFor(grams).round()} kcal',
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

            // Gramos editables
            SizedBox(
              width: 65,
              child: TextField(
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                controller: TextEditingController(
                  text: grams.toStringAsFixed(0),
                ),
                decoration: const InputDecoration(
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 8,
                  ),
                  suffixText: 'g',
                  suffixStyle: TextStyle(fontSize: 11),
                ),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,1}')),
                ],
                onChanged: (v) {
                  final g = double.tryParse(v);
                  if (g != null && g > 0) onGramsChanged(g);
                },
              ),
            ),
            const SizedBox(width: 4),

            // Mini macros
            SizedBox(
              width: 72,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _MicroMacro('P', food.proteinFor(grams), AppColors.protein),
                  _MicroMacro('C', food.carbsFor(grams), AppColors.carbs),
                  _MicroMacro('G', food.fatFor(grams), AppColors.fat),
                ],
              ),
            ),

            // Botón eliminar
            IconButton(
              onPressed: onRemove,
              icon: const Icon(Icons.close_rounded, size: 18),
              color: theme.colorScheme.onSurfaceVariant,
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      ),
    );
  }
}

class _MicroMacro extends StatelessWidget {
  const _MicroMacro(this.label, this.value, this.color);

  final String label;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final resolvedColor = AppMacroColors.resolve(context, color);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 7,
            fontWeight: FontWeight.w800,
            color: resolvedColor,
            height: 1,
          ),
        ),
        Text(
          value.toStringAsFixed(1),
          style: TextStyle(
            fontSize: 8,
            fontWeight: FontWeight.w600,
            color: resolvedColor,
            height: 1.2,
          ),
        ),
      ],
    );
  }
}

class _MacroSummary extends StatelessWidget {
  const _MacroSummary({required this.totals, required this.servings});

  final DishMacroTotals totals;
  final int servings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final perServing = servings > 1;
    final calories = totals.calories;
    final protein = totals.protein;
    final carbs = totals.carbs;
    final fat = totals.fat;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          // Totales
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _MacroCircle(
                label: 'Calorías',
                value: '${calories.round()}',
                unit: 'kcal',
                color: AppColors.calories,
              ),
              _MacroCircle(
                label: 'Proteína',
                value: protein.toStringAsFixed(1),
                unit: 'g',
                color: AppColors.protein,
              ),
              _MacroCircle(
                label: 'Carbos',
                value: carbs.toStringAsFixed(1),
                unit: 'g',
                color: AppColors.carbs,
              ),
              _MacroCircle(
                label: 'Grasa',
                value: fat.toStringAsFixed(1),
                unit: 'g',
                color: AppColors.fat,
              ),
            ],
          ),

          if (perServing) ...[
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 12),
            Text(
              'Por ración (${(100 / servings).toStringAsFixed(0)}%)',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _MacroCircle(
                  label: 'Calorías',
                  value: '${(calories / servings).round()}',
                  unit: 'kcal',
                  color: AppColors.calories,
                ),
                _MacroCircle(
                  label: 'Proteína',
                  value: (protein / servings).toStringAsFixed(1),
                  unit: 'g',
                  color: AppColors.protein,
                ),
                _MacroCircle(
                  label: 'Carbos',
                  value: (carbs / servings).toStringAsFixed(1),
                  unit: 'g',
                  color: AppColors.carbs,
                ),
                _MacroCircle(
                  label: 'Grasa',
                  value: (fat / servings).toStringAsFixed(1),
                  unit: 'g',
                  color: AppColors.fat,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MacroCircle extends StatelessWidget {
  const _MacroCircle({
    required this.label,
    required this.value,
    required this.unit,
    required this.color,
  });

  final String label;
  final String value;
  final String unit;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final resolvedColor = AppMacroColors.resolve(context, color);
    return Column(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: resolvedColor.withValues(alpha: 0.1),
            border: Border.all(color: resolvedColor.withValues(alpha: 0.3)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 13,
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
        const SizedBox(height: 4),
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

class _MacroPreview extends StatelessWidget {
  const _MacroPreview({required this.food, required this.grams});

  final Food food;
  final double grams;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        _MicroMacro('P', food.proteinFor(grams), AppColors.protein),
        _MicroMacro('C', food.carbsFor(grams), AppColors.carbs),
        _MicroMacro('G', food.fatFor(grams), AppColors.fat),
        _MicroMacro('kcal', food.caloriesFor(grams), AppColors.calories),
      ],
    );
  }
}

class _FoodSearchTile extends StatelessWidget {
  const _FoodSearchTile({
    required this.food,
    required this.isAdded,
    required this.onTap,
  });

  final Food food;
  final bool isAdded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cat = categoryFromDb(food.category);

    return Card(
      margin: const EdgeInsets.only(bottom: 4),
      child: ListTile(
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: cat.color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(cat.icon, color: cat.color, size: 20),
        ),
        title: Text(
          food.name,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w500,
          ),
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '${food.caloriesKcal.round()} kcal / ${food.servingSizeG.toStringAsFixed(0)}g  |  '
          'P:${food.proteinG.round()} C:${food.carbsG.round()} G:${food.fatG.round()}',
          style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
        ),
        trailing: isAdded
            ? Icon(
                Icons.check_circle_rounded,
                color: AppMacroColors.resolve(context, AppColors.neonGreen),
                size: 22,
              )
            : Icon(
                Icons.add_circle_outline_rounded,
                color: AppMacroColors.resolve(context, AppColors.neonCyan),
                size: 22,
              ),
        onTap: isAdded ? null : onTap,
        dense: true,
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}
