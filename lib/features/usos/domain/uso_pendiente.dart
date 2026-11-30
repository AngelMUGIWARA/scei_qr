import '../../../../dominio/equipo.dart';

/// Registro de uso que el backend todavía no confirma ni rechaza (HU-AL-03:
/// registro sin conexión y reintentos).
class UsoPendiente {
  const UsoPendiente({
    required this.idempotencyKey,
    required this.alumnoId,
    required this.qrToken,
    required this.equipoId,
    required this.equipoIdentificador,
    required this.creadoEn,
    this.intentos = 0,
  });

  factory UsoPendiente.desdeEquipo({
    required String idempotencyKey,
    required int alumnoId,
    required String qrToken,
    required Equipo equipo,
    required DateTime creadoEn,
  }) {
    return UsoPendiente(
      idempotencyKey: idempotencyKey,
      alumnoId: alumnoId,
      qrToken: qrToken,
      equipoId: equipo.id,
      equipoIdentificador: equipo.identificador,
      creadoEn: creadoEn,
    );
  }

  /// Clave estable del registro; se reutiliza en cada reintento.
  final String idempotencyKey;

  /// Alumno que hizo el registro. En un dispositivo compartido solo se
  /// sincroniza con su propia sesión.
  final int alumnoId;

  /// Token del QR escaneado, necesario para registrar el uso.
  final String qrToken;

  /// Datos del equipo para mostrarlo al alumno mientras está pendiente.
  final int equipoId;
  final String equipoIdentificador;

  /// Momento en que se intentó registrar por primera vez.
  final DateTime creadoEn;

  /// Número de intentos fallidos de sincronización.
  final int intentos;

  UsoPendiente copyWith({
    String? idempotencyKey,
    DateTime? creadoEn,
    int? intentos,
  }) {
    return UsoPendiente(
      idempotencyKey: idempotencyKey ?? this.idempotencyKey,
      alumnoId: alumnoId,
      qrToken: qrToken,
      equipoId: equipoId,
      equipoIdentificador: equipoIdentificador,
      creadoEn: creadoEn ?? this.creadoEn,
      intentos: intentos ?? this.intentos,
    );
  }
}
