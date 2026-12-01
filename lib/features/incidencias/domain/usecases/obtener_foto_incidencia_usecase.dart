import 'dart:typed_data';

import '../repositories/incidencias_repository.dart';

/// HU-AL-08: descarga la foto de un reporte con la sesión del usuario.
class ObtenerFotoIncidenciaUseCase {
  const ObtenerFotoIncidenciaUseCase(this._repository);

  final IncidenciasRepository _repository;

  Future<Uint8List> call(int incidenciaId) =>
      _repository.obtenerFoto(incidenciaId);
}
