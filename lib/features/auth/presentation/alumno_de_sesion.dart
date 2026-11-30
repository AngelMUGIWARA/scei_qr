import '../../../dominio/rol.dart';
import 'providers/auth_provider.dart';

/// Lector del id del alumno con sesión vigente (HU-AL-03): devuelve `null` si
/// no hay sesión, si expiró o si el rol es otro.
int? Function() alumnoDeSesion(AuthProvider auth) => () {
  final sesion = auth.session;
  if (sesion == null ||
      sesion.rol != Rol.alumno ||
      !sesion.estaVigente(DateTime.now())) {
    return null;
  }
  return sesion.usuarioId;
};
