import '../../../../dominio/incidencia.dart';
import '../repositories/incidencias_repository.dart';

/// HU-AL-07: reportes del alumno autenticado.
class ListarMisReportesUseCase {
  const ListarMisReportesUseCase(this._repository);

  final IncidenciasRepository _repository;

  Future<List<Incidencia>> call() => _repository.listarMisReportes();
}
