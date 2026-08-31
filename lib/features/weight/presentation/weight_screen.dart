import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/weight_entry.dart';
import '../../../core/theme/app_theme.dart';
import '../data/weight_repository.dart';
import '../domain/weight_providers.dart';
import 'widgets/weight_chart.dart';

/// Pantalla de PESO: peso actual, gráfica de 30 días, lista de registros con
/// borrado swipe y alta manual. Escucha Realtime de `weight_logs` para que un
/// pesaje entrante desde Garmin (vía Edge Function del Frente 2) refresque la
/// UI sin interacción del usuario.
class WeightScreen extends ConsumerStatefulWidget {
  const WeightScreen({super.key});

  @override
  ConsumerState<WeightScreen> createState() => _WeightScreenState();
}

class _WeightScreenState extends ConsumerState<WeightScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  /// IDs de registros cuyo borrado está en curso (optimista). Se ocultan de la
  /// UI en el MISMO frame del `onDismissed` — obligación del `Dismissible` —
  /// y solo se limpian cuando la re-consulta del historial confirma que la fila
  /// ya no existe en el servidor. Mismo patrón que `DiaryScreen`.
  final Set<String> _pendingDeletes = {};

  /// Canal Realtime de `weight_logs` del usuario actual.
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    // Cuando el provider recarga tras un borrado (invalidate), limpia las ids
    // que ya no existen en el resultado. `ref.listenManual` es la API de
    // Riverpod v2 para ConsumerStatefulWidget.
    ref.listenManual<AsyncValue<List<WeightEntry>>>(
        weightHistoryProvider, (_, next) {
      next.whenData((entries) {
        if (_pendingDeletes.isEmpty) return;
        final existingIds = entries.map((e) => e.id).toSet();
        final stale =
            _pendingDeletes.where((id) => !existingIds.contains(id)).toList();
        if (stale.isEmpty || !mounted) return;
        setState(() {
          _pendingDeletes.removeAll(stale);
        });
      });
    });
    _subscribeRealtime();
  }

  @override
  void dispose() {
    final channel = _channel;
    if (channel != null) {
      unawaited(channel.unsubscribe());
    }
    // Nota (H12): basta con `unsubscribe()` del canal: cancela el backoff de
    // reconexión. NO llamar a `realtime.disconnect()` — desconecta el socket
    // del cliente entero y rompería otras suscripciones futuras.
    super.dispose();
  }

  /// Suscripción Realtime: cualquier INSERT/UPDATE/DELETE en `weight_logs`
  /// del usuario recarga los providers. Protegida con null-check del userId.
  ///
  /// NOTA DE TESTS: el Realtime NO se prueba en widget tests (conectaría un
  /// WebSocket inexistente); las pantallas se testean con overrides de
  /// providers, igual que DiaryScreen.
  void _subscribeRealtime() {
    // Bajo `flutter test` no hay servidor WebSocket: conectar dejaría timers
    // pendientes y reintentos de reconexión. En tests la UI usa overrides de
    // providers, así que el realtime no aporta nada.
    if (Platform.environment['FLUTTER_TEST'] == 'true') return;

    final client = Supabase.instance.client;
    final userId = client.auth.currentUser?.id;
    if (userId == null) return;
    try {
      _channel = client
          .channel('public:weight_logs')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'weight_logs',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: userId,
            ),
            callback: (_) {
              ref.invalidate(weightHistoryProvider);
              ref.invalidate(latestWeightProvider);
            },
          )
          .subscribe();
    } catch (_) {
      // Realtime no disponible (p. ej. entorno de tests): la UI sigue
      // funcionando con las invalidaciones manuales tras añadir/borrar.
      _channel = null;
    }
  }

  Future<void> _deleteEntry(WeightEntry entry) async {
    setState(() => _pendingDeletes.add(entry.id));
    try {
      await ref.read(weightRepositoryProvider).deleteEntry(entry.id);
      ref.invalidate(weightHistoryProvider);
      ref.invalidate(latestWeightProvider);
    } catch (_) {
      if (mounted) {
        setState(() => _pendingDeletes.remove(entry.id));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo eliminar el registro')),
        );
      }
    }
  }

  Future<void> _openAddWeightDialog() async {
    final controller = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Añadir peso'),
        content: Form(
          key: _formKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Peso (kg)',
              hintText: 'p. ej. 78,5',
            ),
            validator: _validateWeightField,
            onFieldSubmitted: (_) => _submitWeight(dialogContext, controller),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => _submitWeight(dialogContext, controller),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );

    if (saved != true || !mounted) return;

    final weightKg = double.parse(controller.text.trim().replaceAll(',', '.'));
    try {
      await ref
          .read(weightRepositoryProvider)
          .addManual(weightKg, DateTime.now());
      if (!mounted) return;
      ref.invalidate(weightHistoryProvider);
      ref.invalidate(latestWeightProvider);
    } on WeightRepoException catch (e) {
      _showError(e.message);
    } catch (_) {
      _showError('No se pudo guardar el peso');
    }
  }

  void _submitWeight(BuildContext dialogContext, TextEditingController controller) {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(dialogContext).pop(true);
  }

  String? _validateWeightField(String? value) {
    final text = value?.trim().replaceAll(',', '.') ?? '';
    final parsed = double.tryParse(text);
    if (parsed == null) return 'Ingresa un número válido';
    // Rango alineado con el CHECK de `weight_logs` (20–300 kg): un valor fuera
    // de él fallaría el INSERT en BD y el usuario vería un error genérico.
    if (parsed < 20 || parsed > 300) {
      return 'El peso debe estar entre 20 y 300 kg';
    }
    return null;
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final latestAsync = ref.watch(latestWeightProvider);
    final historyAsync = ref.watch(weightHistoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Peso')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAddWeightDialog,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Añadir peso'),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ─── Peso actual ───
            latestAsync.when(
              loading: () => const SizedBox(
                height: 140,
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) => SizedBox(
                height: 140,
                child: _buildRetry(
                  theme,
                  'No se pudo cargar el peso actual',
                  () => ref.invalidate(latestWeightProvider),
                ),
              ),
              data: (latest) => _WeightCurrentCard(latest: latest),
            ),

            // ─── Gráfica 30 días ───
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
              child: Text(
                'Evolución (últimos 30 días)',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            historyAsync.when(
              loading: () => const SizedBox(
                height: 220,
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) => SizedBox(
                height: 220,
                child: _buildRetry(
                  theme,
                  'No se pudo cargar el historial',
                  () => ref.invalidate(weightHistoryProvider),
                ),
              ),
              data: (entries) => WeightChart(entries: entries),
            ),

            // ─── Lista de registros ───
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
              child: Text(
                'Registros',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Expanded(
              child: historyAsync.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (err, _) => Center(
                  child: Text(
                    'No se pudo cargar el historial',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                data: (entries) {
                  final visible = entries
                      .where((e) => !_pendingDeletes.contains(e.id))
                      .toList();
                  if (visible.isEmpty) {
                    return Center(
                      child: Text(
                        _pendingDeletes.isNotEmpty
                            ? 'Eliminando…'
                            : 'Sin registros en los últimos 30 días',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.only(bottom: 96),
                    itemCount: visible.length,
                    itemBuilder: (context, index) => _WeightEntryTile(
                      entry: visible[index],
                      onDelete: () => _deleteEntry(visible[index]),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRetry(ThemeData theme, String message, VoidCallback onRetry) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 40,
            color: theme.colorScheme.error.withValues(alpha: 0.6),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Reintentar'),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════
// Peso actual
// ═══════════════════════════════════════════════════════

class _WeightCurrentCard extends StatelessWidget {
  const _WeightCurrentCard({required this.latest});

  final WeightEntry? latest;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (latest == null) {
      return Card(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Icon(
                Icons.monitor_weight_outlined,
                size: 36,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 8),
              Text(
                'Aún no registras peso',
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Toca el botón para añadir tu primer pesaje',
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

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Text(
              'Peso actual',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${latest!.weightKg.toStringAsFixed(1)} kg',
              style: theme.textTheme.headlineLarge?.copyWith(
                fontWeight: FontWeight.bold,
                color: AppMacroColors.resolve(context, AppColors.neonCyan),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Registrado el ${_formatDate(latest!.loggedAt)} · ${latest!.sourceLabel}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════
// Registro individual (swipe-to-delete con confirmación)
// ═══════════════════════════════════════════════════════

class _WeightEntryTile extends StatelessWidget {
  const _WeightEntryTile({required this.entry, required this.onDelete});

  final WeightEntry entry;
  final VoidCallback onDelete;

  /// Pide confirmación antes de descartar el registro (anti borrado accidental).
  Future<bool> _confirmDelete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar registro'),
        content: const Text(
          '¿Seguro que quieres eliminar este registro de peso?',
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
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: ListTile(
          leading: CircleAvatar(
            radius: 20,
            backgroundColor: AppMacroColors.resolve(context, AppColors.neonCyan)
                .withValues(alpha: 0.15),
            child: Icon(
              Icons.monitor_weight_rounded,
              color: AppMacroColors.resolve(context, AppColors.neonCyan),
              size: 20,
            ),
          ),
          title: Text(
            '${entry.weightKg.toStringAsFixed(1)} kg',
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Text(
            '${_formatDate(entry.loggedAt)} · ${entry.sourceLabel}',
            style: theme.textTheme.bodySmall,
          ),
        ),
      ),
    );
  }
}

/// Formatea una fecha como 'dd/mm/aaaa' (sin depender de intl).
String _formatDate(DateTime date) {
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  return '$day/$month/${date.year}';
}