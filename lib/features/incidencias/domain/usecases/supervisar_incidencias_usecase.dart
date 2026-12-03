import '../../../../dominio/filtro_supervision.dart';
import '../pagina_supervision.dart';
import '../repositories/supervision_repository.dart';

/// HU-AD-09: una página de incidencias con sus filtros y orden.
class SupervisarIncidenciasUseCase {
  const SupervisarIncidenciasUseCase(this._repository);

  final SupervisionRepository _repository;

  Future<PaginaSupervision> call(FiltroSupervision filtro) =>
      _repository.consultar(filtro);
}
