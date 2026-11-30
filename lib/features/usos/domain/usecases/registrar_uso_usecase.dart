import '../../../../core/errors/app_exception.dart';
import '../../../../dominio/equipo.dart';
import '../../../../dominio/sesion.dart';
import '../../../../dominio/uso.dart';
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

    final Uso uso;
    try {
      uso = await _repository.iniciarUso(
        qrToken,
        accessToken: sesion.token,
        idempotencyKey: idempotencyKey,
      );
    } on NetworkException {
      await _encolar(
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
      await _quitar(idempotencyKey);
      rethrow;
    }

    await _quitar(idempotencyKey);
    return RegistroUsoResultado.registrado(uso);
  }

  Future<void> _encolar(UsoPendiente pendiente) async {
    try {
      await _cola.guardar(pendiente);
    } on PersistenciaException {
      // Un reintento puede encontrarlo ya guardado por el primer intento.
      final guardados = await _cola.listar(alumnoId: pendiente.alumnoId);
      if (guardados.any(
        (item) => item.idempotencyKey == pendiente.idempotencyKey,
      )) {
        return;
      }
      throw const PersistenciaException(
        'No hay conexión y no se pudo guardar tu registro en este '
        'dispositivo. Inténtalo de nuevo.',
      );
    }
  }

  Future<void> _quitar(String idempotencyKey) async {
    try {
      await _cola.eliminar(idempotencyKey);
    } on PersistenciaException {
      // No cambia lo que respondió el servidor: si se reenvía, la clave evita
      // duplicarlo.
    }
  }
}
