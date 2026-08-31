import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../main.dart';
import '../../../router.dart';
import '../../garmin/domain/garmin_providers.dart';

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
            _SettingsTile(
              icon: Icons.dark_mode_outlined,
              title: 'Tema',
              subtitle: 'Automático (seguir sistema)',
              onTap: () {
                // TODO: Selector de tema
              },
            ),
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
            _SettingsTile(
              icon: Icons.download_outlined,
              title: 'Exportar datos',
              subtitle: 'Descargar en CSV',
              onTap: () {
                // TODO: Export functionality
              },
            ),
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
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: subtitle != null ? Text(subtitle!) : null,
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}
