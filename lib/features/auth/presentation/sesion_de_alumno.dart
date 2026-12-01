import '../../../dominio/rol.dart';
import '../../../dominio/sesion.dart';
import 'providers/auth_provider.dart';

/// Lector de la sesión vigente del alumno (HU-AL-03): devuelve `null` si no
/// hay sesión, si expiró o si el rol es otro.
Sesion? Function() sesionDeAlumno(AuthProvider auth) => () {
  final sesion = auth.session;
  if (sesion == null ||
      sesion.rol != Rol.alumno ||
      !sesion.estaVigente(DateTime.now())) {
    return null;
  }
  return sesion;
};
