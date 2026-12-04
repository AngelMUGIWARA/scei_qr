import '../../../../dominio/filtro_historial_uso.dart';
import '../../../../dominio/uso.dart';
import '../../domain/pagina_historial_uso.dart';
import '../../domain/repositories/historial_uso_repository.dart';
import '../datasources/historial_uso_remote_data_source.dart';

class HistorialUsoRepositoryImpl implements HistorialUsoRepository {
  const HistorialUsoRepositoryImpl(this._remote);

  final HistorialUsoRemoteDataSource _remote;

  @override
  Future<PaginaHistorialUso> consultarHistorial(
    FiltroHistorialUso filtro,
  ) async {
    final (modelos, total) = await _remote.historial(filtro);
    return PaginaHistorialUso(
      registros: [for (final modelo in modelos) modelo.toEntity()],
      total: total,
      pagina: filtro.pagina,
      tamano: FiltroHistorialUso.tamano,
    );
  }

  @override
  Future<Uso> finalizarUso(int usoId) async =>
      (await _remote.finalizarUsoAdmin(usoId)).toEntity();
}
