import 'dart:typed_data';

import '../../../../dominio/equipo_en_sitio.dart';
import '../../../../dominio/filtro_incidencias.dart';
import '../../../../dominio/incidencia.dart';
import '../../../../dominio/nueva_incidencia.dart';
import '../../domain/repositories/incidencias_repository.dart';
import '../datasources/incidencias_remote_data_source.dart';

class IncidenciasRepositoryImpl implements IncidenciasRepository {
  const IncidenciasRepositoryImpl(this._remote);

  final IncidenciasRemoteDataSource _remote;

  @override
  Future<Incidencia> reportarIncidencia(NuevaIncidencia datos) async {
    final model = await _remote.reportarIncidencia(
      equipoId: datos.equipoId,
      tipo: datos.tipo!,
      descripcion: datos.descripcion,
      idempotencyKey: datos.idempotencyKey,
      foto: datos.foto,
    );
    return model.toEntity();
  }

  @override
  Future<List<Incidencia>> listarMisReportes() async => [
    for (final modelo in await _remote.listarMisReportes()) modelo.toEntity(),
  ];

  @override
  Future<List<Incidencia>> listarIncidencias(FiltroIncidencias filtro) async =>
      [
        for (final modelo in await _remote.listarIncidencias(filtro))
          modelo.toEntity(),
      ];

  @override
  Future<List<String>> listarLaboratorios() => _remote.listarLaboratorios();

  @override
  Future<Incidencia> tomarIncidencia(int incidenciaId) async =>
      (await _remote.tomarIncidencia(incidenciaId)).toEntity();

  @override
  Future<Incidencia> resolverIncidencia(
    int incidenciaId,
    String solucion,
  ) async =>
      (await _remote.resolverIncidencia(incidenciaId, solucion)).toEntity();

  @override
  Future<Incidencia> agregarNota(
    int incidenciaId,
    String texto, {
    required String idempotencyKey,
  }) async => (await _remote.agregarNota(
    incidenciaId,
    texto,
    idempotencyKey: idempotencyKey,
  )).toEntity();

  @override
  Future<EquipoEnSitio> consultarPorQr(String qrToken) async {
    final (equipo, abiertas) = await _remote.consultarPorQr(qrToken);
    return EquipoEnSitio(
      equipo: equipo.toEntity(),
      abiertas: [for (final incidencia in abiertas) incidencia.toEntity()],
    );
  }

  @override
  Future<Incidencia> obtenerDetalle(int incidenciaId) async =>
      (await _remote.obtenerDetalle(incidenciaId)).toEntity();

  @override
  Future<Uint8List> obtenerFoto(int incidenciaId) =>
      _remote.obtenerFoto(incidenciaId);
}
