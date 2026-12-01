import '../../../../core/errors/app_exception.dart';
import '../../../../dominio/incidencia.dart';
import '../../../../dominio/nueva_incidencia.dart';
import '../repositories/incidencias_repository.dart';

/// HU-AL-06: valida el reporte y lo envía al backend.
class ReportarIncidenciaUseCase {
  const ReportarIncidenciaUseCase(this._repository);

  final IncidenciasRepository _repository;

  Future<Incidencia> call(NuevaIncidencia datos) async {
    final error = datos.error;
    if (error != null) throw ValidationException(error);
    return _repository.reportarIncidencia(datos);
  }
}
