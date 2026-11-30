import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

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

  /// Registros rechazados por el servidor que el alumno aún no ha visto.
  List<UsoDescartado> get descartados => _descartados;

  bool get sincronizando => _sincronizando;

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

    if (alumnoId != null) await sincronizar();
  }

  void _alCambiarConectividad(List<ConnectivityResult> resultados) {
    final hayConexion = resultados.any(
      (resultado) => resultado != ConnectivityResult.none,
    );
    if (hayConexion) unawaited(sincronizar());
  }

  Future<void> actualizarPendientes() async {
    final alumnoId = _alumnoId;
    final lista = alumnoId == null
        ? const <UsoPendiente>[]
        : await cola.listar(alumnoId: alumnoId);
    if (alumnoId != _alumnoId) return;
    _pendientes = lista;
    _notificar();
  }

  Future<void> sincronizar() async {
    if (_alumnoId == null) return;
    if (_sincronizando) {
      // Llegó otra señal (red o sesión) a mitad del envío: se repite al final.
      _repetir = true;
      return;
    }

    _sincronizando = true;
    _notificar();

    try {
      do {
        _repetir = false;
        final alumnoId = _alumnoId;
        if (alumnoId == null) break;
        final resultado = await sincronizarUseCase();
        if (alumnoId == _alumnoId && resultado.descartados.isNotEmpty) {
          _descartados = [..._descartados, ...resultado.descartados];
        }
      } while (_repetir && !_disposed);
    } catch (_) {
      // La cola sigue guardada; se reintenta con la siguiente señal.
    } finally {
      _sincronizando = false;
      try {
        await actualizarPendientes();
      } catch (_) {}
      _notificar();
    }
  }

  /// El alumno ya vio los registros rechazados.
  void descartarAvisos() {
    _descartados = const [];
    _notificar();
  }

  void _notificar() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _suscripcion?.cancel();
    super.dispose();
  }
}
