import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/food.dart';
import '../../../core/theme/app_theme.dart';
import '../../scanner/data/food_repository.dart';

/// Pantalla de edición de un alimento personal.
/// Viene prellenada desde [Food] y guarda los cambios con [FoodRepository.updateFood]
/// preservando los metadatos de origen (source, external_id, image_url).
class FoodEditScreen extends ConsumerStatefulWidget {
  const FoodEditScreen({super.key, required this.food});

  final Food food;

  @override
  ConsumerState<FoodEditScreen> createState() => _FoodEditScreenState();
}

class _FoodEditScreenState extends ConsumerState<FoodEditScreen> {
  late TextEditingController _nameController;
  late TextEditingController _brandController;
  late TextEditingController _servingController;
  late TextEditingController _caloriesController;
  late TextEditingController _proteinController;
  late TextEditingController _carbsController;
  late TextEditingController _fatController;
  late TextEditingController _fiberController;
  late TextEditingController _sugarController;
  late TextEditingController _sodiumController;

  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final f = widget.food;
    _nameController = TextEditingController(text: f.name);
    _brandController = TextEditingController(text: f.brand ?? '');
    _servingController = TextEditingController(
      text: f.servingSizeG.toStringAsFixed(1),
    );
    _caloriesController = TextEditingController(
      text: f.caloriesKcal.toStringAsFixed(1),
    );
    _proteinController = TextEditingController(
      text: f.proteinG.toStringAsFixed(1),
    );
    _carbsController = TextEditingController(text: f.carbsG.toStringAsFixed(1));
    _fatController = TextEditingController(text: f.fatG.toStringAsFixed(1));
    _fiberController = TextEditingController(text: f.fiberG.toStringAsFixed(1));
    _sugarController = TextEditingController(text: f.sugarG.toStringAsFixed(1));
    _sodiumController = TextEditingController(
      text: f.sodiumMg.toStringAsFixed(1),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _brandController.dispose();
    _servingController.dispose();
    _caloriesController.dispose();
    _proteinController.dispose();
    _carbsController.dispose();
    _fatController.dispose();
    _fiberController.dispose();
    _sugarController.dispose();
    _sodiumController.dispose();
    super.dispose();
  }

  double _parseDouble(TextEditingController c) =>
      double.tryParse(c.text.replaceAll(',', '.')) ?? 0;

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('El nombre es obligatorio')));
      return;
    }

    final kcal = _parseDouble(_caloriesController);
    if (kcal <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Las calorías deben ser mayores a 0')),
      );
      return;
    }

    final serving = _parseDouble(_servingController);
    if (serving <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('La porción de referencia debe ser mayor a 0'),
        ),
      );
      return;
    }

    // Guarda defensiva: la pantalla solo se abre desde el detalle para
    // alimentos personales; si llegara un alimento de otra fuente, no editar.
    if (widget.food.source != FoodSource.user) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Este alimento no se puede editar')),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final repo = FoodRepository(supabase: Supabase.instance.client);

      // Se preservan id, source, externalId, imageUrl y category del original.
      final updated = Food(
        id: widget.food.id,
        name: name,
        brand: _brandController.text.trim().isEmpty
            ? null
            : _brandController.text.trim(),
        source: widget.food.source,
        externalId: widget.food.externalId,
        servingSizeG: serving,
        caloriesKcal: kcal,
        proteinG: _parseDouble(_proteinController),
        carbsG: _parseDouble(_carbsController),
        fatG: _parseDouble(_fatController),
        fiberG: _parseDouble(_fiberController),
        sugarG: _parseDouble(_sugarController),
        sodiumMg: _parseDouble(_sodiumController),
        imageUrl: widget.food.imageUrl,
        category: widget.food.category,
      );

      await repo.updateFood(updated);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Alimento actualizado'),
            backgroundColor: AppColors.neonGreen,
          ),
        );
        context.pop<Food>(updated);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error al actualizar: $e')));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Editar alimento'),
        actions: [
          TextButton(
            onPressed: _isSaving ? null : _save,
            child: _isSaving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Guardar'),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ─── Indicador de fuente (no editable) ───
            _SourceLabel(source: widget.food.source),
            const SizedBox(height: 16),

            // ─── Campos de texto ───
            _buildField('Nombre *', _nameController, Icons.fastfood),
            const SizedBox(height: 12),
            _buildField('Marca', _brandController, Icons.business),
            const SizedBox(height: 12),
            _buildField(
              'Porción de referencia (g)',
              _servingController,
              Icons.straighten,
              isNumeric: true,
            ),
            const SizedBox(height: 24),

            // ─── Macros principales ───
            Text(
              'Macros por 100 g',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppMacroColors.resolve(context, AppColors.calories),
              ),
            ),
            const SizedBox(height: 12),
            _buildMacroField(
              'Calorías (kcal)',
              _caloriesController,
              AppMacroColors.resolve(context, AppColors.calories),
              Icons.local_fire_department,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _buildMacroField(
                    'Proteína (g)',
                    _proteinController,
                    AppMacroColors.resolve(context, AppColors.protein),
                    Icons.fitness_center,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMacroField(
                    'Carbos (g)',
                    _carbsController,
                    AppMacroColors.resolve(context, AppColors.carbs),
                    Icons.grain,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMacroField(
                    'Grasa (g)',
                    _fatController,
                    AppMacroColors.resolve(context, AppColors.fat),
                    Icons.water_drop,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // ─── Nutrientes secundarios ───
            Text(
              'Nutrientes secundarios',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppMacroColors.resolve(context, AppColors.fiber),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _buildMacroField(
                    'Fibra (g)',
                    _fiberController,
                    AppMacroColors.resolve(context, AppColors.fiber),
                    Icons.eco,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMacroField(
                    'Azúcar (g)',
                    _sugarController,
                    AppMacroColors.resolve(context, AppColors.neonAmber),
                    Icons.cake,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMacroField(
                    'Sodio (mg)',
                    _sodiumController,
                    AppMacroColors.resolve(context, AppColors.neonPurple),
                    Icons.water,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 32),

            // ─── Botón guardar ───
            FilledButton.icon(
              onPressed: _isSaving ? null : _save,
              icon: _isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.black,
                      ),
                    )
                  : const Icon(Icons.save),
              label: Text(_isSaving ? 'Guardando...' : 'Guardar cambios'),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildField(
    String label,
    TextEditingController controller,
    IconData icon, {
    bool isNumeric = false,
  }) {
    return TextField(
      controller: controller,
      keyboardType: isNumeric
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 20),
      ),
    );
  }

  Widget _buildMacroField(
    String label,
    TextEditingController controller,
    Color color,
    IconData icon,
  ) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 18, color: color),
        labelStyle: TextStyle(color: color.withValues(alpha: 0.8)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color, width: 2),
        ),
      ),
    );
  }
}

class _SourceLabel extends StatelessWidget {
  const _SourceLabel({required this.source});

  final FoodSource source;

  @override
  Widget build(BuildContext context) {
    final color = switch (source) {
      FoodSource.ocr => AppColors.neonCyan,
      FoodSource.openfoodfacts => AppColors.neonGreen,
      FoodSource.user => AppColors.neonAmber,
      FoodSource.fatsecret => AppColors.neonPurple,
    };

    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.info_outline, size: 16, color: color),
              const SizedBox(width: 6),
              Text(
                'Fuente: ${source.label}',
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
