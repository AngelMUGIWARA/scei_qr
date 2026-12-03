import '../../../../dominio/estadisticas.dart';
import '../../../../dominio/periodo_estadisticas.dart';
import '../repositories/estadisticas_repository.dart';

/// HU-AD-10: las estadísticas del periodo elegido.
class ConsultarDashboardUseCase {
  const ConsultarDashboardUseCase(this._repository);

  final EstadisticasRepository _repository;

  Future<Dashboard> call(PeriodoEstadisticas periodo) =>
      _repository.consultar(periodo);
}
