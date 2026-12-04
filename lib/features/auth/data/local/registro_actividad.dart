import 'package:shared_preferences/shared_preferences.dart';

/// HU-GEN-02: última vez que se usó la app con sesión. Sirve para cerrar la
/// sesión por inactividad aunque el sistema haya cerrado la app en segundo
/// plano.
abstract class RegistroActividad {
  Future<DateTime?> leer();
  Future<void> guardar(DateTime momento);
}

class RegistroActividadLocal implements RegistroActividad {
  const RegistroActividadLocal();

  static const _clave = 'sesion_ultima_actividad';

  @override
  Future<DateTime?> leer() async {
    final ms = (await SharedPreferences.getInstance()).getInt(_clave);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  @override
  Future<void> guardar(DateTime momento) async =>
      (await SharedPreferences.getInstance()).setInt(
        _clave,
        momento.millisecondsSinceEpoch,
      );
}
