import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/garmin_personal_api_service.dart';
import '../domain/garmin_connection_state.dart';
import '../domain/garmin_providers.dart';
import '../../weight/domain/weight_providers.dart';

/// Configura la API Personal oficial y permite importar pesajes manualmente.
class GarminConnectScreen extends ConsumerStatefulWidget {
  const GarminConnectScreen({super.key});

  @override
  ConsumerState<GarminConnectScreen> createState() =>
      _GarminConnectScreenState();
}

class _GarminConnectScreenState extends ConsumerState<GarminConnectScreen> {
  final _keyController = TextEditingController();
  bool _busy = false;
  bool _obscureKey = true;
  String? _message;
  bool _messageIsError = false;

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _saveKey() async {
    setState(() {
      _busy = true;
      _message = null;
      _messageIsError = false;
    });
    try {
      await ref
          .read(garminPersonalApiServiceProvider)
          .saveApiKey(_keyController.text);
      if (!mounted) return;
      _keyController.clear();
      ref.invalidate(garminStatusProvider);
      ref.read(garminConnectionStateProvider.notifier).state =
          const GarminConnectionConnected(garminUserId: 'personal');
      setState(() {
        _message = 'Clave guardada de forma segura en este dispositivo.';
      });
    } on GarminPersonalApiException catch (error) {
      if (mounted) {
        setState(() {
          _message = error.message;
          _messageIsError = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _message = 'No se pudo guardar la clave.';
          _messageIsError = true;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _sync() async {
    setState(() {
      _busy = true;
      _message = null;
      _messageIsError = false;
    });
    try {
      final result = await ref
          .read(garminPersonalApiServiceProvider)
          .syncWeight();
      if (!mounted) return;
      ref.invalidate(weightHistoryProvider);
      ref.invalidate(latestWeightProvider);
      setState(() {
        _message = _syncMessage(result);
        _messageIsError = result.failed > 0;
      });
    } on GarminPersonalApiException catch (error) {
      if (mounted) {
        setState(() {
          _message = error.message;
          _messageIsError = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _message = 'No se pudo completar la sincronización.';
          _messageIsError = true;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  String _syncMessage(GarminWeightSyncResult result) {
    final parts = <String>['${result.imported} pesajes importados'];
    if (result.skipped > 0) {
      parts.add('${result.skipped} ignorados por datos incompletos');
    }
    if (result.failed > 0) {
      parts.add('${result.failed} no se pudieron guardar');
    }
    return 'Sincronización terminada: ${parts.join(', ')}.';
  }

  Future<void> _disconnect() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await ref.read(garminPersonalApiServiceProvider).disconnect();
      if (!mounted) return;
      ref.invalidate(garminStatusProvider);
      ref.read(garminConnectionStateProvider.notifier).state =
          const GarminConnectionDisconnected();
      setState(() {
        _message = 'Clave eliminada de este dispositivo.';
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _message = 'No se pudo eliminar la clave.';
          _messageIsError = true;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(garminStatusProvider);
    final isConnected = status.valueOrNull ?? false;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Garmin')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isConnected
                            ? Icons.check_circle_rounded
                            : Icons.link_off_rounded,
                        color: isConnected
                            ? theme.colorScheme.primary
                            : theme.hintColor,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        isConnected ? 'Clave configurada' : 'Sin configurar',
                        style: theme.textTheme.titleMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Esta app usa la API Personal oficial de Garmin para leer tus propios pesajes. La clave se guarda únicamente en el almacenamiento seguro de este teléfono.',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text('Clave personal de Garmin', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          TextField(
            controller: _keyController,
            obscureText: _obscureKey,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              hintText: isConnected
                  ? 'Ingresa otra clave para reemplazarla'
                  : 'Pega aquí tu clave personal',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: _obscureKey ? 'Mostrar clave' : 'Ocultar clave',
                onPressed: () => setState(() => _obscureKey = !_obscureKey),
                icon: Icon(
                  _obscureKey ? Icons.visibility : Icons.visibility_off,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Créala en Garmin Connect Web → Configuración → Personal API Key. Garmin solo la muestra una vez.',
            style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy ? null : _saveKey,
            icon: const Icon(Icons.lock_outline),
            label: const Text('Guardar clave'),
          ),
          if (isConnected) ...[
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _busy ? null : _sync,
              icon: const Icon(Icons.sync),
              label: const Text('Sincronizar peso'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _busy ? null : _disconnect,
              icon: const Icon(Icons.link_off),
              label: const Text('Eliminar clave guardada'),
            ),
          ],
          if (_busy) ...[
            const SizedBox(height: 18),
            const Center(child: CircularProgressIndicator()),
          ],
          if (_message != null) ...[
            const SizedBox(height: 18),
            Text(
              _message!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: _messageIsError
                    ? theme.colorScheme.error
                    : theme.colorScheme.primary,
              ),
            ),
          ],
          const SizedBox(height: 24),
          Text(
            'La sincronización consulta hasta 52 semanas de historial. Los pesajes importados no se duplican al repetirla.',
            style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
          ),
        ],
      ),
    );
  }
}
