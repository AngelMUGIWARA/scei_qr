import '../../../../dominio/filtro_supervision.dart';
import '../models/incidencia_model.dart';

/// HU-AD-09: `GET /incidencias/supervision` (rol ADMIN).
abstract class SupervisionRemoteDataSource {
  /// Las incidencias de la página pedida y el total que cumple los filtros.
  Future<(List<IncidenciaModel>, int)> supervision(FiltroSupervision filtro);
}
