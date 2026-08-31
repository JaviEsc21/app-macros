import 'package:flutter/material.dart';

/// Modo de tema de la aplicación (tres opciones).
///
/// El valor persistido (si existe) se guarda como `name` en
/// `SharedPreferences`. El default (sin preferencia guardada o con valor
/// corrupto) es [AppThemeMode.dark] para que la app arranque exactamente
/// igual que antes de existir el selector (hoy se forzaba `ThemeMode.dark`).
enum AppThemeMode {
  system('Seguir sistema', ThemeMode.system),
  light('Claro', ThemeMode.light),
  dark('Oscuro', ThemeMode.dark);

  const AppThemeMode(this.label, this.materialMode);
  final String label;
  final ThemeMode materialMode;

  static AppThemeMode fromName(String? name) {
    if (name == null) return AppThemeMode.dark;
    return AppThemeMode.values.firstWhere(
      (m) => m.name == name,
      orElse: () => AppThemeMode.dark,
    );
  }
}
