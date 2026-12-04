import '../repositories/auth_repository.dart';

/// Cierra la sesión local del usuario (HU-GEN-02).
///
/// Avisa al servidor para que el token deje de servir (si [avisarServidor]) y
/// borra el token y los datos de sesión del almacenamiento seguro. Las rutas
/// protegidas dejan de ser accesibles en cuanto la UI observa sesión `null`.
class CerrarSesionUseCase {
  const CerrarSesionUseCase(this._repository);

  final AuthRepository _repository;

  Future<void> call({bool avisarServidor = true}) =>
      _repository.cerrarSesion(avisarServidor: avisarServidor);
}
