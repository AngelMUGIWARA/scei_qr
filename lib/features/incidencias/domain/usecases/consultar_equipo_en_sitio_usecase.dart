import '../../../../dominio/equipo_en_sitio.dart';
import '../repositories/incidencias_repository.dart';

/// HU-ST-09: el equipo escaneado y sus incidencias abiertas, en una sola
/// consulta.
class ConsultarEquipoEnSitioUseCase {
  const ConsultarEquipoEnSitioUseCase(this._repository);

  final IncidenciasRepository _repository;

  Future<EquipoEnSitio> call(String qrToken) =>
      _repository.consultarPorQr(qrToken.trim());
}
