import '../../../dominio/foto_adjunta.dart';

enum OrigenFoto { camara, galeria }

/// El alumno no concedió el permiso de cámara.
class PermisoCamaraNegadoException implements Exception {
  const PermisoCamaraNegadoException();
}

/// HU-AL-08: obtiene una foto de la cámara o la galería.
abstract class SelectorFoto {
  /// `null` si el alumno cancela. Lanza [PermisoCamaraNegadoException] si
  /// hace falta la cámara y no hay permiso.
  Future<FotoAdjunta?> obtener(OrigenFoto origen);

  /// Foto que quedó pendiente porque Android cerró la app mientras estaba
  /// abierta la cámara o la galería.
  Future<FotoAdjunta?> recuperar();

  Future<void> abrirAjustes();
}
