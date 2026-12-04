import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/push/push_service.dart';
import '../../../dominio/aviso_push.dart';
import '../../../dominio/rol.dart';
import '../../../dominio/sesion.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../../usos/presentation/providers/cambios_de_uso.dart';
import '../domain/notificaciones_repository.dart';
import 'abrir_incidencia_screen.dart';

/// HU-AL-09 y HU-ST-08: une las notificaciones con la sesión.
///
/// - Al iniciar sesión un alumno o soporte, pide permiso (una vez) y registra
///   el teléfono; si Firebase renueva el token, lo vuelve a registrar.
/// - Al cerrar sesión, lo quita (sin red, la sesión se cierra igual).
/// - Al tocar una notificación abre el detalle, solo con la cuenta a la que
///   va dirigida. Sin sesión, espera a que se inicie.
/// - Con la app abierta, la muestra como aviso con "Ver".
/// - HU-AL-04: el aviso de que se cerró un uso no abre ningún detalle; solo
///   actualiza el uso activo del alumno.
class CoordinadorPush {
  CoordinadorPush({
    required this.push,
    required this.notificaciones,
    required this.permiso,
    required this.auth,
    required this.navegador,
    required this.mensajes,
    this.cambiosDeUso,
  });

  static const otraCuenta = 'Esta notificación es para otra cuenta.';

  final PushService push;
  final NotificacionesRepository notificaciones;
  final PermisoNotificaciones permiso;
  final AuthProvider auth;
  final GlobalKey<NavigatorState> navegador;
  final GlobalKey<ScaffoldMessengerState> mensajes;
  final CambiosDeUso? cambiosDeUso;

  final List<StreamSubscription<Object>> _suscripciones = [];
  int? _registradoPara;
  AvisoPush? _pendiente;

  Future<void> iniciar() async {
    auth.addListener(_alCambiarSesion);
    _suscripciones
      ..add(push.abiertos.listen(_abrir))
      ..add(push.recibidos.listen(_mostrar))
      ..add(push.tokenRenovado.listen(_renovado));
    _alCambiarSesion();
    final inicial = await push.inicial();
    if (inicial != null) _abrir(inicial);
  }

  void dispose() {
    auth.removeListener(_alCambiarSesion);
    for (final s in _suscripciones) {
      s.cancel();
    }
  }

  static bool _recibe(Sesion? sesion) =>
      sesion != null &&
      (sesion.rol == Rol.alumno || sesion.rol == Rol.soporteTecnico);

  void _alCambiarSesion() {
    final sesion = auth.session;
    if (!_recibe(sesion)) {
      _registradoPara = null;
    } else if (_registradoPara != sesion!.usuarioId) {
      _registradoPara = sesion.usuarioId;
      unawaited(_registrar());
    }
    final pendiente = _pendiente;
    if (pendiente != null && sesion != null) {
      _pendiente = null;
      _abrir(pendiente);
    }
  }

  Future<void> _registrar({String? token}) async {
    try {
      if (!await permiso.yaSePidio()) {
        await permiso.marcarPedido();
        await push.pedirPermiso();
      }
      final telefono = token ?? await push.token();
      if (telefono == null || telefono.isEmpty) return;
      await notificaciones.registrar(telefono);
    } catch (_) {
      // Sin red o sin Firebase: la app sigue igual; se reintenta al volver a
      // iniciar sesión o cuando Firebase renueve el token.
    }
  }

  void _renovado(String token) {
    if (_recibe(auth.session)) unawaited(_registrar(token: token));
  }

  void _abrir(AvisoPush aviso) {
    final sesion = auth.session;
    if (sesion == null) {
      _pendiente = aviso;
      return;
    }
    if (sesion.usuarioId != aviso.usuarioId) {
      _avisar(const SnackBar(content: Text(otraCuenta)));
      return;
    }
    if (aviso.tipo == TipoAviso.uso) {
      cambiosDeUso?.avisar();
      return;
    }
    // Después del cuadro: así no lo reemplaza la navegación del inicio de
    // sesión o de la pantalla de arranque.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        navegador.currentState?.push(AbrirIncidenciaScreen.ruta(aviso));
      })
      ..scheduleFrame();
  }

  void _mostrar(AvisoPush aviso) {
    if (auth.session?.usuarioId != aviso.usuarioId) return;
    final esDeUso = aviso.tipo == TipoAviso.uso;
    if (esDeUso) cambiosDeUso?.avisar();
    final texto = [
      aviso.titulo,
      aviso.cuerpo,
    ].whereType<String>().where((t) => t.trim().isNotEmpty).join('\n');
    _avisar(
      SnackBar(
        key: const Key('aviso_push'),
        content: Text(texto.isEmpty ? 'Tienes una notificación' : texto),
        duration: const Duration(seconds: 6),
        action: esDeUso
            ? null
            : SnackBarAction(label: 'Ver', onPressed: () => _abrir(aviso)),
      ),
    );
  }

  void _avisar(SnackBar aviso) {
    mensajes.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(aviso);
  }
}
