import '../resultado_sincronizacion.dart';
import '../uso_pendiente.dart';

/// Cola local persistente de registros de uso pendientes de sincronizar y de
/// los rechazados que el alumno aún no ha visto.
///
/// Las operaciones lanzan `PersistenciaException` si no se pudo leer o si el
/// cambio no quedó escrito en el dispositivo.
abstract class ColaUsosPendientesRepository {
  /// Pendientes de [alumnoId]; sin él, los de todos los alumnos. No incluye
  /// los rechazados.
  Future<List<UsoPendiente>> listar({int? alumnoId});

  /// Inserta o actualiza un pendiente según su [UsoPendiente.idempotencyKey].
  /// Al actualizar conserva su fecha original y no reduce sus intentos.
  Future<void> guardar(UsoPendiente pendiente);

  Future<void> eliminar(String idempotencyKey);

  Future<int> contar({int? alumnoId});

  /// En una sola escritura, saca [pendiente] de los pendientes y guarda el
  /// aviso con su [motivo].
  Future<void> rechazar(UsoPendiente pendiente, String motivo);

  /// Rechazos de [alumnoId] que aún no ha visto.
  Future<List<UsoDescartado>> listarRechazados({required int alumnoId});

  /// Borra los avisos que el alumno ya vio. No toca los pendientes.
  Future<void> olvidarRechazos(Iterable<String> idempotencyKeys);
}
