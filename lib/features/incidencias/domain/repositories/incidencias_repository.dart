import 'dart:typed_data';

import '../../../../dominio/incidencia.dart';
import '../../../../dominio/nueva_incidencia.dart';

/// Contrato de repositorio para incidencias (HU-AL-06).
abstract class IncidenciasRepository {
  /// Crea una incidencia y devuelve la entidad con folio asignado.
  Future<Incidencia> reportarIncidencia(NuevaIncidencia datos);

  /// HU-AL-08: la foto de un reporte que el usuario puede ver.
  Future<Uint8List> obtenerFoto(int incidenciaId);
}
