import 'package:shared_preferences/shared_preferences.dart';

import '../domain/notificaciones_repository.dart';

class PermisoNotificacionesLocal implements PermisoNotificaciones {
  const PermisoNotificacionesLocal();

  static const _clave = 'notificaciones_permiso_pedido';

  @override
  Future<bool> yaSePidio() async =>
      (await SharedPreferences.getInstance()).getBool(_clave) ?? false;

  @override
  Future<void> marcarPedido() async =>
      (await SharedPreferences.getInstance()).setBool(_clave, true);
}
