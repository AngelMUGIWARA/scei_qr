import '../uso_pendiente.dart';

/// Cola local persistente de registros de uso pendientes de sincronizar.
///
/// [guardar] y [eliminar] lanzan `PersistenciaException` si el cambio no quedó
/// escrito en el dispositivo.
abstract class ColaUsosPendientesRepository {
  /// Pendientes de [alumnoId]; sin él, los de todos los alumnos.
  Future<List<UsoPendiente>> listar({int? alumnoId});

  /// Inserta o actualiza un pendiente según su [UsoPendiente.idempotencyKey].
  Future<void> guardar(UsoPendiente pendiente);

  Future<void> eliminar(String idempotencyKey);

  Future<int> contar({int? alumnoId});
}
