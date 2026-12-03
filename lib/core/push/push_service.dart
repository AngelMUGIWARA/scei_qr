import '../../dominio/aviso_push.dart';

/// HU-AL-09 y HU-ST-08: notificaciones push del teléfono. Se reemplaza en las
/// pruebas; sin Firebase configurado se usa [PushDesactivado].
abstract class PushService {
  /// Android 13+ pide permiso para mostrar notificaciones.
  Future<bool> pedirPermiso();

  /// Identifica este teléfono ante Firebase; `null` si no hay.
  Future<String?> token();

  /// Firebase puede cambiar el token en cualquier momento.
  Stream<String> get tokenRenovado;

  /// Tocadas con la app en segundo plano.
  Stream<AvisoPush> get abiertos;

  /// Llegadas con la app abierta: el sistema no las muestra.
  Stream<AvisoPush> get recibidos;

  /// La que abrió la app estando cerrada.
  Future<AvisoPush?> inicial();
}

class PushDesactivado implements PushService {
  const PushDesactivado();

  @override
  Future<bool> pedirPermiso() async => false;

  @override
  Future<String?> token() async => null;

  @override
  Stream<String> get tokenRenovado => const Stream.empty();

  @override
  Stream<AvisoPush> get abiertos => const Stream.empty();

  @override
  Stream<AvisoPush> get recibidos => const Stream.empty();

  @override
  Future<AvisoPush?> inicial() async => null;
}
