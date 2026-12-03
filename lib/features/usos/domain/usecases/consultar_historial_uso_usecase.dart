import '../../../../dominio/filtro_historial_uso.dart';
import '../pagina_historial_uso.dart';
import '../repositories/historial_uso_repository.dart';

/// HU-AD-08: una página del historial de uso con sus filtros y orden.
class ConsultarHistorialUsoUseCase {
  const ConsultarHistorialUsoUseCase(this._repository);

  final HistorialUsoRepository _repository;

  Future<PaginaHistorialUso> call(FiltroHistorialUso filtro) =>
      _repository.consultarHistorial(filtro);
}
