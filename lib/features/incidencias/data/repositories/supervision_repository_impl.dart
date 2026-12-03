import '../../../../dominio/filtro_supervision.dart';
import '../../domain/pagina_supervision.dart';
import '../../domain/repositories/supervision_repository.dart';
import '../datasources/supervision_remote_data_source.dart';

class SupervisionRepositoryImpl implements SupervisionRepository {
  const SupervisionRepositoryImpl(this._remote);

  final SupervisionRemoteDataSource _remote;

  @override
  Future<PaginaSupervision> consultar(FiltroSupervision filtro) async {
    final (modelos, total) = await _remote.supervision(filtro);
    return PaginaSupervision(
      incidencias: [for (final modelo in modelos) modelo.toEntity()],
      total: total,
      pagina: filtro.pagina,
      tamano: FiltroSupervision.tamano,
    );
  }
}
