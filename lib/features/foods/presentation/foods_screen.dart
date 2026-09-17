import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/food.dart';
import '../../../core/theme/app_theme.dart';
import '../../scanner/data/food_search_service.dart';
import '../../../main.dart';

class FoodsScreen extends ConsumerStatefulWidget {
  const FoodsScreen({super.key});

  @override
  ConsumerState<FoodsScreen> createState() => _FoodsScreenState();
}

class _FoodsScreenState extends ConsumerState<FoodsScreen> {
  final _searchController = TextEditingController();
  late final FoodSearchService _searchService;

  List<Food> _allFoods = [];
  List<Food> _filteredFoods = [];
  bool _isLoading = true;
  String _query = '';
  FoodCategory? _selectedCategory;

  @override
  void initState() {
    super.initState();
    _searchService = FoodSearchService(
      supabase: Supabase.instance.client,
      fatSecretClient: fatSecret,
    );
    _loadFoods();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchService.dispose();
    super.dispose();
  }

  Future<void> _loadFoods() async {
    setState(() => _isLoading = true);
    try {
      final foods = await _searchService.search(_query);
      if (mounted) {
        setState(() {
          _allFoods = foods;
          _applyFilter();
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al cargar alimentos: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _applyFilter() {
    if (_selectedCategory == null) {
      _filteredFoods = _allFoods;
    } else {
      _filteredFoods = _allFoods
          .where((f) => f.category == _selectedCategory!.name)
          .toList();
    }
  }

  void _onSearchChanged(String value) {
    setState(() => _query = value);
    _loadFoods();
  }

  void _onCategoryChanged(FoodCategory? category) {
    setState(() {
      _selectedCategory = category;
      _applyFilter();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        // ─── Header ───
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Alimentos',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              // Contador
              if (!_isLoading)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppMacroColors.resolve(
                      context,
                      AppColors.neonCyan,
                    ).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${_filteredFoods.length}',
                    style: TextStyle(
                      color: AppMacroColors.resolve(
                        context,
                        AppColors.neonCyan,
                      ),
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              const SizedBox(width: 8),
              // Boton de escaner
              IconButton(
                onPressed: () => context.push('/scanner'),
                icon: const Icon(Icons.qr_code_scanner_rounded),
                style: IconButton.styleFrom(
                  backgroundColor: AppMacroColors.resolve(
                    context,
                    AppColors.neonCyan,
                  ).withValues(alpha: 0.15),
                  foregroundColor: AppMacroColors.resolve(
                    context,
                    AppColors.neonCyan,
                  ),
                ),
              ),
            ],
          ),
        ),

        // ─── Barra de busqueda ───
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            decoration: InputDecoration(
              hintText: 'Buscar alimento...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded),
                      onPressed: () {
                        _searchController.clear();
                        _onSearchChanged('');
                      },
                    )
                  : null,
            ),
          ),
        ),

        const SizedBox(height: 8),

        // ─── Filtros de categoria ───
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _CategoryChip(
                label: 'Todos',
                icon: Icons.grid_view_rounded,
                color: AppMacroColors.resolve(context, AppColors.neonCyan),
                isSelected: _selectedCategory == null,
                onTap: () => _onCategoryChanged(null),
              ),
              const SizedBox(width: 8),
              for (final cat in FoodCategory.values) ...[
                _CategoryChip(
                  label: cat.label,
                  icon: cat.icon,
                  color: cat.color,
                  isSelected: _selectedCategory == cat,
                  onTap: () =>
                      _onCategoryChanged(_selectedCategory == cat ? null : cat),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),

        const SizedBox(height: 4),

        // ─── Lista de alimentos ───
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _filteredFoods.isEmpty
              ? _buildEmptyState(theme)
              : RefreshIndicator(
                  onRefresh: _loadFoods,
                  child: ListView.builder(
                    padding: const EdgeInsets.only(bottom: 16),
                    itemCount: _filteredFoods.length,
                    itemBuilder: (context, index) {
                      final food = _filteredFoods[index];
                      return _FoodTile(
                        food: food,
                        onTap: () => context
                            .push('/foods/detail', extra: food)
                            .then((_) => _loadFoods()),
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
            Icons.restaurant_rounded,
            size: 64,
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 12),
          Text(
            _query.isEmpty && _selectedCategory == null
                ? 'No hay alimentos guardados'
                : 'No se encontraron alimentos',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Usa el escaner para agregar alimentos',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => context.push('/scanner'),
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: const Text('Escanear alimento'),
          ),
        ],
      ),
    );
  }
}

// ─── Category Chip ───

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.icon,
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? color.withValues(alpha: 0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? color : color.withValues(alpha: 0.3),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Food Tile ───

class _FoodTile extends StatelessWidget {
  const _FoodTile({required this.food, required this.onTap});

  final Food food;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cat = categoryFromDb(food.category);

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              // Icono de categoria
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: cat.color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(cat.icon, color: cat.color, size: 22),
              ),
              const SizedBox(width: 14),

              // Nombre + marca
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
                    if (food.brand != null)
                      Text(
                        food.brand!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),

              // Macros circulares
              SizedBox(
                width: 130,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _MicroCircle(
                      label: 'P',
                      value: food.proteinG,
                      color: AppColors.protein,
                    ),
                    _MicroCircle(
                      label: 'C',
                      value: food.carbsG,
                      color: AppColors.carbs,
                    ),
                    _MicroCircle(
                      label: 'G',
                      value: food.fatG,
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
                  '${food.caloriesKcal.round()}',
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

// ─── Micro Circle ───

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
