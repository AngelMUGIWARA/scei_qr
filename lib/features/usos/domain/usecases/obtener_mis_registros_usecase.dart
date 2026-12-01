import '../pagina_usos.dart';
import '../repositories/usos_repository.dart';

/// HU-AL-05: consulta un bloque del historial del alumno autenticado, del
/// registro más reciente al más antiguo.
class ObtenerMisRegistrosUseCase {
  const ObtenerMisRegistrosUseCase(this._repository);

  static const int registrosPorPagina = 20;

  final UsosRepository _repository;

  Future<PaginaUsos> call({int? antesDeId}) => _repository.obtenerMisRegistros(
    cantidad: registrosPorPagina,
    antesDeId: antesDeId,
  );
}
