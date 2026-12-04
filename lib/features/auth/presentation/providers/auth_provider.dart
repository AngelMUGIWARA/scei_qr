import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../dominio/sesion.dart';
import '../../domain/usecases/login_usecase.dart';
import '../../domain/usecases/restore_session_usecase.dart';
import '../../domain/usecases/cerrar_sesion_usecase.dart';

/// Estados de la sesión (arquitectura-login-sesion §2, patrón Provider).
enum AuthStatus { initial, loading, authenticated, unauthenticated, error }

/// HU-GEN-02: por qué se cerró la sesión. Salvo [usuario], el login lo explica.
enum MotivoCierre {
  usuario(null),
  inactividad('Tu sesión se cerró por inactividad. Inicia sesión de nuevo.'),
  expirada('Tu sesión expiró. Inicia sesión de nuevo.');

  const MotivoCierre(this.aviso);

  final String? aviso;
}

/// Estado global de autenticación (HU-AL-01 / HU-ST-01 / HU-AD-01).
///
/// La UI solo observa este ChangeNotifier; nunca habla con HTTP ni con el
/// almacenamiento directamente. [session] es la misma [Sesion] que consume
/// el guard de acceso de HU-GEN-01.
class AuthProvider extends ChangeNotifier {
  AuthProvider({
    required this.loginUseCase,
    required this.restoreSessionUseCase,
    required this.cerrarSesionUseCase,
  });

  final LoginUseCase loginUseCase;
  final RestoreSessionUseCase restoreSessionUseCase;
  final CerrarSesionUseCase cerrarSesionUseCase;

  AuthStatus _status = AuthStatus.initial;
  Sesion? _session;
  String? _errorMessage;
  String? _avisoCierre;
  bool _cerrando = false;
  bool _restaurada = false;

  AuthStatus get status => _status;
  Sesion? get session => _session;
  String? get errorMessage => _errorMessage;

  /// HU-GEN-02: por qué se cerró la sesión sin que el usuario lo pidiera.
  String? get avisoCierre => _avisoCierre;

  /// HU-GEN-02: la sesión actual se recuperó al abrir la app (no hubo login).
  bool get sesionRestaurada => _restaurada;

  bool get isAuthenticated => _status == AuthStatus.authenticated;
  bool get isLoading => _status == AuthStatus.loading;

  /// Restaura la sesión persistida al arrancar la app.
  Future<void> restoreSession() async {
    _status = AuthStatus.loading;
    _errorMessage = null;
    notifyListeners();

    _session = await restoreSessionUseCase();
    _restaurada = _session != null;

    _status = _session != null
        ? AuthStatus.authenticated
        : AuthStatus.unauthenticated;
    notifyListeners();
  }

  /// Intenta iniciar sesión. Devuelve `true` si tuvo éxito.
  ///
  /// Cualquier fallo deja un [errorMessage] **genérico** (CA HU-AL-01).
  Future<bool> login(String username, String password) async {
    _status = AuthStatus.loading;
    _errorMessage = null;
    _avisoCierre = null;
    notifyListeners();

    try {
      _session = await loginUseCase(username, password);
      _restaurada = false;
      _status = AuthStatus.authenticated;
      notifyListeners();
      return true;
    } on AppException catch (e) {
      _session = null;
      _status = AuthStatus.error;
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } catch (_) {
      _session = null;
      _status = AuthStatus.error;
      _errorMessage = 'Usuario o contraseña incorrectos';
      notifyListeners();
      return false;
    }
  }

  /// Limpia el mensaje de error sin cambiar el estado (p. ej. al editar el form).
  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  /// Cierra la sesión local (HU-GEN-02).
  ///
  /// Borra el token persistido y deja la sesión en `null`; la UI observa el
  /// cambio y las rutas protegidas dejan de ser accesibles (no se puede volver
  /// con el botón "atrás" porque se limpia la pila de navegación).
  ///
  /// Con [MotivoCierre.expirada] no se avisa al servidor: el token ya no
  /// sirve. Si ya se está cerrando, no se repite.
  Future<void> cerrarSesion({
    MotivoCierre motivo = MotivoCierre.usuario,
  }) async {
    final sesion = _session;
    if (_cerrando || sesion == null && motivo != MotivoCierre.usuario) return;
    _cerrando = true;
    try {
      await _cerrar(motivo);
    } finally {
      _cerrando = false;
    }
  }

  /// HU-GEN-02: el servidor rechazó [token] (vencido o revocado). Solo cierra
  /// si es el de la sesión actual: una respuesta tardía de una sesión anterior
  /// no cierra la nueva.
  void sesionNoAutorizada(String token) {
    if (_session?.token != token) return;
    unawaited(cerrarSesion(motivo: MotivoCierre.expirada));
  }

  Future<void> _cerrar(MotivoCierre motivo) async {
    // El servidor invalida el token y deja de enviar notificaciones a este
    // teléfono (HU-GEN-02, HU-AL-09 y HU-ST-08).
    try {
      await cerrarSesionUseCase(
        avisarServidor: motivo != MotivoCierre.expirada,
      );
    } catch (_) {
      // El almacenamiento seguro puede no estar disponible: aun así se cierra
      // la sesión en memoria para no dejar la app en un estado intermedio.
    }

    _session = null;
    _status = AuthStatus.unauthenticated;
    _errorMessage = null;
    _avisoCierre = motivo.aviso;
    notifyListeners();
  }
}
