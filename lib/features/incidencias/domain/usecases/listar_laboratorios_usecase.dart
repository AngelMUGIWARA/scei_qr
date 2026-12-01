import '../repositories/incidencias_repository.dart';

/// HU-ST-02: laboratorios por los que se puede filtrar.
class ListarLaboratoriosUseCase {
  const ListarLaboratoriosUseCase(this._repository);

  final IncidenciasRepository _repository;

  Future<List<String>> call() => _repository.listarLaboratorios();
}
