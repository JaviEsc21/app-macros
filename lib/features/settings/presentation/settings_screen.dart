import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../main.dart';
import '../../../router.dart';
import '../../garmin/domain/garmin_providers.dart';
import '../data/export_service.dart';
import '../domain/export_providers.dart';
import '../domain/theme_provider.dart';
import 'widgets/theme_selector_sheet.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 16),
      children: [
        // ─── Header ───
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Text(
            'Ajustes',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ),

        // ─── Sección: Cuenta ───
        _SettingsSection(
          title: 'Cuenta',
          children: [
            _SettingsTile(
              icon: Icons.person_outline_rounded,
              title: 'Mi perfil',
              subtitle: 'Editar datos personales',
              onTap: () {
                context.push('/settings/profile');
              },
            ),
            _SettingsTile(
              icon: Icons.flag_outlined,
              title: 'Objetivos',
              subtitle: 'Calorías y macros objetivo',
              onTap: () {
                context.push('/settings/targets');
              },
            ),
          ],
        ),

        // ─── Sección: Apariencia ───
        _SettingsSection(
          title: 'Apariencia',
          children: [
            _ThemeTile(),
          ],
        ),

        // ─── Sección: Datos ───
        _SettingsSection(
          title: 'Datos',
          children: [
            _SettingsTile(
              icon: Icons.monitor_weight_rounded,
              title: 'Peso',
              subtitle: 'Historial y registrar peso',
              onTap: () {
                context.push('/weight');
              },
            ),
            ..._garminTile(context, ref),
            const _ExportTile(),
          ],
        ),

        // ─── Sección: Acerca de ───
        _SettingsSection(
          title: 'Acerca de',
          children: [
            _SettingsTile(
              icon: Icons.info_outline_rounded,
              title: 'Versión',
              subtitle: '1.0.0',
              onTap: () {},
            ),
          ],
        ),

        const SizedBox(height: 24),

        // ─── Logout ───
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: OutlinedButton.icon(
            onPressed: () async {
              await supabase.auth.signOut();
              if (context.mounted) {
                ref.read(authStateProvider.notifier).state =
                    AuthStatus.unauthenticated;
                context.go('/login');
              }
            },
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Cerrar sesión'),
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
              side: BorderSide(color: theme.colorScheme.error),
              minimumSize: const Size(double.infinity, 52),
            ),
          ),
        ),
      ],
    );
  }

  /// Tile dinámico de Garmin: navega a la pantalla de conexión y refleja el
  /// estado de conexión persistido (desconectado/conectado).
  List<Widget> _garminTile(BuildContext context, WidgetRef ref) {
    final isConnected =
        ref.watch(garminStatusProvider).valueOrNull ?? false;
    return [
      _SettingsTile(
        icon: Icons.link_rounded,
        title: 'Garmin',
        subtitle: isConnected ? 'Conectado' : 'Conectar dispositivo',
        onTap: () {
          context.push('/garmin');
        },
      ),
    ];
  }
}

/// Tile del tema: abre el selector y muestra la opción activa en el subtítulo.
class _ThemeTile extends ConsumerWidget {
  const _ThemeTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    return _SettingsTile(
      icon: Icons.dark_mode_outlined,
      title: 'Tema',
      subtitle: mode.label,
      onTap: () => ThemeSelectorSheet.show(context),
    );
  }
}

/// Tile "Exportar datos": pide confirmación, exporta los 3 CSV y los comparte.
class _ExportTile extends ConsumerStatefulWidget {
  const _ExportTile();

  @override
  ConsumerState<_ExportTile> createState() => _ExportTileState();
}

class _ExportTileState extends ConsumerState<_ExportTile> {
  bool _exporting = false;

  Future<void> _onExport() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Exportar datos'),
        content: const Text(
          'Se generarán 3 archivos CSV con tus datos: comidas, peso y gasto.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Exportar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _exporting = true);
    try {
      await ref.read(exportServiceProvider).exportAll();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Datos exportados')),
      );
    } on ExportException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo exportar')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo exportar')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _SettingsTile(
      icon: Icons.download_outlined,
      title: 'Exportar datos',
      subtitle: 'Descargar en CSV',
      enabled: !_exporting,
      trailing: _exporting
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : null,
      onTap: _onExport,
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
        ...children,
      ],
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.enabled = true,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: subtitle != null ? Text(subtitle!) : null,
      trailing: trailing ?? const Icon(Icons.chevron_right_rounded),
      enabled: enabled,
      onTap: enabled ? onTap : null,
    );
  }
}
