/// Estado de la conexión Garmin desde la perspectiva de la UI.
///
/// - [unknown]: aún no se ha consultado el estado (carga inicial).
/// - [disconnected]: el usuario no tiene `garmin_user_id` en su perfil.
/// - [connecting]: el flujo de OAuth está en curso (token exchange en la Edge
///   Function / navegador abierto).
/// - [connected]: el usuario tiene `garmin_user_id` y la conexión está activa.
/// - [error]: hubo un fallo; [message] da detalle al usuario en español.
sealed class GarminConnectionState {
  const GarminConnectionState();
}

class GarminConnectionUnknown extends GarminConnectionState {
  const GarminConnectionUnknown();
}

class GarminConnectionDisconnected extends GarminConnectionState {
  const GarminConnectionDisconnected();
}

class GarminConnectionConnecting extends GarminConnectionState {
  const GarminConnectionConnecting();
}

class GarminConnectionConnected extends GarminConnectionState {
  const GarminConnectionConnected({required this.garminUserId});
  final String garminUserId;
}

class GarminConnectionError extends GarminConnectionState {
  const GarminConnectionError(this.message);
  final String message;
}
