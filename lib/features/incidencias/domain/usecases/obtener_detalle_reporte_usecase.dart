import '../../../../dominio/incidencia.dart';
import '../repositories/incidencias_repository.dart';

/// HU-AL-07: un reporte del alumno con su historial de estados.
class ObtenerDetalleReporteUseCase {
  const ObtenerDetalleReporteUseCase(this._repository);

  final IncidenciasRepository _repository;

  Future<Incidencia> call(int incidenciaId) =>
      _repository.obtenerDetalle(incidenciaId);
}
