import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/garmin_oauth_service.dart';
import '../domain/garmin_connection_state.dart';
import '../domain/garmin_providers.dart';

/// Pantalla de conexión con Garmin (tarea 5.4).
///
/// Muestra el estado de conexión (Desconectado / Conectando / Conectado / Error)
/// con un botón "Conectar con Garmin" que lanza el navegador del sistema con el
/// flujo OAuth2+PKCE, y un deep-link handler (`app_links`) que captura el
/// callback `appmacros://garmin/callback?code=...&state=...`.
class GarminConnectScreen extends ConsumerStatefulWidget {
  const GarminConnectScreen({super.key});

  @override
  ConsumerState<GarminConnectScreen> createState() => _GarminConnectScreenState();
}

class _GarminConnectScreenState extends ConsumerState<GarminConnectScreen> {
  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _linkSub;

  @override
  void initState() {
    super.initState();
    _listenForDeepLink();
  }

  @override
  void dispose() {
    _linkSub?.cancel();
    super.dispose();
  }

  void _listenForDeepLink() {
    _linkSub = _appLinks.uriLinkStream.listen(_handleDeepLink);
    // Cold start (H6): Android puede matar la app mientras el navegador muestra
    // la autorización; al volver, el intent del callback se entrega como link
    // INICIAL (`getInitialAppLink`), no como evento del stream. Sin esto, el
    // código OAuth de un solo uso se perdería y el usuario debería reconectar.
    unawaited(_consumeInitialLink());
  }

  Future<void> _consumeInitialLink() async {
    try {
      // app_links 6.4.x: el initial link se lee con getInitialLink() (Uri?).
      final initial = await _appLinks.getInitialLink();
      if (initial != null) _handleDeepLink(initial);
    } catch (_) {
      // Sin link inicial (caso normal): no hay nada que consumir.
    }
  }

  void _handleDeepLink(Uri uri) {
    // H9: valida el path completo del callback (anti-ruido: solo se responde a
    // `appmacros://garmin/callback`, no a cualquier path del host).
    if (uri.scheme == 'appmacros' &&
        uri.host == 'garmin' &&
        uri.path == '/callback') {
      _handleCallback(uri);
    }
  }

  Future<void> _handleCallback(Uri uri) async {
    final service = ref.read(garminOAuthServiceProvider);
    final code = uri.queryParameters['code'] ?? '';
    final state = uri.queryParameters['state'] ?? '';

    ref.read(garminConnectionStateProvider.notifier).state =
        const GarminConnectionConnecting();

    final expectedState =
        await service.readPersistedState(); // validación anti-CSRF
    final result = await service.exchangeCode(
      code: code,
      state: state,
      expectedState: expectedState ?? '',
    );

    if (!mounted) return;

    switch (result) {
      case GarminExchangeOk():
        ref.invalidate(garminStatusProvider);
        ref.read(garminConnectionStateProvider.notifier).state =
            GarminConnectionConnected(garminUserId: result.garminUserId);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Conectado a Garmin')),
        );
      case GarminExchangeError():
        ref.read(garminConnectionStateProvider.notifier).state =
            GarminConnectionError(result.message);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result.message)),
        );
    }
  }

  Future<void> _connect() async {
    final service = ref.read(garminOAuthServiceProvider);
    ref.read(garminConnectionStateProvider.notifier).state =
        const GarminConnectionConnecting();
    try {
      await service.launchGarminAuth();
      // El estado final lo decide el callback del deep link.
    } on GarminOAuthException catch (e) {
      if (!mounted) return;
      ref.read(garminConnectionStateProvider.notifier).state =
          GarminConnectionError(e.message);
    }
  }

  Future<void> _disconnect() async {
    final service = ref.read(garminOAuthServiceProvider);
    try {
      await service.disconnect();
      // H8: comprobar `mounted` ANTES de usar `ref`/`context` tras el await.
      if (!mounted) return;
      ref.invalidate(garminStatusProvider);
      ref.read(garminConnectionStateProvider.notifier).state =
          const GarminConnectionDisconnected();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Garmin desconectado')),
      );
    } catch (_) {
      if (!mounted) return;
      ref.read(garminConnectionStateProvider.notifier).state =
          const GarminConnectionError('No se pudo desconectar. Inténtalo de nuevo.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(garminStatusProvider);
    final connectionState = ref.watch(garminConnectionStateProvider);
    final theme = Theme.of(context);

    // Estado efectivo para la UI: prioriza el estado transitorio si lo hay;
    // si no, el estado persistido (garmin_status) decide conectado/desconectado.
    final bool isConnected = switch (connectionState) {
      GarminConnectionConnected() => true,
      GarminConnectionDisconnected() => false,
      GarminConnectionUnknown() => status.valueOrNull ?? false,
      GarminConnectionConnecting() => false,
      GarminConnectionError() => false,
    };
    final bool isLoading = status.isLoading;

    return Scaffold(
      appBar: AppBar(title: const Text('Garmin')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (connectionState is GarminConnectionError) ...[
            Card(
              color: theme.colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  connectionState.message,
                  style: TextStyle(color: theme.colorScheme.onErrorContainer),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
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
                        isConnected ? 'Conectado' : 'Desconectado',
                        style: theme.textTheme.titleMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isConnected
                        ? 'Tu peso se sincronizará automáticamente desde Garmin Connect.'
                        : 'Conecta tu cuenta de Garmin para sincronizar tu peso automáticamente.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          if (isLoading && connectionState is GarminConnectionUnknown)
            const Center(child: CircularProgressIndicator())
          else if (isConnected)
            OutlinedButton.icon(
              onPressed: _disconnect,
              icon: const Icon(Icons.link_off_rounded),
              label: const Text('Desconectar'),
              style: OutlinedButton.styleFrom(
                foregroundColor: theme.colorScheme.error,
                side: BorderSide(color: theme.colorScheme.error),
                minimumSize: const Size(double.infinity, 52),
              ),
            )
          else
            FilledButton.icon(
              onPressed: _connect,
              icon: const Icon(Icons.link_rounded),
              label: Text(
                connectionState is GarminConnectionConnecting
                    ? 'Conectando...'
                    : 'Conectar con Garmin',
              ),
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 52),
              ),
            ),
          const SizedBox(height: 24),
          Text(
            'Al conectar, se abrirá tu navegador para autorizar a App Macros '
            'en Garmin. Después de autorizar volverás a esta pantalla.',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.hintColor),
          ),
        ],
      ),
    );
  }
}
