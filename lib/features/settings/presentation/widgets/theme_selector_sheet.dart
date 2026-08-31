import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/app_theme_mode.dart';
import '../../domain/theme_provider.dart';

/// Icono representativo de cada modo para el selector.
IconData _iconFor(AppThemeMode mode) => switch (mode) {
      AppThemeMode.system => Icons.brightness_auto_rounded,
      AppThemeMode.light => Icons.light_mode_rounded,
      AppThemeMode.dark => Icons.dark_mode_rounded,
    };

/// Hoja modal para elegir el tema de la app (3 opciones).
///
/// Reacciona a `themeModeProvider`: la opción activa aparece marcada. Al tocar
/// una opción aplica el cambio al instante (vía `setTheme`) y cierra la hoja.
class ThemeSelectorSheet extends ConsumerWidget {
  const ThemeSelectorSheet({super.key});

  /// Abre la hoja como `showModalBottomSheet` (estilo del proyecto).
  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (_) => const ThemeSelectorSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(themeModeProvider);

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
            child: Text(
              'Tema',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
          ),
          for (final mode in AppThemeMode.values)
            ListTile(
              leading: Icon(_iconFor(mode)),
              title: Text(mode.label),
              trailing: mode == current
                  ? Icon(
                      Icons.check_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    )
                  : null,
              onTap: () async {
                try {
                  await ref.read(themeModeProvider.notifier).setTheme(mode);
                } catch (_) {
                  // La preferencia ya se aplicó en memoria (state); si falla la
                  // persistencia cerramos igual: no bloqueamos al usuario.
                } finally {
                  if (context.mounted) Navigator.of(context).pop();
                }
              },
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
