import '../../domain/uso_pendiente.dart';

class UsoPendienteModel {
  const UsoPendienteModel({
    required this.idempotencyKey,
    required this.alumnoId,
    required this.qrToken,
    required this.equipoId,
    required this.equipoIdentificador,
    required this.creadoEn,
    required this.intentos,
    this.motivoRechazo,
  });

  factory UsoPendienteModel.fromEntity(
    UsoPendiente pendiente, {
    String? motivoRechazo,
  }) {
    return UsoPendienteModel(
      idempotencyKey: pendiente.idempotencyKey,
      alumnoId: pendiente.alumnoId,
      qrToken: pendiente.qrToken,
      equipoId: pendiente.equipoId,
      equipoIdentificador: pendiente.equipoIdentificador,
      creadoEn: pendiente.creadoEn,
      intentos: pendiente.intentos,
      motivoRechazo: motivoRechazo,
    );
  }

  factory UsoPendienteModel.fromJson(Map<String, dynamic> json) {
    final idempotencyKey = json['idempotencyKey'];
    final alumnoId = json['alumnoId'];
    final qrToken = json['qrToken'];
    final equipoId = json['equipoId'];
    final equipoIdentificador = json['equipoIdentificador'];
    final creadoEn = json['creadoEn'];

    if (idempotencyKey is! String ||
        alumnoId is! num ||
        qrToken is! String ||
        equipoId is! num ||
        equipoIdentificador is! String ||
        creadoEn is! String) {
      throw const FormatException('Registro de uso pendiente inválido');
    }

    final fecha = DateTime.tryParse(creadoEn);
    if (fecha == null) {
      throw const FormatException('Fecha de uso pendiente inválida');
    }

    final intentos = json['intentos'];
    final motivoRechazo = json['motivoRechazo'];
    return UsoPendienteModel(
      idempotencyKey: idempotencyKey,
      alumnoId: alumnoId.toInt(),
      qrToken: qrToken,
      equipoId: equipoId.toInt(),
      equipoIdentificador: equipoIdentificador,
      creadoEn: fecha,
      intentos: intentos is num ? intentos.toInt() : 0,
      motivoRechazo: motivoRechazo is String ? motivoRechazo : null,
    );
  }

  final String idempotencyKey;
  final int alumnoId;
  final String qrToken;
  final int equipoId;
  final String equipoIdentificador;
  final DateTime creadoEn;
  final int intentos;

  /// Si existe, el servidor lo rechazó: ya no se envía y solo se conserva
  /// hasta que el alumno vea el aviso.
  final String? motivoRechazo;

  Map<String, dynamic> toJson() => {
    'idempotencyKey': idempotencyKey,
    'alumnoId': alumnoId,
    'qrToken': qrToken,
    'equipoId': equipoId,
    'equipoIdentificador': equipoIdentificador,
    'creadoEn': creadoEn.toIso8601String(),
    'intentos': intentos,
    if (motivoRechazo != null) 'motivoRechazo': motivoRechazo,
  };

  UsoPendiente toEntity() => UsoPendiente(
    idempotencyKey: idempotencyKey,
    alumnoId: alumnoId,
    qrToken: qrToken,
    equipoId: equipoId,
    equipoIdentificador: equipoIdentificador,
    creadoEn: creadoEn,
    intentos: intentos,
  );
}
