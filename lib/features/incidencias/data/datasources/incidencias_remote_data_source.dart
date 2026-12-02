import 'dart:typed_data';

import '../../../../dominio/filtro_incidencias.dart';
import '../../../../dominio/foto_adjunta.dart';
import '../../../equipos/data/models/equipo_model.dart';
import '../models/incidencia_model.dart';
import '../../../../dominio/incidencia.dart';

/// Contrato del datasource remoto para incidencias.
abstract class IncidenciasRemoteDataSource {
  /// Crea una incidencia en el backend y devuelve el modelo con folio.
  Future<IncidenciaModel> reportarIncidencia({
    required int equipoId,
    required TipoProblema tipo,
    required String descripcion,
    required String idempotencyKey,
    FotoAdjunta? foto,
  });

  /// HU-AL-07: `GET /incidencias/mis-reportes`.
  Future<List<IncidenciaModel>> listarMisReportes();

  /// HU-ST-02: `GET /incidencias` con filtros.
  Future<List<IncidenciaModel>> listarIncidencias(FiltroIncidencias filtro);

  /// HU-ST-02: `GET /incidencias/laboratorios`.
  Future<List<String>> listarLaboratorios();

  /// HU-ST-04: `PATCH /incidencias/{id}/tomar`.
  Future<IncidenciaModel> tomarIncidencia(int incidenciaId);

  /// HU-ST-05: `PATCH /incidencias/{id}/solucion`.
  Future<IncidenciaModel> resolverIncidencia(int incidenciaId, String solucion);

  /// HU-ST-06: `POST /incidencias/{id}/notas`; devuelve el detalle.
  Future<IncidenciaModel> agregarNota(
    int incidenciaId,
    String texto, {
    required String idempotencyKey,
  });

  /// HU-ST-09: `GET /incidencias/qr/{token}`: el equipo y sus abiertas.
  Future<(EquipoModel, List<IncidenciaModel>)> consultarPorQr(String qrToken);

  /// HU-AL-07: `GET /incidencias/{id}`.
  Future<IncidenciaModel> obtenerDetalle(int incidenciaId);

  /// HU-AL-08: `GET /incidencias/{id}/foto`.
  Future<Uint8List> obtenerFoto(int incidenciaId);
}
