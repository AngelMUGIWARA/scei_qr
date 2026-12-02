import '../../../../core/errors/app_exception.dart';
import '../../../../dominio/incidencia.dart';
import '../../../../dominio/solucion.dart';
import '../repositories/incidencias_repository.dart';

/// HU-ST-05 y HU-ST-06: el técnico asignado resuelve la incidencia con la
/// solución aplicada.
class ResolverIncidenciaUseCase {
  const ResolverIncidenciaUseCase(this._repository);

  final IncidenciasRepository _repository;

  Future<Incidencia> call(int incidenciaId, String solucion) async {
    final error = Solucion.validar(solucion);
    if (error != null) throw ValidationException(error);
    return _repository.resolverIncidencia(incidenciaId, solucion.trim());
  }
}
