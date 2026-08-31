import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/api_config.dart';
import 'features/scanner/data/fatsecret_client.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: ApiConfig.supabaseUrl,
    publishableKey: ApiConfig.supabaseAnonKey,
  );

  runApp(
    const ProviderScope(
      child: AppMacros(),
    ),
  );
}

/// Acceso global al cliente de Supabase.
final supabase = Supabase.instance.client;

/// Acceso global al cliente FatSecret.
/// Usa OAuth 2.0 client_credentials para autenticación.
final fatSecret = FatSecretClient(
  clientId: ApiConfig.fatSecretClientId,
  clientSecret: ApiConfig.fatSecretClientSecret,
);
