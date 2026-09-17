import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/food.dart';
import '../../../core/models/meal_entry.dart';
import '../../../core/models/dish.dart';
import '../../../core/services/dish_calculator.dart';
import '../../../core/theme/app_theme.dart';
import '../../dishes/data/dish_repository.dart';
import '../../scanner/data/food_search_service.dart';
import '../domain/diary_providers.dart';

/// Hoja inferior para añadir una entrada al diario.
///
/// Tiene 2 pestañas:
/// - **Alimentos**: búsqueda con debounce + diálogo de gramos.
/// - **Platillos**: lista de platillos del usuario + diálogo de raciones.
///
/// Al añadir correctamente, la hoja se cierra devolviendo `true`, y la
/// pantalla del diario invalida `dayDiaryProvider`. Devuelve `false`/null
/// si se cierra sin añadir nada.
Future<bool?> showAddEntrySheet(
  BuildContext context, {
  required MealType mealType,
  required DateTime date,
  Food? initialFood,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: AddEntrySheet(
        mealType: mealType,
        date: date,
        initialFood: initialFood,
      ),
    ),
  );
}

/// Contenido de la hoja (explotado para poder testearlo en aislamiento).
class AddEntrySheet extends ConsumerStatefulWidget {
  const AddEntrySheet({
    super.key,
    required this.mealType,
    required this.date,
    this.initialFood,
  });

  final MealType mealType;
  final DateTime date;
  final Food? initialFood;

  @override
  ConsumerState<AddEntrySheet> createState() => _AddEntrySheetState();
}

