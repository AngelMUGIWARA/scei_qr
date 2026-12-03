import '../../../../dominio/estadisticas.dart';
import '../../../../dominio/periodo_estadisticas.dart';
import '../../domain/repositories/estadisticas_repository.dart';
import '../datasources/estadisticas_remote_data_source.dart';

class EstadisticasRepositoryImpl implements EstadisticasRepository {
  const EstadisticasRepositoryImpl(this._remote);

  final EstadisticasRemoteDataSource _remote;

  @override
  Future<Dashboard> consultar(PeriodoEstadisticas periodo) =>
      _remote.dashboard(periodo);
}
