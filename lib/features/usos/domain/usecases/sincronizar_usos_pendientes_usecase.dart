import '../../../../core/errors/app_exception.dart';
import '../repositories/cola_usos_pendientes_repository.dart';
import '../repositories/usos_repository.dart';
import '../resultado_sincronizacion.dart';
import '../uso_pendiente.dart';
import 'registrar_uso_usecase.dart';

/// HU-AL-03: reenvía los registros de uso que quedaron pendientes por falta
/// de conexión. Solo envía los del alumno con sesión iniciada, y con su propio
/// token: el servidor asigna el uso al dueño del token.
class SincronizarUsosPendientesUseCase {
  SincronizarUsosPendientesUseCase(
    this._repository,
    this._cola,
    this._sesionActual,
  );

  final UsosRepository _repository;
  final ColaUsosPendientesRepository _cola;
  final SesionAlumnoActual _sesionActual;

  Future<ResultadoSincronizacion> call() async {
    final alumnoId = _sesionActual()?.usuarioId;
    if (alumnoId == null) {
      return const ResultadoSincronizacion(interrumpido: true);
    }

    final pendientes = await _cola.listar(alumnoId: alumnoId);
    final descartados = <UsoDescartado>[];
    final confirmados = <UsoConfirmado>[];
    var fallidos = 0;
    var interrumpido = false;
    var sinConexion = false;

    for (final pendiente in pendientes) {
      // La sesión pudo cambiar mientras se enviaba el anterior. El token sale
      // de la misma lectura que se valida.
      final sesion = _sesionActual();
      if (sesion == null || sesion.usuarioId != pendiente.alumnoId) {
        interrumpido = true;
        break;
      }

      try {
        final uso = await _repository.iniciarUso(
          pendiente.qrToken,
          accessToken: sesion.token,
          idempotencyKey: pendiente.idempotencyKey,
        );
        await _quitar(pendiente);
        confirmados.add(UsoConfirmado(pendiente: pendiente, uso: uso));
      } on NetworkException {
        // Sin conexión: se conserva la cola y se reintenta al reconectar.
        interrumpido = true;
        sinConexion = true;
        break;
      } on AuthException {
        // Sin sesión válida no se puede sincronizar; se reintenta más tarde.
        interrumpido = true;
        break;
      } on ServerException {
        fallidos++;
        await _guardarIntento(pendiente);
      } on AppException catch (error) {
        // 400/403/404/409/422: rechazo definitivo. Un 409 nunca es "ya estaba
        // registrado": con la misma clave el servidor devuelve ese uso.
        if (await _rechazar(pendiente, error.message)) {
          descartados.add(
            UsoDescartado(pendiente: pendiente, motivo: error.message),
          );
        } else {
          // Sigue en la cola y se reenviará: no se anuncia como descartado.
          fallidos++;
        }
      } catch (_) {
        fallidos++;
        await _guardarIntento(pendiente);
      }
    }

    return ResultadoSincronizacion(
      confirmados: confirmados,
      fallidos: fallidos,
      descartados: descartados,
      interrumpido: interrumpido,
      sinConexion: sinConexion,
    );
  }

  Future<void> _quitar(UsoPendiente pendiente) async {
    try {
      await _cola.eliminar(pendiente.idempotencyKey);
    } on PersistenciaException {
      // Sigue en la cola; al reenviarlo, la clave evita que se duplique.
    }
  }

  /// Cambia el pendiente por su aviso, que se conserva hasta que el alumno lo
  /// vea. `false` si no se pudo escribir en el dispositivo.
  Future<bool> _rechazar(UsoPendiente pendiente, String motivo) async {
    try {
      await _cola.rechazar(pendiente, motivo);
      return true;
    } on PersistenciaException {
      return false;
    }
  }

  Future<void> _guardarIntento(UsoPendiente pendiente) async {
    try {
      await _cola.guardar(
        pendiente.copyWith(intentos: pendiente.intentos + 1),
      );
    } on PersistenciaException {
      // Solo se pierde el contador: el pendiente sigue guardado.
    }
  }
}
