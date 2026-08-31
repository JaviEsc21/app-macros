import 'package:permission_handler/permission_handler.dart';

/// Referencia a la función top-level `openAppSettings()` de permission_handler
/// guardada como closure para evitar colisión de nombres con el método homónimo
/// de la clase [PermissionService].
final Future<bool> Function() _openSystemAppSettings = openAppSettings;

/// Servicio para solicitar y verificar permisos de cámara.
class PermissionService {
  /// Solicita permiso de cámara al usuario.
  /// Retorna `true` si el permiso fue otorgado.
  Future<bool> requestCameraPermission() async {
    final status = await Permission.camera.status;

    if (status.isGranted) return true;

    if (status.isPermanentlyDenied) return false;

    final result = await Permission.camera.request();
    return result.isGranted;
  }

  /// Verifica si el permiso de cámara está otorgado sin solicitarlo.
  Future<bool> isCameraPermissionGranted() async {
    final status = await Permission.camera.status;
    return status.isGranted;
  }

  /// Abre la configuración de la app para que el usuario gestione permisos
  /// manualmente cuando fue denegado permanentemente.
  Future<void> openAppSettings() async {
    await _openSystemAppSettings();
  }
}
