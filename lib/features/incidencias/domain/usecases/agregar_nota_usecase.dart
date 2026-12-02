import '../../../../core/errors/app_exception.dart';
import '../../../../dominio/incidencia.dart';
import '../../../../dominio/nota.dart';
import '../repositories/incidencias_repository.dart';

/// HU-ST-06: después de resolverla, soporte agrega lo nuevo como nota.
class AgregarNotaUseCase {
  const AgregarNotaUseCase(this._repository);

  final IncidenciasRepository _repository;

  /// Repetirla con la misma [idempotencyKey] no duplica la nota.
  Future<Incidencia> call(
    int incidenciaId,
    String texto, {
    required String idempotencyKey,
  }) async {
    final error = Nota.validar(texto);
    if (error != null) throw ValidationException(error);
    return _repository.agregarNota(
      incidenciaId,
      texto.trim(),
      idempotencyKey: idempotencyKey,
    );
  }
}
