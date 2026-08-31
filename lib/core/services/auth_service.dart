import 'package:supabase_flutter/supabase_flutter.dart';
import '../../main.dart';

/// Servicio de autenticación que envuelve Supabase Auth.
/// Todos los métodos son Future-based para manejo correcto de errores.
class AuthService {
  /// Usuario actual (null si no hay sesión).
  User? get currentUser => supabase.auth.currentUser;

  /// Stream de cambios de estado de auth.
  Stream<AuthState> get authStateChanges => supabase.auth.onAuthStateChange;

  /// Registrar cuenta nueva.
  /// Retorna el User si es exitoso, lanza excepción si falla.
  Future<User> signUp({
    required String email,
    required String password,
    String? fullName,
  }) async {
    final response = await supabase.auth.signUp(
      email: email,
      password: password,
      data: {
        if (fullName != null) 'full_name': fullName,
      },
    );

    if (response.user == null) {
      throw Exception('No se pudo crear la cuenta');
    }
    return response.user!;
  }

  /// Iniciar sesión.
  Future<User> signIn({
    required String email,
    required String password,
  }) async {
    final response = await supabase.auth.signInWithPassword(
      email: email,
      password: password,
    );

    if (response.user == null) {
      throw Exception('Credenciales inválidas');
    }
    return response.user!;
  }

  /// Cerrar sesión.
  Future<void> signOut() async {
    await supabase.auth.signOut();
  }

  /// Enviar email de recuperación de contraseña.
  Future<void> resetPassword(String email) async {
    await supabase.auth.resetPasswordForEmail(
      email,
      redirectTo: 'io.supabase.app-macros://reset-callback',
    );
  }

  /// Verificar si hay una sesión activa.
  bool get isAuthenticated => currentUser != null;
}
