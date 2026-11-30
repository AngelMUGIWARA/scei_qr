import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/idempotency_key.dart';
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

/// HU-AL-03: registra el uso guardándolo primero, con su clave de idempotencia,
/// en la cola local persistente. Solo sale de ella cuando el servidor responde
/// de forma definitiva, así que si la app se cierra a mitad del envío la clave
/// se conserva y el servidor puede reconocer el reintento.
class RegistrarUsoUseCase {
  RegistrarUsoUseCase(this._repository, this._cola, this._sesionActual);

  final UsosRepository _repository;
  final ColaUsosPendientesRepository _cola;
  final SesionAlumnoActual _sesionActual;

  int? get alumnoActual => _sesionActual()?.usuarioId;

  /// Registro que hay que enviar para [qrToken]: el que [alumnoId] dejó sin
  /// respuesta o, si no hay, uno nuevo. No lo guarda ni lo envía.
  Future<UsoPendiente> preparar({
    required String qrToken,
    required Equipo equipo,
    required int? alumnoId,
    DateTime? ahora,
  }) async {
    if (alumnoId == null) throw _sesionExpirada;
    _sesionDe(alumnoId);

    return _resolver(
      UsoPendiente.desdeEquipo(
        idempotencyKey: generarIdempotencyKey(),
        alumnoId: alumnoId,
        qrToken: qrToken,
        equipo: equipo,
        creadoEn: ahora ?? DateTime.now(),
      ),
    );
  }

  /// Guarda [pendiente] y lo envía. Cada reintento debe pasar el mismo. Si la
  /// cuenta ya no es la de su dueño, no se envía.
  Future<RegistroUsoResultado> call(UsoPendiente pendiente) async {
    final caducadas = <String>{};
    var actual = pendiente;

    while (true) {
      await _asegurarGuardado(actual);
      final uso = await _enviar(actual);
      if (uso == null) return RegistroUsoResultado.pendiente(actual);

      await _quitar(actual.idempotencyKey);
      if (uso.estaActivo) return RegistroUsoResultado.registrado(uso);

      // La clave era de un uso anterior ya finalizado que no se pudo borrar
      // de la cola: lo que el alumno pide ahora es un uso nuevo.
      caducadas.add(actual.idempotencyKey);
      actual = await _resolver(
        actual.copyWith(
          idempotencyKey: generarIdempotencyKey(),
          creadoEn: DateTime.now(),
          intentos: 0,
        ),
        excepto: caducadas,
      );
    }
  }

  /// El alumno ya vio en pantalla por qué se rechazó [pendiente].
  Future<void> avisoMostrado(UsoPendiente pendiente) async {
    try {
      await _cola.olvidarRechazos([pendiente.idempotencyKey]);
    } on PersistenciaException {
      // El aviso también se verá en el inicio.
    }
  }

  /// Devuelve `null` si no hubo conexión: el registro queda en la cola.
  Future<Uso?> _enviar(UsoPendiente pendiente) async {
    final sesion = _sesionDe(pendiente.alumnoId);
    try {
      return await _repository.iniciarUso(
        pendiente.qrToken,
        accessToken: sesion.token,
        idempotencyKey: pendiente.idempotencyKey,
      );
    } on NetworkException {
      return null;
    } on ServerException {
      // Pudo haberse registrado: se conserva la clave para el reintento.
      rethrow;
    } on AuthException {
      rethrow;
    } on AppException catch (error) {
      // 400/403/404/409/422: el servidor lo rechazó; no tiene caso reenviarlo.
      await _rechazar(pendiente, error.message);
      rethrow;
    }
  }

  Future<UsoPendiente> _resolver(
    UsoPendiente nuevo, {
    Set<String> excepto = const {},
  }) async {
    final guardados = await _cola.listar(alumnoId: nuevo.alumnoId);
    for (final item in guardados) {
      if (item.qrToken == nuevo.qrToken &&
          !excepto.contains(item.idempotencyKey)) {
        return item;
      }
    }
    return nuevo;
  }

  Future<void> _asegurarGuardado(UsoPendiente pendiente) async {
    final guardados = await _cola.listar(alumnoId: pendiente.alumnoId);
    if (guardados.any(
      (item) => item.idempotencyKey == pendiente.idempotencyKey,
    )) {
      return;
    }

    try {
      await _cola.guardar(pendiente);
    } on PersistenciaException {
      throw const PersistenciaException(
        'No se pudo guardar tu registro en este dispositivo, así que no se '
        'envió. Inténtalo de nuevo.',
      );
    }
  }

  Sesion _sesionDe(int alumnoId) {
    final sesion = _sesionActual();
    if (sesion == null || sesion.usuarioId != alumnoId) throw _sesionExpirada;
    return sesion;
  }

  /// El aviso se guarda hasta que el alumno lo vea, en esta pantalla o en el
  /// inicio.
  Future<void> _rechazar(UsoPendiente pendiente, String motivo) async {
    try {
      await _cola.rechazar(pendiente, motivo);
    } on PersistenciaException {
      // Sigue en la cola: se reenviará y el servidor volverá a responder.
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

  static const _sesionExpirada = AuthException(
    'Tu sesión expiró. Inicia sesión de nuevo.',
  );
}
