import '../../../../dominio/uso.dart';
import '../repositories/historial_uso_repository.dart';

/// HU-AL-04: el administrador cierra un uso que el alumno olvidó finalizar.
class FinalizarUsoAdminUseCase {
  const FinalizarUsoAdminUseCase(this._repository);

  final HistorialUsoRepository _repository;

  Future<Uso> call(int usoId) => _repository.finalizarUso(usoId);
}
