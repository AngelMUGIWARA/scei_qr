import 'package:scei_qr/core/errors/app_exception.dart';
import 'package:scei_qr/dominio/rol.dart';
import 'package:scei_qr/dominio/sesion.dart';
import 'package:scei_qr/features/usos/domain/repositories/cola_usos_pendientes_repository.dart';
import 'package:scei_qr/features/usos/domain/uso_pendiente.dart';

/// Sesión vigente de un alumno; el token identifica a su dueño.
Sesion sesionAlumno([int id = 9]) => Sesion(
  token: 'jwt-$id',
  rol: Rol.alumno,
  expiraEn: DateTime.now().add(const Duration(hours: 8)),
  usuarioId: id,
  username: 'alumno$id',
  nombreCompleto: 'Alumno $id',
);

/// Cola en memoria para pruebas de unidad y de widgets.
class FakeColaUsosPendientes implements ColaUsosPendientesRepository {
  FakeColaUsosPendientes([List<UsoPendiente>? iniciales])
    : _items = [...?iniciales];

  final List<UsoPendiente> _items;

  /// Simula que el dispositivo no puede escribir.
  bool fallaEscritura = false;

  List<UsoPendiente> get items => List.unmodifiable(_items);

  @override
  Future<int> contar({int? alumnoId}) async =>
      (await listar(alumnoId: alumnoId)).length;

  @override
  Future<void> eliminar(String idempotencyKey) async {
    if (fallaEscritura) throw const PersistenciaException();
    _items.removeWhere((item) => item.idempotencyKey == idempotencyKey);
  }

  @override
  Future<void> guardar(UsoPendiente pendiente) async {
    if (fallaEscritura) throw const PersistenciaException();
    final indice = _items.indexWhere(
      (item) => item.idempotencyKey == pendiente.idempotencyKey,
    );
    if (indice == -1) {
      _items.add(pendiente);
    } else {
      _items[indice] = pendiente;
    }
  }

  @override
  Future<List<UsoPendiente>> listar({int? alumnoId}) async => _items
      .where((item) => alumnoId == null || item.alumnoId == alumnoId)
      .toList();
}
