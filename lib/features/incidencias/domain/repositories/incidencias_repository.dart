import 'dart:typed_data';

import '../../../../dominio/incidencia.dart';
import '../../../../dominio/nueva_incidencia.dart';

/// Contrato de repositorio para incidencias (HU-AL-06).
abstract class IncidenciasRepository {
  /// Crea una incidencia y devuelve la entidad con folio asignado.
  Future<Incidencia> reportarIncidencia(NuevaIncidencia datos);

  /// HU-AL-07: reportes del alumno autenticado, del más reciente al más
  /// antiguo.
  Future<List<Incidencia>> listarMisReportes();

  /// HU-AL-07: un reporte con su historial de estados.
  Future<Incidencia> obtenerDetalle(int incidenciaId);

  /// HU-AL-08: la foto de un reporte que el usuario puede ver.
  Future<Uint8List> obtenerFoto(int incidenciaId);
}
