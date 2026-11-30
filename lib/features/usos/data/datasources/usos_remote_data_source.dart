import '../models/uso_model.dart';

abstract class UsosRemoteDataSource {
  Future<UsoModel> iniciarUso(
    String qrToken, {
    required String accessToken,
    String? idempotencyKey,
  });

  /// HU-AL-04: `GET /usos/mis-registros` (rol ALUMNO).
  Future<List<UsoModel>> misRegistros();

  /// HU-AL-05: `GET /usos/mis-registros?limit=&offset=` (rol ALUMNO).
  Future<List<UsoModel>> misRegistrosPaginados({
    required int limit,
    required int offset,
  });

  /// HU-AL-04: `PATCH /usos/{id}/finalizar` (rol ALUMNO).
  Future<UsoModel> finalizarUso(int usoId);
}
