import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/food.dart';
import '../../../core/theme/app_theme.dart';
import '../domain/ocr_parsed_nutrition.dart';
import '../data/food_repository.dart';

/// Pantalla de preview editable pre-guardado.
/// Muestra datos parseados (OCR o OFF) y permite al usuario corregir antes de guardar.
class FoodPreviewScreen extends ConsumerStatefulWidget {
  const FoodPreviewScreen({
    super.key,
    required this.parsedNutrition,
    required this.source,
    this.existingFood,
  });

  final OcrParsedNutrition parsedNutrition;
  final FoodSource source;
  final Food? existingFood; // Si viene de OFF con datos completos

  @override
  ConsumerState<FoodPreviewScreen> createState() => _FoodPreviewScreenState();
}

class _FoodPreviewScreenState extends ConsumerState<FoodPreviewScreen> {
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
    final p = widget.parsedNutrition;
    _nameController = TextEditingController(text: p.name ?? '');
    _brandController = TextEditingController(text: p.brand ?? '');
    _servingController = TextEditingController(
      text: p.servingSizeG?.toString() ?? '100',
    );
    _caloriesController = TextEditingController(
      text: p.caloriesKcal?.toStringAsFixed(1) ?? '',
    );
    _proteinController = TextEditingController(
      text: p.proteinG?.toStringAsFixed(1) ?? '0',
    );
    _carbsController = TextEditingController(
      text: p.carbsG?.toStringAsFixed(1) ?? '0',
    );
    _fatController = TextEditingController(
      text: p.fatG?.toStringAsFixed(1) ?? '0',
    );
    _fiberController = TextEditingController(
      text: p.fiberG?.toStringAsFixed(1) ?? '0',
    );
    _sugarController = TextEditingController(
      text: p.sugarG?.toStringAsFixed(1) ?? '0',
    );
    _sodiumController = TextEditingController(
      text: p.sodiumMg?.toStringAsFixed(1) ?? '0',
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

    setState(() => _isSaving = true);

    try {
      final supabase = Supabase.instance.client;
      final repo = FoodRepository(supabase: supabase);

      final food = Food(
        id: widget.existingFood?.id ?? '',
        name: name,
        brand: _brandController.text.trim().isEmpty
            ? null
            : _brandController.text.trim(),
        source: widget.source,
        externalId: widget.existingFood?.externalId,
        servingSizeG: _parseDouble(_servingController),
        caloriesKcal: kcal,
        proteinG: _parseDouble(_proteinController),
        carbsG: _parseDouble(_carbsController),
        fatG: _parseDouble(_fatController),
        fiberG: _parseDouble(_fiberController),
        sugarG: _parseDouble(_sugarController),
        sodiumMg: _parseDouble(_sodiumController),
      );

      await repo.saveFood(food);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Alimento guardado'),
            backgroundColor: AppColors.neonGreen,
          ),
        );
        context.go('/foods');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error al guardar: $e')));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Vista previa'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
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
            // ─── Indicador de fuente ───
            _SourceChip(source: widget.source),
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
              'Macros por 100g',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppMacroColors.resolve(context, AppColors.calories),
              ),
            ),
            const SizedBox(height: 12),
            _buildMacroField(
              'Calorías (kcal)',
              _caloriesController,
              AppColors.calories,
              Icons.local_fire_department,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _buildMacroField(
                    'Proteína (g)',
                    _proteinController,
                    AppColors.protein,
                    Icons.fitness_center,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMacroField(
                    'Carbos (g)',
                    _carbsController,
                    AppColors.carbs,
                    Icons.grain,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMacroField(
                    'Grasa (g)',
                    _fatController,
                    AppColors.fat,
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
                    AppColors.fiber,
                    Icons.eco,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMacroField(
                    'Azúcar (g)',
                    _sugarController,
                    AppColors.neonAmber,
                    Icons.cake,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMacroField(
                    'Sodio (mg)',
                    _sodiumController,
                    AppColors.neonPurple,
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
              label: Text(_isSaving ? 'Guardando...' : 'Guardar alimento'),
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
    final resolvedColor = AppMacroColors.resolve(context, color);
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 18, color: resolvedColor),
        labelStyle: TextStyle(color: resolvedColor.withValues(alpha: 0.8)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: resolvedColor, width: 2),
        ),
      ),
    );
  }
}

class _SourceChip extends StatelessWidget {
  const _SourceChip({required this.source});

  final FoodSource source;

  @override
  Widget build(BuildContext context) {
    final (label, rawColor) = switch (source) {
      FoodSource.ocr => ('OCR', AppColors.neonCyan),
      FoodSource.openfoodfacts => ('Open Food Facts', AppColors.neonGreen),
      FoodSource.user => ('Manual', AppColors.neonAmber),
      FoodSource.fatsecret => ('FatSecret', AppColors.neonPurple),
    };
    final color = AppMacroColors.resolve(context, rawColor);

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
                label,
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
