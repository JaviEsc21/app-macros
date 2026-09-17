import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/dish.dart';
import '../../../core/theme/app_theme.dart';
import '../data/dish_repository.dart';

class DishesScreen extends StatefulWidget {
  const DishesScreen({super.key});

  @override
  State<DishesScreen> createState() => _DishesScreenState();
}

class _DishesScreenState extends State<DishesScreen> {
  late final DishRepository _repo;
  List<Dish> _dishes = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _repo = DishRepository(supabase: Supabase.instance.client);
    _loadDishes();
  }

  Future<void> _loadDishes() async {
    setState(() => _isLoading = true);
    final dishes = await _repo.getDishes();
    if (mounted) {
      setState(() {
        _dishes = dishes;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final purple = AppMacroColors.resolve(context, AppColors.neonPurple);

    return Column(
      children: [
        // Header
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Platillos',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (!_isLoading)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: purple.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${_dishes.length}',
                    style: TextStyle(
                      color: purple,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: () =>
                    context.push('/dishes/new').then((_) => _loadDishes()),
                icon: const Icon(Icons.add_rounded),
                style: IconButton.styleFrom(
                  backgroundColor: purple.withValues(alpha: 0.15),
                  foregroundColor: purple,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 8),

        // Lista
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _dishes.isEmpty
              ? _buildEmptyState(theme)
              : RefreshIndicator(
                  onRefresh: _loadDishes,
                  child: ListView.builder(
                    padding: const EdgeInsets.only(bottom: 16),
                    itemCount: _dishes.length,
                    itemBuilder: (context, index) {
                      final dish = _dishes[index];
                      return _DishTile(
                        dish: dish,
                        onTap: () => context
                            .push('/dishes/${dish.id}')
                            .then((_) => _loadDishes()),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(ThemeData theme) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.restaurant_menu_rounded,
            size: 64,
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 12),
          Text(
            'No hay platillos',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Crea tu primer platillo combinando alimentos',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () =>
                context.push('/dishes/new').then((_) => _loadDishes()),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Crear platillo'),
          ),
        ],
      ),
    );
  }
}

class _DishTile extends StatelessWidget {
  const _DishTile({required this.dish, required this.onTap});

  final Dish dish;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final purple = AppMacroColors.resolve(context, AppColors.neonPurple);

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              // Icono
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: purple.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  dish.isFavorite
                      ? Icons.favorite_rounded
                      : Icons.restaurant_menu_rounded,
                  color: dish.isFavorite ? Colors.redAccent : purple,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),

              // Nombre + info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dish.name,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${dish.ingredients.length} ingredientes  |  ${dish.servings} racion${dish.servings > 1 ? 'es' : ''}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),

              // Macros
              SizedBox(
                width: 130,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _MicroCircle(
                      label: 'P',
                      value: dish.totalProteinG,
                      color: AppColors.protein,
                    ),
                    _MicroCircle(
                      label: 'C',
                      value: dish.totalCarbsG,
                      color: AppColors.carbs,
                    ),
                    _MicroCircle(
                      label: 'G',
                      value: dish.totalFatG,
                      color: AppColors.fat,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // kcal
              SizedBox(
                width: 55,
                child: Text(
                  '${dish.totalCaloriesKcal.round()}',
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
      ),
    );
  }
}

class _MicroCircle extends StatelessWidget {
  const _MicroCircle({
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
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: resolvedColor.withValues(alpha: 0.15),
        border: Border.all(
          color: resolvedColor.withValues(alpha: 0.4),
          width: 1.2,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 8,
              fontWeight: FontWeight.w800,
              color: resolvedColor,
              height: 1,
            ),
          ),
          Text(
            value.toStringAsFixed(0),
            style: TextStyle(
              fontSize: 9,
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
