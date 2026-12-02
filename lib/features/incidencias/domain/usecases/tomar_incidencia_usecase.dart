import '../../../../dominio/incidencia.dart';
import '../repositories/incidencias_repository.dart';

/// HU-ST-04: el técnico de la sesión se asigna una incidencia.
class TomarIncidenciaUseCase {
  const TomarIncidenciaUseCase(this._repository);

  final IncidenciasRepository _repository;

  Future<Incidencia> call(int incidenciaId) =>
      _repository.tomarIncidencia(incidenciaId);
}
