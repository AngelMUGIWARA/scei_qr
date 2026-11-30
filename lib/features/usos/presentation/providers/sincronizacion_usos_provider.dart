import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/registrar_error.dart';
import '../../domain/repositories/cola_usos_pendientes_repository.dart';
import '../../domain/resultado_sincronizacion.dart';
import '../../domain/usecases/sincronizar_usos_pendientes_usecase.dart';
import '../../domain/uso_pendiente.dart';

/// Mantiene sincronizados los usos pendientes del alumno: al iniciar (o
/// restaurar) su sesión, al recuperar conexión, al volver a la app y a petición
/// (HU-AL-03).
///
/// El tipo de red no dice si hay internet: puede volver sin que cambie. Por eso,
/// mientras queden pendientes sin enviar y la app esté a la vista, también se
/// reintenta con una espera creciente ([esperas]).
class SincronizacionUsosProvider extends ChangeNotifier {
  SincronizacionUsosProvider({
    required this.sincronizarUseCase,
    required this.cola,
    this._cambiosConectividad,
    this._crearTimer = Timer.new,
    this.registrarError = registrarErrorEnLog,
  });

  /// Espera antes de cada reintento automático; la última se repite.
  static const List<Duration> esperas = [
    Duration(seconds: 15),
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 2),
    Duration(minutes: 5),
  ];

  final SincronizarUsosPendientesUseCase sincronizarUseCase;
  final ColaUsosPendientesRepository cola;
  final Stream<List<ConnectivityResult>>? _cambiosConectividad;

  final Timer Function(Duration, void Function()) _crearTimer;
  final RegistrarError registrarError;

  StreamSubscription<List<ConnectivityResult>>? _suscripcion;
  AppLifecycleListener? _cicloDeVida;
  Timer? _reintento;
  int _reintentos = 0;
  bool _enPrimerPlano = true;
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

  static const String _errorGenerico =
      'No se pudieron enviar tus registros. Se volverá a intentar.';

  String? _errorEnvio;
  String? _errorLectura;
  int _fallosSeguidos = 0;

  /// Mensaje si algo falló, además de esperar conexión; `null` si todo va bien.
  String? get error => _errorLectura ?? _errorEnvio;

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
            onError: (Object error, StackTrace pila) =>
                registrarError('Cambios de conectividad', error, pila),
          );
    } catch (_) {
      // Sin plugin de conectividad (tests/escritorio): quedan el inicio de
      // sesión y los reintentos.
    }
    try {
      _cicloDeVida = AppLifecycleListener(
        onResume: _alReanudar,
        onHide: _alOcultar,
      );
    } catch (_) {
      // Sin binding de widgets (tests de unidad).
    }
  }

  /// Se llama cuando cambia la sesión; `null` si no hay un alumno dentro.
  Future<void> cambiarAlumno(int? alumnoId) async {
    if (_disposed || alumnoId == _alumnoId) return;

    _alumnoId = alumnoId;
    _cancelarReintento();
    _pendientes = const [];
    _descartados = const [];
    _errorEnvio = null;
    _errorLectura = null;
    _fallosSeguidos = 0;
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

  void _alReanudar() {
    _enPrimerPlano = true;
    unawaited(sincronizar());
  }

  void _alOcultar() {
    _enPrimerPlano = false;
    _cancelarReintento();
  }

  void _cancelarReintento() {
    _reintento?.cancel();
    _reintento = null;
  }

  void _programarReintento() {
    if (_disposed ||
        _sincronizando ||
        !_enPrimerPlano ||
        _alumnoId == null ||
        (_pendientes.isEmpty && _errorLectura == null)) {
      return;
    }
    _cancelarReintento();
    final indice = _reintentos < esperas.length
        ? _reintentos
        : esperas.length - 1;
    _reintentos++;
    _reintento = _crearTimer(esperas[indice], () {
      _reintento = null;
      unawaited(_sincronizar());
    });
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
    } else if (!await _recargar()) {
      _programarReintento();
    }
  }

  /// `false` si no se pudo leer la cola: se conserva lo último mostrado.
  Future<bool> _recargar() async {
    final alumnoId = _alumnoId;
    try {
      await actualizarPendientes();
      if (alumnoId == _alumnoId && _errorLectura != null) {
        _errorLectura = null;
        _notificar();
      }
      return true;
    } catch (error, pila) {
      registrarError('Leer usos pendientes', error, pila);
      if (alumnoId == _alumnoId) {
        _errorLectura = _mensajeDe(
          error,
          'No se pudieron revisar tus registros. Se volverá a intentar.',
        );
        _notificar();
      }
      return false;
    }
  }

  String _mensajeDe(Object error, String generico) =>
      error is AppException ? error.message : generico;

  void _registrarFallos(int? alumnoId, List<FalloSincronizacion> fallos) {
    if (alumnoId == _alumnoId) {
      _errorEnvio = fallos.isEmpty
          ? null
          : _mensajeDe(fallos.first.error, _errorGenerico);
      _fallosSeguidos = fallos.isEmpty ? 0 : _fallosSeguidos + 1;
    }
    for (final fallo in fallos) {
      registrarError(
        'Sincronizar usos (fallo seguido $_fallosSeguidos)',
        fallo.error,
        fallo.pila,
      );
    }
  }

  /// Intenta enviar ya los pendientes; los reintentos automáticos vuelven a
  /// empezar desde la espera más corta.
  Future<void> sincronizar() {
    _reintentos = 0;
    return _sincronizar();
  }

  Future<void> _sincronizar() async {
    if (_disposed || _alumnoId == null) return;
    if (_sincronizando) {
      // Llegó otra señal (red, sesión o un registro nuevo) a mitad del envío:
      // se repite al final.
      _repetir = true;
      return;
    }

    _cancelarReintento();
    _sincronizando = true;
    _notificar();
    var reintentar = false;

    do {
      _repetir = false;
      final alumnoId = _alumnoId;
      if (alumnoId == null) break;
      try {
        final resultado = await sincronizarUseCase();
        reintentar = resultado.convieneReintentar;
        _registrarFallos(alumnoId, resultado.fallos);
        if (!_disposed) _resultados.add(resultado);
      } catch (error, pila) {
        // La cola sigue guardada; se reintenta más tarde.
        reintentar = true;
        _registrarFallos(alumnoId, [FalloSincronizacion(error, pila)]);
      }
    } while (_repetir && !_disposed);

    _sincronizando = false;
    if (!await _recargar()) reintentar = true;
    if (reintentar) _programarReintento();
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
    } catch (error, pila) {
      registrarError('Borrar avisos de rechazo', error, pila);
      _errorEnvio = _mensajeDe(
        error,
        'No se pudo borrar el aviso. Inténtalo de nuevo.',
      );
      _notificar();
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
    _cancelarReintento();
    _cicloDeVida?.dispose();
    _suscripcion?.cancel();
    _resultados.close();
    super.dispose();
  }
}
