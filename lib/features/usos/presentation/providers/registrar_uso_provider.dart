import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/registrar_error.dart';
import '../../../../dominio/equipo.dart';
import '../../../../dominio/uso.dart';
import '../../domain/resultado_sincronizacion.dart';
import '../../domain/usecases/registrar_uso_usecase.dart';
import '../../domain/uso_pendiente.dart';

enum RegistroUsoStatus {
  confirmando,
  registrando,
  registrado,

  /// Sin conexión: el registro quedó guardado localmente para sincronizarse.
  pendiente,
  error,
}

class RegistrarUsoProvider extends ChangeNotifier {
  RegistrarUsoProvider({
    required this.registrarUsoUseCase,
    required this.equipo,
    required this.qrToken,
    this.alCambiarCola,
    this.registrarError = registrarErrorEnLog,
    Stream<ResultadoSincronizacion>? resultados,
  }) : _alumnoId = registrarUsoUseCase.alumnoActual {
    _suscripcion = resultados?.listen(_alSincronizar);
  }

  final RegistrarUsoUseCase registrarUsoUseCase;
  final Equipo equipo;
  final String qrToken;

  /// Avisa que la cola de pendientes pudo cambiar tras un intento; `encolado`
  /// indica que este registro quedó en ella y hay que sincronizarlo.
  final Future<void> Function({required bool encolado})? alCambiarCola;

  final RegistrarError registrarError;

  /// Alumno que abrió la confirmación; los reintentos no pueden ser de otro.
  final int? _alumnoId;

  StreamSubscription<ResultadoSincronizacion>? _suscripcion;

  /// Resultado de la sincronización que llegó durante un envío propio.
  ResultadoSincronizacion? _resultadoEnEspera;

  /// El mismo registro (y su clave) para la confirmación y sus reintentos.
  UsoPendiente? _pendiente;

  RegistroUsoStatus _status = RegistroUsoStatus.confirmando;
  Uso? _uso;
  String? _error;
  bool _reintentable = false;
  bool _rechazado = false;
  bool _enviando = false;
  bool _disposed = false;

  RegistroUsoStatus get status => _status;
  Uso? get uso => _uso;
  String? get error => _error;
  bool get reintentable => _reintentable;
  bool get enviando => _enviando;

  Future<void> confirmar() async {
    if (_enviando) return;

    _enviando = true;
    _resultadoEnEspera = null;
    _status = RegistroUsoStatus.registrando;
    _error = null;
    _reintentable = false;
    _rechazado = false;
    _notificar();
    var encolado = false;

    try {
      final pendiente = _pendiente ??= await registrarUsoUseCase.preparar(
        qrToken: qrToken,
        equipo: equipo,
        alumnoId: _alumnoId,
      );
      final resultado = await registrarUsoUseCase(pendiente);

      if (resultado.esPendiente) {
        _uso = null;
        _pendiente = resultado.pendiente;
        encolado = true;
        _status = RegistroUsoStatus.pendiente;
      } else {
        _uso = resultado.uso;
        _status = RegistroUsoStatus.registrado;
      }
    } on NetworkException catch (error) {
      _error = error.message;
      _reintentable = true;
      _status = RegistroUsoStatus.error;
    } on ServerException catch (error) {
      encolado = true;
      _error = error.message;
      _reintentable = true;
      _status = RegistroUsoStatus.error;
    } on PersistenciaException catch (error) {
      _error = error.message;
      _reintentable = true;
      _status = RegistroUsoStatus.error;
    } on AuthException catch (error) {
      encolado = true;
      _error = error.message;
      _status = RegistroUsoStatus.error;
    } on AppException catch (error) {
      _mostrarRechazo(error.message);
    } catch (error, pila) {
      registrarError('Registrar uso', error, pila);
      encolado = true;
      _error = 'No se pudo registrar el uso. Inténtalo de nuevo.';
      _reintentable = true;
      _status = RegistroUsoStatus.error;
    } finally {
      _enviando = false;
      final enEspera = _resultadoEnEspera;
      _resultadoEnEspera = null;
      if (enEspera != null) _aplicar(enEspera);
      _notificar();
      unawaited(_avisarCola(encolado: encolado));
    }
  }

  Future<void> reintentar() => confirmar();

  /// El alumno salió de la pantalla después de ver el rechazo: ya no hace falta
  /// repetirlo en el inicio. Hasta entonces el aviso sigue guardado.
  Future<void> avisoVisto() async {
    final pendiente = _pendiente;
    if (!_rechazado || pendiente == null) return;
    _rechazado = false;
    await registrarUsoUseCase.avisoMostrado(pendiente);
    await _avisarCola(encolado: false);
  }

  /// No se espera al confirmar: sincronizar puede tardar y no cambia este
  /// resultado. Un fallo aquí tampoco, así que no se propaga.
  Future<void> _avisarCola({required bool encolado}) async {
    try {
      await alCambiarCola?.call(encolado: encolado);
    } catch (error, pila) {
      registrarError('Refrescar usos pendientes', error, pila);
      // La cola sigue guardada y se vuelve a leer con la siguiente señal.
    }
  }

  void _alSincronizar(ResultadoSincronizacion resultado) {
    if (_enviando) {
      if (_incluyeEste(resultado)) _resultadoEnEspera = resultado;
      return;
    }
    _aplicar(resultado);
    _notificar();
  }

  bool _esEste(UsoPendiente otro) =>
      otro.idempotencyKey == _pendiente?.idempotencyKey;

  bool _incluyeEste(ResultadoSincronizacion resultado) =>
      resultado.confirmados.any((item) => _esEste(item.pendiente)) ||
      resultado.descartados.any((item) => _esEste(item.pendiente));

  /// Pasa a la pantalla lo que el servidor respondió al sincronizar. No cambia
  /// una respuesta definitiva que ya se esté mostrando.
  void _aplicar(ResultadoSincronizacion resultado) {
    final sinRespuesta =
        _status == RegistroUsoStatus.pendiente ||
        (_status == RegistroUsoStatus.error && !_rechazado);
    if (!sinRespuesta) return;

    for (final confirmado in resultado.confirmados) {
      if (!_esEste(confirmado.pendiente)) continue;
      if (confirmado.uso.estaActivo) {
        _uso = confirmado.uso;
        _error = null;
        _reintentable = false;
        _status = RegistroUsoStatus.registrado;
      } else {
        // La clave era de un uso anterior: el reintento inicia uno nuevo.
        _pendiente = null;
        _error = 'Ese registro era de un uso ya finalizado. Inténtalo de nuevo.';
        _reintentable = true;
        _status = RegistroUsoStatus.error;
      }
      return;
    }

    for (final descartado in resultado.descartados) {
      if (!_esEste(descartado.pendiente)) continue;
      _mostrarRechazo(descartado.motivo);
      return;
    }
  }

  void _mostrarRechazo(String motivo) {
    _error = motivo;
    _reintentable = false;
    _rechazado = true;
    _status = RegistroUsoStatus.error;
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
