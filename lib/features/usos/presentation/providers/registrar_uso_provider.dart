import 'package:flutter/foundation.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../dominio/equipo.dart';
import '../../../../dominio/uso.dart';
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
  }) : _alumnoId = registrarUsoUseCase.alumnoActual;

  final RegistrarUsoUseCase registrarUsoUseCase;
  final Equipo equipo;
  final String qrToken;

  /// Avisa que la cola de pendientes pudo cambiar tras un intento; `encolado`
  /// indica que este registro quedó en ella y hay que sincronizarlo.
  final void Function({required bool encolado})? alCambiarCola;

  /// Alumno que abrió la confirmación; los reintentos no pueden ser de otro.
  final int? _alumnoId;

  /// El mismo registro (y su clave) para la confirmación y sus reintentos.
  UsoPendiente? _pendiente;

  RegistroUsoStatus _status = RegistroUsoStatus.confirmando;
  Uso? _uso;
  String? _error;
  bool _reintentable = false;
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
    _status = RegistroUsoStatus.registrando;
    _error = null;
    _reintentable = false;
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
      _error = error.message;
      _status = RegistroUsoStatus.error;
      _notificar();
      // Si la pantalla ya se cerró, el aviso queda para el inicio.
      final pendiente = _pendiente;
      if (!_disposed && pendiente != null) {
        await registrarUsoUseCase.avisoMostrado(pendiente);
      }
    } catch (_) {
      encolado = true;
      _error = 'No se pudo registrar el uso. Inténtalo de nuevo.';
      _reintentable = true;
      _status = RegistroUsoStatus.error;
    } finally {
      _enviando = false;
      alCambiarCola?.call(encolado: encolado);
      _notificar();
    }
  }

  Future<void> reintentar() => confirmar();

  void _notificar() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
