import '../../../../core/errors/app_exception.dart';
import '../../../../dominio/equipo.dart';
import '../registro_uso_resultado.dart';
import '../repositories/cola_usos_pendientes_repository.dart';
import '../repositories/usos_repository.dart';
import '../uso_pendiente.dart';

/// Id del alumno con sesión iniciada, o `null` si no hay ninguno.
typedef AlumnoActual = int? Function();

/// HU-AL-03: registra el uso intentando el envío inmediato y, si no hay
/// conexión, lo deja en una cola local persistente para reintentarlo.
class RegistrarUsoUseCase {
  RegistrarUsoUseCase(this._repository, this._cola, this._alumnoActual);

  final UsosRepository _repository;
  final ColaUsosPendientesRepository _cola;
  final AlumnoActual _alumnoActual;

  /// [idempotencyKey] identifica el registro: cada reintento debe usar la
  /// misma para que el servidor no lo duplique.
  Future<RegistroUsoResultado> call({
    required String qrToken,
    required Equipo equipo,
    required String idempotencyKey,
    DateTime? ahora,
  }) async {
    final alumnoId = _alumnoActual();
    if (alumnoId == null) {
      throw const AuthException('Tu sesión expiró. Inicia sesión de nuevo.');
    }

    try {
      final uso = await _repository.iniciarUso(
        qrToken,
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
