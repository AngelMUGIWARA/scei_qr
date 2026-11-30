import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/errors/app_exception.dart';
import '../../domain/repositories/cola_usos_pendientes_repository.dart';
import '../../domain/resultado_sincronizacion.dart';
import '../../domain/usecases/sincronizar_usos_pendientes_usecase.dart';
import '../../domain/uso_pendiente.dart';

/// Mantiene sincronizados los usos pendientes del alumno: al iniciar (o
/// restaurar) su sesión, al recuperar conexión y a petición (HU-AL-03).
class SincronizacionUsosProvider extends ChangeNotifier {
  SincronizacionUsosProvider({
    required this.sincronizarUseCase,
    required this.cola,
    this._cambiosConectividad,
  });

  final SincronizarUsosPendientesUseCase sincronizarUseCase;
  final ColaUsosPendientesRepository cola;
  final Stream<List<ConnectivityResult>>? _cambiosConectividad;

  StreamSubscription<List<ConnectivityResult>>? _suscripcion;
  int? _alumnoId;
  List<UsoPendiente> _pendientes = const [];
  List<UsoDescartado> _descartados = const [];
  bool _sincronizando = false;
  bool _repetir = false;
  bool _disposed = false;

  /// Pendientes del alumno con sesión iniciada.
  List<UsoPendiente> get pendientes => _pendientes;

  /// Registros rechazados por el servidor que el alumno aún no ha visto. Viven
  /// en la cola persistente: no se pierden al reiniciar ni al cambiar de cuenta.
  List<UsoDescartado> get descartados => _descartados;

  bool get sincronizando => _sincronizando;

  final _resultados = StreamController<ResultadoSincronizacion>.broadcast();

  /// Lo que respondió el servidor en cada pasada, para quien siga mostrando
  /// alguno de esos registros.
  Stream<ResultadoSincronizacion> get resultados => _resultados.stream;

  void iniciar() {
    if (_suscripcion != null) return;
    try {
      _suscripcion =
          (_cambiosConectividad ?? Connectivity().onConnectivityChanged).listen(
            _alCambiarConectividad,
            onError: (_) {},
          );
    } catch (_) {
      // Sin plugin de conectividad (tests/escritorio): quedan el inicio de
      // sesión y el reintento manual.
    }
  }

  /// Se llama cuando cambia la sesión; `null` si no hay un alumno dentro.
  Future<void> cambiarAlumno(int? alumnoId) async {
    if (_disposed || alumnoId == _alumnoId) return;

    _alumnoId = alumnoId;
    _pendientes = const [];
    _descartados = const [];
    _notificar();

    if (alumnoId == null) return;
    await _recargar();
    await sincronizar();
  }

  void _alCambiarConectividad(List<ConnectivityResult> resultados) {
    final hayConexion = resultados.any(
      (resultado) => resultado != ConnectivityResult.none,
    );
    if (hayConexion) unawaited(sincronizar());
  }

  Future<void> actualizarPendientes() async {
    final alumnoId = _alumnoId;
    var pendientes = const <UsoPendiente>[];
    var descartados = const <UsoDescartado>[];
    if (alumnoId != null) {
      pendientes = await cola.listar(alumnoId: alumnoId);
      descartados = await cola.listarRechazados(alumnoId: alumnoId);
    }
    if (alumnoId != _alumnoId) return;
    _pendientes = pendientes;
    _descartados = descartados;
    _notificar();
  }

  /// La cola cambió fuera de la sincronización. Si quedó algo [encolado], se
  /// envía sin esperar otra señal; si ya hay un envío en curso, se repite al
  /// terminar, porque su lista es anterior.
  Future<void> colaCambiada({required bool encolado}) async {
    if (encolado) {
      final envio = sincronizar();
      await _recargar();
      await envio;
    } else {
      await _recargar();
    }
  }

  Future<void> _recargar() async {
    try {
      await actualizarPendientes();
    } catch (_) {
      // Se conserva lo último mostrado.
    }
  }

  Future<void> sincronizar() async {
    if (_disposed || _alumnoId == null) return;
    if (_sincronizando) {
      // Llegó otra señal (red, sesión o un registro nuevo) a mitad del envío:
      // se repite al final.
      _repetir = true;
      return;
    }

    _sincronizando = true;
    _notificar();

    do {
      _repetir = false;
      if (_alumnoId == null) break;
      try {
        final resultado = await sincronizarUseCase();
        if (!_disposed) _resultados.add(resultado);
      } catch (_) {
        // La cola sigue guardada; se reintenta con la siguiente señal.
      }
    } while (_repetir && !_disposed);

    _sincronizando = false;
    await _recargar();
    _notificar();
  }

  /// El alumno ya vio los avisos mostrados. Si no se pueden borrar del
  /// dispositivo, siguen visibles.
  Future<void> descartarAvisos() async {
    final vistos = [
      for (final descartado in _descartados)
        descartado.pendiente.idempotencyKey,
    ];
    try {
      await cola.olvidarRechazos(vistos);
    } on PersistenciaException {
      return;
    }
    await _recargar();
  }

  void _notificar() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _suscripcion?.cancel();
    _resultados.close();
    super.dispose();
  }
}
