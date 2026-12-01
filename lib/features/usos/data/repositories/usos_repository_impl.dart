import '../../../../dominio/uso.dart';
import '../../domain/pagina_usos.dart';
import '../../domain/repositories/usos_repository.dart';
import '../datasources/usos_remote_data_source.dart';

class UsosRepositoryImpl implements UsosRepository {
  const UsosRepositoryImpl(this.remote);

  final UsosRemoteDataSource remote;

  @override
  Future<Uso> iniciarUso(
    String qrToken, {
    required String accessToken,
    String? idempotencyKey,
  }) async {
    final model = await remote.iniciarUso(
      qrToken,
      accessToken: accessToken,
      idempotencyKey: idempotencyKey,
    );
    return model.toEntity();
  }

  @override
  Future<Uso?> obtenerUsoActivo() async {
    final registros = await remote.misRegistros();
    for (final model in registros) {
      final uso = model.toEntity();
      if (uso.estaActivo) return uso;
    }
    return null;
  }

  @override
  Future<Uso> finalizarUso(int usoId) async {
    final model = await remote.finalizarUso(usoId);
    return model.toEntity();
  }

  @override
  Future<PaginaUsos> obtenerMisRegistros({
    required int cantidad,
    int? antesDeId,
  }) async {
    final modelos = await remote.misRegistrosPaginados(
      limit: cantidad,
      antesDeId: antesDeId,
    );
    // Una API sin paginación ignora los parámetros y responde con todo: se
    // nota porque excede la página o porque incluye el registro límite.
    final limite = antesDeId == null
        ? -1
        : modelos.indexWhere((modelo) => modelo.id == antesDeId);
    return PaginaUsos(
      registros: [
        for (final modelo in modelos.skip(limite + 1)) modelo.toEntity(),
      ],
      // Una página llena puede tener siguiente; si no, la próxima llega vacía.
      hayMas: limite == -1 && modelos.length == cantidad,
    );
  }
}
