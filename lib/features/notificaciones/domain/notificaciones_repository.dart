/// HU-AL-09 y HU-ST-08: qué teléfono recibe los avisos de la cuenta.
abstract class NotificacionesRepository {
  /// Este teléfono recibe los avisos de la sesión actual.
  Future<void> registrar(String tokenTelefono);
}

/// Se pide una sola vez por instalación; si se niega, no se insiste.
abstract class PermisoNotificaciones {
  Future<bool> yaSePidio();
  Future<void> marcarPedido();
}
