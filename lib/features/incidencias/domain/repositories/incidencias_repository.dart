import 'dart:typed_data';

import '../../../../dominio/equipo_en_sitio.dart';
import '../../../../dominio/filtro_incidencias.dart';
import '../../../../dominio/incidencia.dart';
import '../../../../dominio/nueva_incidencia.dart';

/// Contrato de repositorio para incidencias (HU-AL-06).
abstract class IncidenciasRepository {
  /// Crea una incidencia y devuelve la entidad con folio asignado.
  Future<Incidencia> reportarIncidencia(NuevaIncidencia datos);

  /// HU-AL-07: reportes del alumno autenticado, del más reciente al más
  /// antiguo.
  Future<List<Incidencia>> listarMisReportes();

  /// HU-ST-02: incidencias reportadas, en el orden en que conviene
  /// atenderlas.
  Future<List<Incidencia>> listarIncidencias(FiltroIncidencias filtro);

  /// HU-ST-02: laboratorios por los que se puede filtrar.
  Future<List<String>> listarLaboratorios();

  /// HU-ST-04: asigna la incidencia al técnico de la sesión. Repetirla es
  /// correcto.
  Future<Incidencia> tomarIncidencia(int incidenciaId);

  /// HU-ST-05 y HU-ST-06: el técnico asignado la resuelve con la solución.
  /// Repetirla con la misma solución es correcto.
  Future<Incidencia> resolverIncidencia(int incidenciaId, String solucion);

  /// HU-ST-06: agrega una nota a una incidencia resuelta y devuelve el
  /// detalle. Repetirla con la misma [idempotencyKey] no la duplica.
  Future<Incidencia> agregarNota(
    int incidenciaId,
    String texto, {
    required String idempotencyKey,
  });

  /// HU-ST-09: el equipo de un QR y sus incidencias abiertas.
  Future<EquipoEnSitio> consultarPorQr(String qrToken);

  /// HU-AL-07, HU-ST-03: un reporte con su historial de estados.
  Future<Incidencia> obtenerDetalle(int incidenciaId);

  /// HU-AL-08: la foto de un reporte que el usuario puede ver.
  Future<Uint8List> obtenerFoto(int incidenciaId);
}
