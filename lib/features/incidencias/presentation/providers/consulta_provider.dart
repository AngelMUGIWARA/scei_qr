import 'package:flutter/foundation.dart';

import '../../../../core/errors/app_exception.dart';

enum ConsultaStatus {
  /// Primera consulta, sin nada que mostrar.
  cargando,

  /// Hay datos que mostrar.
  listo,

  /// Falló y no hay datos que mostrar.
  error,
}

/// HU-AL-07: consulta que se puede actualizar a mano. Si una actualización
/// falla, conserva los datos anteriores.
class ConsultaProvider<T> extends ChangeNotifier {
  ConsultaProvider(this._consultar);

  final Future<T> Function() _consultar;

  ConsultaStatus _status = ConsultaStatus.cargando;
  T? _datos;
  String? _mensaje;
  int _consulta = 0;
  bool _disposed = false;

  ConsultaStatus get status => _status;

  /// No es nulo cuando [status] es [ConsultaStatus.listo].
  T? get datos => _datos;

  /// Error de la última consulta.
  String? get mensaje => _mensaje;

  /// Muestra datos ya recibidos por otra vía.
  @protected
  void mostrar(T datos) {
    _datos = datos;
    _mensaje = null;
    _status = ConsultaStatus.listo;
    notificar();
  }

  /// Consulta otra cosa: lo mostrado ya no corresponde y se retira.
  @protected
  Future<void> reiniciar() {
    _datos = null;
    return cargar();
  }

  Future<void> cargar() async {
    // Si hay varias consultas a la vez, solo cuenta la más reciente.
    final consulta = ++_consulta;
    _mensaje = null;
    if (_datos == null) _status = ConsultaStatus.cargando;
    notificar();

    String? error;
    try {
      final datos = await _consultar();
      if (consulta != _consulta) return;
      _datos = datos;
    } on AuthException catch (e) {
      error = e.message;
      // Sin sesión no se conservan datos de la cuenta en pantalla.
      if (consulta == _consulta) _datos = null;
    } on ForbiddenException catch (e) {
      error = e.message;
      if (consulta == _consulta) _datos = null;
    } on AppException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'No se pudo consultar la información. Inténtalo de nuevo.';
    }
    if (consulta != _consulta) return;

    _mensaje = error;
    _status = _datos == null ? ConsultaStatus.error : ConsultaStatus.listo;
    notificar();
  }

  @protected
  void notificar() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
