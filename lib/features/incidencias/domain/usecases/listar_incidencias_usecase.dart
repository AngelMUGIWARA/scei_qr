import '../../../../dominio/filtro_incidencias.dart';
import '../../../../dominio/incidencia.dart';
import '../repositories/incidencias_repository.dart';

/// HU-ST-02: incidencias reportadas por los alumnos.
class ListarIncidenciasUseCase {
  const ListarIncidenciasUseCase(this._repository);

  final IncidenciasRepository _repository;

  Future<List<Incidencia>> call(FiltroIncidencias filtro) =>
      _repository.listarIncidencias(filtro);
}
