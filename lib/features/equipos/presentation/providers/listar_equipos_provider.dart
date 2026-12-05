import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../dominio/equipo.dart';
import '../../domain/usecases/cambiar_estado_equipo_usecase.dart';
import '../../domain/usecases/listar_equipos_usecase.dart';

enum ListarEquiposStatus { inicial, cargando, cargado, error }

class ListarEquiposProvider extends ChangeNotifier {
  /// Valor del filtro de laboratorio para los equipos que no tienen uno.
  static const sinLaboratorio = '';

  ListarEquiposProvider({
    required this.listarEquiposUseCase,
    required this.cambiarEstadoEquipoUseCase,
    this.debounce = const Duration(milliseconds: 350),
  });

  final ListarEquiposUseCase listarEquiposUseCase;
  final CambiarEstadoEquipoUseCase cambiarEstadoEquipoUseCase;
  final Duration debounce;

  ListarEquiposStatus _status = ListarEquiposStatus.inicial;
  List<Equipo> _equipos = const [];
  String? _errorMessage;
  String _busqueda = '';
  String _ubicacion = '';
  String? _laboratorio;
  bool? _activo;
  bool _refrescando = false;
  int? _procesandoId;
  String? _mensajeAccion;
  String? _errorAccion;
  Timer? _debounceTimer;
  int _peticionActual = 0;
  bool _disposed = false;

  ListarEquiposStatus get status => _status;

  /// HU-AD-05: el laboratorio se filtra sobre lo que ya trajo el servidor,
  /// por coincidencia exacta (el filtro del servidor es parcial).
  List<Equipo> get equipos {
    final laboratorio = _laboratorio;
    if (laboratorio == null) return _equipos;
    return [
      for (final equipo in _equipos)
        if (_laboratorioDe(equipo) == laboratorio) equipo,
    ];
  }

  /// Laboratorio elegido; `null` es "Todos" y [sinLaboratorio] los que no
  /// tienen uno.
  String? get laboratorio => _laboratorio;

  /// Laboratorios de los equipos cargados. El elegido se conserva aunque
  /// otro filtro deje de traer sus equipos.
  List<String> get laboratorios => {
    for (final equipo in _equipos)
      if (_laboratorioDe(equipo).isNotEmpty) _laboratorioDe(equipo),
    if ((_laboratorio ?? '').isNotEmpty) _laboratorio!,
  }.toList()..sort();

  /// Si hay equipos sin laboratorio (dados de alta antes de que fuera
  /// obligatorio) o ese filtro está elegido.
  bool get haySinLaboratorio =>
      _laboratorio == sinLaboratorio ||
      _equipos.any((equipo) => _laboratorioDe(equipo).isEmpty);
  String? get errorMessage => _errorMessage;
  String get busqueda => _busqueda;
  String get ubicacion => _ubicacion;
  bool? get activo => _activo;
  bool get refrescando => _refrescando;
  int? get procesandoId => _procesandoId;
  String? get mensajeAccion => _mensajeAccion;
  String? get errorAccion => _errorAccion;
  bool get cargando => _status == ListarEquiposStatus.cargando;
  bool get hayError => _status == ListarEquiposStatus.error;
  bool get hayFiltros =>
      _busqueda.trim().isNotEmpty ||
      _ubicacion.trim().isNotEmpty ||
      _laboratorio != null ||
      _activo != null;
  bool get vacio => _status == ListarEquiposStatus.cargado && equipos.isEmpty;

  Future<void> cargar({bool mostrarCarga = true}) async {
    final peticion = ++_peticionActual;
    if (mostrarCarga) {
      _status = ListarEquiposStatus.cargando;
    } else {
      _refrescando = true;
    }
    _errorMessage = null;
    _notificar();

    try {
      final equipos = await listarEquiposUseCase(
        q: _busqueda,
        ubicacion: _ubicacion,
        activo: _activo,
      );
      if (peticion != _peticionActual) return;
      _equipos = equipos;
      _status = ListarEquiposStatus.cargado;
    } on AppException catch (error) {
      if (peticion != _peticionActual) return;
      _errorMessage = error.message;
      _status = ListarEquiposStatus.error;
    } catch (_) {
      if (peticion != _peticionActual) return;
      _errorMessage = 'No se pudieron cargar los equipos. Inténtalo de nuevo.';
      _status = ListarEquiposStatus.error;
    } finally {
      if (peticion == _peticionActual) {
        _refrescando = false;
        _notificar();
      }
    }
  }

  void actualizarBusqueda(String value) {
    if (value == _busqueda) return;
    _busqueda = value;
    _programarCarga();
  }

  void actualizarUbicacion(String value) {
    if (value == _ubicacion) return;
    _ubicacion = value;
    _programarCarga();
  }

  void actualizarLaboratorio(String? value) {
    if (value == _laboratorio) return;
    _laboratorio = value;
    _notificar();
  }

  void actualizarEstado(bool? value) {
    if (value == _activo) return;
    _activo = value;
    _debounceTimer?.cancel();
    cargar();
  }

  void limpiarFiltros() {
    if (!hayFiltros) return;
    _busqueda = '';
    _ubicacion = '';
    _laboratorio = null;
    _activo = null;
    _debounceTimer?.cancel();
    cargar();
  }

  Future<bool> cambiarEstado(Equipo equipo) async {
    if (_procesandoId != null) return false;

    _procesandoId = equipo.id;
    _mensajeAccion = null;
    _errorAccion = null;
    _notificar();

    try {
      final actualizado = await cambiarEstadoEquipoUseCase(
        equipo.id,
        activo: !equipo.activo,
      );
      _mensajeAccion = actualizado.activo
          ? 'Equipo ${actualizado.identificador} reactivado.'
          : 'Equipo ${actualizado.identificador} dado de baja.';
      await cargar(mostrarCarga: false);
      return true;
    } on AppException catch (error) {
      _errorAccion = error.message;
      return false;
    } catch (_) {
      _errorAccion =
          'No se pudo cambiar el estado del equipo. Inténtalo de nuevo.';
      return false;
    } finally {
      _procesandoId = null;
      _notificar();
    }
  }

  void limpiarMensajes() {
    if (_mensajeAccion == null && _errorAccion == null) return;
    _mensajeAccion = null;
    _errorAccion = null;
    _notificar();
  }

  void _programarCarga() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounce, () {
      if (!_disposed) cargar();
    });
  }

  static String _laboratorioDe(Equipo equipo) =>
      (equipo.laboratorio ?? '').trim();

  void _notificar() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    super.dispose();
  }
}