class _AddEntrySheetState extends ConsumerState<AddEntrySheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final FoodSearchService _searchService;
  late final DishRepository _dishRepository;

  final _searchController = TextEditingController();
  List<Food> _searchResults = [];
  List<Dish> _dishes = [];
  bool _isSearching = false;
  bool _isAdding = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _searchService = FoodSearchService(supabase: Supabase.instance.client);
    _dishRepository = DishRepository(supabase: Supabase.instance.client);
    _loadFoods();
    _loadDishes();

    // Si vino preseleccionado un alimento (desde el detalle), abrir
    // directamente el diálogo de gramos tras el primer frame.
    if (widget.initialFood != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showGramsDialog(widget.initialFood!);
      });
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    _searchService.dispose();
    super.dispose();
  }

  Future<void> _loadFoods() async {
    setState(() => _isSearching = true);
    var foods = await _searchService.search('');
    // Asegurar que el alimento preseleccionado (del detalle) esté visible.
    final initial = widget.initialFood;
    if (initial != null && !foods.any((f) => f.id == initial.id)) {
      foods = [initial, ...foods];
    }
    if (!mounted) return;
    setState(() {
      _searchResults = foods;
      _isSearching = false;
    });
  }

  Future<void> _loadDishes() async {
    final dishes = await _dishRepository.getDishes();
    if (!mounted) return;
    setState(() => _dishes = dishes);
  }

  Future<void> _onSearchChanged(String query) async {
    final foods = await _searchService.search(query);
    if (!mounted) return;
    setState(() => _searchResults = foods);
  }

  // ─── Agregar alimento ───

  void _onFoodSelected(Food food) {
    _showGramsDialog(food);
  }

  Future<void> _showGramsDialog(Food food) async {
    final gramsController = TextEditingController(text: '100');
    final total = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final grams = double.tryParse(gramsController.text) ?? 100;
          final preview = DishCalculator.macrosForFood(
            food: food,
            grams: grams,
          );
          return AlertDialog(
            title: Text(
              food.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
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
                    FilteringTextInputFormatter.allow(
                      RegExp(r'^\d*\.?\d{0,1}'),
                    ),
                  ],
                  onChanged: (_) => setDialogState(() {}),
                ),
                const SizedBox(height: 12),
                _MacroPreviewRow(
                  calories: preview.calories,
                  protein: preview.protein,
                  carbs: preview.carbs,
                  fat: preview.fat,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () {
                  final grams = double.tryParse(gramsController.text) ?? 100;
                  if (grams > 0) Navigator.pop(ctx, true);
                },
                child: const Text('Agregar'),
              ),
            ],
          );
        },
      ),
    );

    if (total == true && mounted) {
      final grams = double.tryParse(gramsController.text) ?? 100;
      await _addFood(food, grams);
    }
    gramsController.dispose();
  }

  Future<void> _addFood(Food food, double grams) async {
    setState(() => _isAdding = true);
    final repo = ref.read(mealLogRepositoryProvider);
    try {
      await repo.logFood(
        food: food,
        mealType: widget.mealType,
        quantityG: grams,
        date: widget.date,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('No se pudo añadir: $e')));
      setState(() => _isAdding = false);
      return;
    }
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  // ─── Agregar platillo ───

  void _onDishSelected(Dish dish) {
    _showServingDialog(dish);
  }

  Future<void> _showServingDialog(Dish dish) async {
    // Convención R2: quantity_g = 100 → 1 ración.
    final servingsController = TextEditingController(text: '1');
    final total = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final factor = double.tryParse(servingsController.text) ?? 1;
          return AlertDialog(
            title: Text(
              dish.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Una ración equivale a 100 g del platillo',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: servingsController,
                  keyboardType: TextInputType.number,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Raciones'),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(
                      RegExp(r'^\d*\.?\d{0,1}'),
                    ),
                  ],
                  onChanged: (_) => setDialogState(() {}),
                ),
                const SizedBox(height: 12),
                _MacroPreviewRow(
                  calories: DishCalculator.round2(
                    dish.totalCaloriesKcal * factor,
                  ),
                  protein: DishCalculator.round2(dish.totalProteinG * factor),
                  carbs: DishCalculator.round2(dish.totalCarbsG * factor),
                  fat: DishCalculator.round2(dish.totalFatG * factor),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () {
                  final servings =
                      double.tryParse(servingsController.text) ?? 1;
                  if (servings > 0) Navigator.pop(ctx, true);
                },
                child: const Text('Agregar'),
              ),
            ],
          );
        },
      ),
    );

    if (total == true && mounted) {
      final servings = double.tryParse(servingsController.text) ?? 1;
      await _addDish(dish, servings * 100);
    }
    servingsController.dispose();
  }

  Future<void> _addDish(Dish dish, double quantityG) async {
    setState(() => _isAdding = true);
    final repo = ref.read(mealLogRepositoryProvider);
    try {
      await repo.logDish(
        dishId: dish.id,
        quantityG: quantityG,
        date: widget.date,
        mealType: widget.mealType,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('No se pudo añadir: $e')));
      setState(() => _isAdding = false);
      return;
    }
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.8,
      child: Column(
        children: [
          // ─── Cabecera + pestañas ───
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Añadir alimento',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _isAdding
                          ? null
                          : () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TabBar(
                  controller: _tabController,
                  tabs: const [
                    Tab(text: 'Alimentos'),
                    Tab(text: 'Platillos'),
                  ],
                ),
              ],
            ),
          ),

          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [_buildFoodsTab(theme), _buildDishesTab(theme)],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFoodsTab(ThemeData theme) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: 'Buscar alimento...',
              prefixIcon: const Icon(Icons.search_rounded),
              isDense: true,
            ),
            onChanged: _onSearchChanged,
          ),
        ),
        Expanded(
          child: _isSearching && _searchResults.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : _searchResults.isEmpty
              ? Center(
                  child: Text(
                    'No se encontraron alimentos',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  itemCount: _searchResults.length,
                  itemBuilder: (context, index) {
                    final food = _searchResults[index];
                    final cat = categoryFromDb(food.category);
                    return ListTile(
                      leading: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: cat.color.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(cat.icon, color: cat.color, size: 20),
                      ),
                      title: Text(food.name, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        '${food.caloriesKcal.round()} kcal / '
                        '${food.servingSizeG.toStringAsFixed(0)}g  |  '
                        'P:${food.proteinG.round()} C:${food.carbsG.round()} '
                        'G:${food.fatG.round()}',
                        style: theme.textTheme.bodySmall,
                      ),
                      trailing: Icon(
                        Icons.add_circle_outline_rounded,
                        color: AppMacroColors.resolve(
                          context,
                          AppColors.neonCyan,
                        ),
                      ),
                      onTap: _isAdding ? null : () => _onFoodSelected(food),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildDishesTab(ThemeData theme) {
    if (_isAdding) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_dishes.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.dining_outlined,
                size: 56,
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.4,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Aún no tienes platillos',
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Crea uno en la pestaña Platillos',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: _dishes.length,
      itemBuilder: (context, index) {
        final dish = _dishes[index];
        return ListTile(
          leading: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppMacroColors.resolve(
                context,
                AppColors.neonPurple,
              ).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              Icons.dining_rounded,
              color: AppMacroColors.resolve(context, AppColors.neonPurple),
              size: 20,
            ),
          ),
          title: Text(dish.name, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            '${dish.totalCaloriesKcal.round()} kcal  |  '
            'P:${dish.totalProteinG.round()} C:${dish.totalCarbsG.round()} '
            'G:${dish.totalFatG.round()}',
            style: theme.textTheme.bodySmall,
          ),
          trailing: Icon(
            Icons.add_circle_outline_rounded,
            color: AppMacroColors.resolve(context, AppColors.neonPurple),
          ),
          onTap: _isAdding ? null : () => _onDishSelected(dish),
        );
      },
    );
  }
}

/// Fila de preview de macros (kcal + P + C + G) reutilizada en los diálogos.
class _MacroPreviewRow extends StatelessWidget {
  const _MacroPreviewRow({
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
  });

  final double calories;
  final double protein;
  final double carbs;
  final double fat;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        _MicroMacro('kcal', calories, AppColors.calories),
        _MicroMacro('P', protein, AppColors.protein),
        _MicroMacro('C', carbs, AppColors.carbs),
        _MicroMacro('G', fat, AppColors.fat),
      ],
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
            fontSize: 9,
            fontWeight: FontWeight.w800,
            color: resolvedColor,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value.toStringAsFixed(value == value.roundToDouble() ? 0 : 1),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: resolvedColor,
          ),
        ),
      ],
    );
  }
}
