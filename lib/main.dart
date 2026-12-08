import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/api_config.dart';
import 'features/scanner/data/fatsecret_client.dart';
import 'features/settings/domain/theme_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: ApiConfig.supabaseUrl,
    publishableKey: ApiConfig.supabaseAnonKey,
  );

  // Precargamos la preferencia de tema ANTES del primer frame para que la app
  // arranque mostrando el tema guardado (evita el flash oscuro→claro y el race
  // entre el load asíncrono y un posible setTheme temprano).
  final prefs = await SharedPreferences.getInstance();

  runApp(
    ProviderScope(
      overrides: [
        themeModeProvider.overrideWith((ref) {
          final notifier = ThemeModeNotifier();
          notifier.load(prefs);
          return notifier;
        }),
      ],
      child: const AppMacros(),
    ),
  );
}

/// Acceso global al cliente de Supabase.
final supabase = Supabase.instance.client;

/// Acceso global al cliente FatSecret.
/// Usa OAuth 2.0 client_credentials para autenticación. `null` si se compiló
/// sin las claves (ver `secrets.example.json`).
final FatSecretClient? fatSecret = ApiConfig.hasFatSecret
    ? FatSecretClient(
        clientId: ApiConfig.fatSecretClientId,
        clientSecret: ApiConfig.fatSecretClientSecret,
      )
    : null;
