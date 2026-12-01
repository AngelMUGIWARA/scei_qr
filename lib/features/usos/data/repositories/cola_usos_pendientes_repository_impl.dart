import 'dart:math';

import '../../domain/repositories/cola_usos_pendientes_repository.dart';
import '../../domain/resultado_sincronizacion.dart';
import '../../domain/uso_pendiente.dart';
import '../datasources/local/cola_usos_local_data_source.dart';
import '../models/uso_pendiente_model.dart';

class ColaUsosPendientesRepositoryImpl implements ColaUsosPendientesRepository {
  ColaUsosPendientesRepositoryImpl(this._local);

  final ColaUsosLocalDataSource _local;

  /// Las escrituras leen y reescriben toda la cola: se ejecutan una a una
  /// para que un reintento manual y la sincronización no se pisen.
  Future<void> _ultimaEscritura = Future<void>.value();

  @override
  Future<List<UsoPendiente>> listar({int? alumnoId}) async {
    await _ultimaEscritura;
    final modelos = await _local.leer();
    return modelos
        .where(
          (modelo) =>
              modelo.motivoRechazo == null &&
              (alumnoId == null || modelo.alumnoId == alumnoId),
        )
        .map((modelo) => modelo.toEntity())
        .toList(growable: false);
  }

  @override
  Future<void> guardar(UsoPendiente pendiente) {
    return _reemplazar(UsoPendienteModel.fromEntity(pendiente));
  }

  @override
  Future<void> eliminar(String idempotencyKey) {
    return _modificar(
      (modelos) => modelos.removeWhere(
        (modelo) => modelo.idempotencyKey == idempotencyKey,
      ),
    );
  }

  @override
  Future<int> contar({int? alumnoId}) async =>
      (await listar(alumnoId: alumnoId)).length;

  @override
  Future<void> rechazar(UsoPendiente pendiente, String motivo) {
    return _reemplazar(
      UsoPendienteModel.fromEntity(pendiente, motivoRechazo: motivo),
    );
  }

  @override
  Future<List<UsoDescartado>> listarRechazados({required int alumnoId}) async {
    await _ultimaEscritura;
    final modelos = await _local.leer();
    return [
      for (final modelo in modelos)
        if (modelo.alumnoId == alumnoId && modelo.motivoRechazo != null)
          UsoDescartado(
            pendiente: modelo.toEntity(),
            motivo: modelo.motivoRechazo!,
          ),
    ];
  }

  @override
  Future<void> olvidarRechazos(Iterable<String> idempotencyKeys) {
    final claves = idempotencyKeys.toSet();
    return _modificar(
      (modelos) => modelos.removeWhere(
        (modelo) =>
            modelo.motivoRechazo != null &&
            claves.contains(modelo.idempotencyKey),
      ),
    );
  }

  Future<void> _reemplazar(UsoPendienteModel modelo) {
    return _modificar((modelos) {
      final indice = modelos.indexWhere(
        (item) => item.idempotencyKey == modelo.idempotencyKey,
      );
      if (indice == -1) {
        modelos.add(modelo);
      } else {
        modelos[indice] = _conHistorial(modelo, modelos[indice]);
      }
    });
  }

  /// Actualizar un registro no cambia cuándo se creó ni reduce sus intentos,
  /// aunque quien lo guarda tenga una copia anterior.
  UsoPendienteModel _conHistorial(
    UsoPendienteModel nuevo,
    UsoPendienteModel previo,
  ) {
    return UsoPendienteModel.fromEntity(
      nuevo.toEntity().copyWith(
        creadoEn: previo.creadoEn,
        intentos: max(nuevo.intentos, previo.intentos),
      ),
      motivoRechazo: nuevo.motivoRechazo,
    );
  }

  Future<void> _modificar(void Function(List<UsoPendienteModel>) cambio) {
    final escritura = _ultimaEscritura.then((_) async {
      final modelos = List<UsoPendienteModel>.from(await _local.leer());
      cambio(modelos);
      await _local.guardar(modelos);
    });
    // Un fallo se propaga a quien llamó, pero no bloquea la siguiente.
    _ultimaEscritura = escritura.catchError((_) {});
    return escritura;
  }
}
