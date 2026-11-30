import '../../../../core/errors/app_exception.dart';
import '../../../../dominio/equipo.dart';
import '../../../../dominio/sesion.dart';
import '../registro_uso_resultado.dart';
import '../repositories/cola_usos_pendientes_repository.dart';
import '../repositories/usos_repository.dart';
import '../uso_pendiente.dart';

/// Sesión vigente del alumno, o `null` si no hay ninguna. El id y el token se
/// toman siempre de una misma lectura para que no puedan ser de cuentas
/// distintas.
typedef SesionAlumnoActual = Sesion? Function();

/// HU-AL-03: registra el uso intentando el envío inmediato y, si no hay
/// conexión, lo deja en una cola local persistente para reintentarlo.
class RegistrarUsoUseCase {
  RegistrarUsoUseCase(this._repository, this._cola, this._sesionActual);

  final UsosRepository _repository;
  final ColaUsosPendientesRepository _cola;
  final SesionAlumnoActual _sesionActual;

  int? get alumnoActual => _sesionActual()?.usuarioId;

  /// [idempotencyKey] identifica el registro: cada reintento debe usar la
  /// misma para que el servidor no lo duplique. [alumnoId] es quien lo inició:
  /// si la cuenta cambió, no se envía.
  Future<RegistroUsoResultado> call({
    required String qrToken,
    required Equipo equipo,
    required String idempotencyKey,
    required int? alumnoId,
    DateTime? ahora,
  }) async {
    final sesion = _sesionActual();
    if (sesion == null || alumnoId == null || sesion.usuarioId != alumnoId) {
      throw const AuthException('Tu sesión expiró. Inicia sesión de nuevo.');
    }

    try {
      final uso = await _repository.iniciarUso(
        qrToken,
        accessToken: sesion.token,
        idempotencyKey: idempotencyKey,
      );
      await _cola.eliminar(idempotencyKey);
      return RegistroUsoResultado.registrado(uso);
    } on NetworkException {
      await _cola.guardar(
        UsoPendiente.desdeEquipo(
          idempotencyKey: idempotencyKey,
          alumnoId: alumnoId,
          qrToken: qrToken,
          equipo: equipo,
          creadoEn: ahora ?? DateTime.now(),
        ),
      );
      return const RegistroUsoResultado.pendiente();
    } on ServerException {
      rethrow;
    } on AuthException {
      rethrow;
    } on AppException {
      // 400/403/404/409/422: el servidor rechazó el registro; si venía de la
      // cola ya no tiene caso reenviarlo.
      await _cola.eliminar(idempotencyKey);
      rethrow;
    }
  }
}
