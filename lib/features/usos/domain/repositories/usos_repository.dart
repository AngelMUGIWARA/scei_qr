import '../../../../dominio/uso.dart';
import '../pagina_usos.dart';

abstract class UsosRepository {
  /// [accessToken] es el del alumno dueño del registro: no se lee de la sesión
  /// al enviar, porque la cuenta puede cambiar entre tanto.
  Future<Uso> iniciarUso(
    String qrToken, {
    required String accessToken,
    String? idempotencyKey,
  });

  /// HU-AL-04: uso con estado "ACTIVO" del alumno autenticado, o `null` si
  /// no tiene ninguno (un alumno solo puede tener uno a la vez).
  Future<Uso?> obtenerUsoActivo();

  /// HU-AL-04: finaliza el uso; el servidor asigna la fecha y hora de fin.
  Future<Uso> finalizarUso(int usoId);

  /// HU-AL-05: hasta [cantidad] registros del alumno autenticado, del más
  /// reciente al más antiguo. Con [antesDeId] continúa después de ese
  /// registro, sin importar cuántos usos nuevos haya.
  Future<PaginaUsos> obtenerMisRegistros({
    required int cantidad,
    int? antesDeId,
  });
}
