import '../../../../dominio/filtro_historial_uso.dart';
import '../models/uso_model.dart';

/// HU-AD-08: `GET /usos/historial` (rol ADMIN).
abstract class HistorialUsoRemoteDataSource {
  /// Los registros de la página pedida y el total que cumple los filtros.
  Future<(List<UsoModel>, int)> historial(FiltroHistorialUso filtro);

  /// HU-AL-04: `PATCH /usos/{id}/finalizar` como administrador.
  Future<UsoModel> finalizarUsoAdmin(int usoId);
}
