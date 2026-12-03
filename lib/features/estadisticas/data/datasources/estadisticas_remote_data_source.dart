import '../../../../dominio/estadisticas.dart';
import '../../../../dominio/periodo_estadisticas.dart';

/// HU-AD-10: `GET /reportes/dashboard` (rol ADMIN).
abstract class EstadisticasRemoteDataSource {
  Future<Dashboard> dashboard(PeriodoEstadisticas periodo);
}
