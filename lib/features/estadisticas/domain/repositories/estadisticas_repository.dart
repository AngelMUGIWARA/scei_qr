import '../../../../dominio/estadisticas.dart';
import '../../../../dominio/periodo_estadisticas.dart';

/// HU-AD-10: agregados de un periodo para el administrador.
abstract class EstadisticasRepository {
  Future<Dashboard> consultar(PeriodoEstadisticas periodo);
}
