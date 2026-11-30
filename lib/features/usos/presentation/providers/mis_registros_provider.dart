import 'package:flutter/foundation.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../dominio/uso.dart';
import '../../domain/usecases/obtener_mis_registros_usecase.dart';

enum MisRegistrosStatus {
  /// Consultando la primera página sin nada que mostrar.
  cargando,

  /// Consulta terminada; la lista puede estar vacía.
  listo,

  /// Falló la primera página y no hay nada que mostrar.
  error,
}

/// HU-AL-05: historial de usos del alumno con carga progresiva.
class MisRegistrosProvider extends ChangeNotifier {
  MisRegistrosProvider({required this.obtenerMisRegistrosUseCase});

  final ObtenerMisRegistrosUseCase obtenerMisRegistrosUseCase;

  MisRegistrosStatus _status = MisRegistrosStatus.cargando;
  List<Uso> _registros = const [];
  bool _hayMas = false;
  bool _cargandoMas = false;
  bool _consultandoInicio = false;
  String? _mensaje;
  String? _mensajeMas;

  /// Registros ya recibidos del servidor, contando los repetidos.
  int _desde = 0;
  int _consulta = 0;
  bool _disposed = false;

  MisRegistrosStatus get status => _status;
  List<Uso> get registros => _registros;
  bool get hayMas => _hayMas;
  bool get cargandoMas => _cargandoMas;

  /// Error de la primera página o de la actualización.
  String? get mensaje => _mensaje;

  /// Error al pedir más registros; los ya cargados se conservan.
  String? get mensajeMas => _mensajeMas;

  bool get estaVacio =>
      _status == MisRegistrosStatus.listo && _registros.isEmpty;

  /// Consulta desde el registro más reciente. Si ya había registros, se
  /// mantienen visibles hasta recibir los nuevos (y también si falla).
  Future<void> cargar() async {
    // Descarta la respuesta de cualquier consulta anterior en curso.
    final consulta = ++_consulta;
    _consultandoInicio = true;
    _cargandoMas = false;
    _mensaje = null;
    _mensajeMas = null;
    // Un historial vacío ya mostrado no vuelve al indicador de carga.
    if (_status == MisRegistrosStatus.error) {
      _status = MisRegistrosStatus.cargando;
    }
    _notificar();

    String? error;
    try {
      final pagina = await obtenerMisRegistrosUseCase();
      if (consulta != _consulta) return;
      _registros = List.unmodifiable(pagina.registros);
      _desde = pagina.registros.length;
      _hayMas = pagina.hayMas;
    } on AppException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'No se pudieron consultar tus registros. Inténtalo de nuevo.';
    }
    if (consulta != _consulta) return;

    _consultandoInicio = false;
    _mensaje = error;
    _status = error != null && _registros.isEmpty
        ? MisRegistrosStatus.error
        : MisRegistrosStatus.listo;
    _notificar();
  }

  /// Pide la página siguiente. Tras un error solo continúa con [reintentar],
  /// para no repetir la petición mientras el alumno sigue en el final.
  Future<void> cargarMas({bool reintentar = false}) async {
    if (!_hayMas || _cargandoMas || _consultandoInicio) return;
    if (_mensajeMas != null && !reintentar) return;

    final consulta = _consulta;
    _cargandoMas = true;
    _mensajeMas = null;
    _notificar();

    String? error;
    try {
      final pagina = await obtenerMisRegistrosUseCase(desde: _desde);
      if (consulta != _consulta) return;
      // Un uso registrado entre dos páginas recorre las posiciones y repite
      // registros que ya se tenían.
      final ids = {for (final uso in _registros) uso.id};
      final nuevos = pagina.registros.where((uso) => ids.add(uso.id)).toList();
      _registros = List.unmodifiable([..._registros, ...nuevos]);
      _desde += pagina.registros.length;
      // Una página sin nada nuevo no debe pedir otra indefinidamente.
      _hayMas = pagina.hayMas && nuevos.isNotEmpty;
    } on AppException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'No se pudieron cargar más registros. Inténtalo de nuevo.';
    }
    if (consulta != _consulta) return;

    _cargandoMas = false;
    _mensajeMas = error;
    _notificar();
  }

  void _notificar() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
