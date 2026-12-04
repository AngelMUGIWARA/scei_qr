import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../../dominio/sesion.dart';
import '../../data/local/registro_actividad.dart';
import '../providers/auth_provider.dart';

/// HU-GEN-02: cierra la sesión sola cuando
///
/// - pasan [inactividad] minutos sin tocar la pantalla (también si la app
///   estuvo en segundo plano o el sistema la cerró), o
/// - vence el token (8 h), aunque la app esté abierta.
///
/// Envuelve toda la app; los toques siguen llegando a los widgets de abajo.
class VigilanteSesion extends StatefulWidget {
  const VigilanteSesion({
    super.key,
    required this.auth,
    required this.child,
    this.registro = const RegistroActividadLocal(),
    this.inactividad = limiteInactividad,
    this.reloj = DateTime.now,
  });

  /// Definido por el equipo (HU-GEN-02).
  static const limiteInactividad = Duration(minutes: 15);

  final AuthProvider auth;
  final Widget child;
  final RegistroActividad registro;
  final Duration inactividad;
  final DateTime Function() reloj;

  @override
  State<VigilanteSesion> createState() => _VigilanteSesionState();
}

class _VigilanteSesionState extends State<VigilanteSesion>
    with WidgetsBindingObserver {
  Sesion? _sesion;
  DateTime _ultima = DateTime.now();
  Timer? _inactivo;
  Timer? _vence;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.auth.addListener(_alCambiarSesion);
    _alCambiarSesion();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.auth.removeListener(_alCambiarSesion);
    _cancelar();
    super.dispose();
  }

  void _cancelar() {
    _inactivo?.cancel();
    _vence?.cancel();
    _inactivo = null;
    _vence = null;
  }

  void _alCambiarSesion() {
    final sesion = widget.auth.session;
    if (identical(sesion, _sesion)) return;
    _sesion = sesion;
    _cancelar();
    if (sesion == null) return;
    _ultima = widget.reloj();
    if (widget.auth.sesionRestaurada) {
      // La app se abrió de nuevo: cuenta el tiempo que estuvo cerrada.
      unawaited(_revisarUltimaGuardada(sesion));
    }
    _programar();
  }

  Future<void> _revisarUltimaGuardada(Sesion sesion) async {
    DateTime? guardada;
    try {
      guardada = await widget.registro.leer();
    } catch (_) {
      return;
    }
    if (guardada == null || !identical(widget.auth.session, sesion)) return;
    if (guardada.isBefore(_ultima)) _ultima = guardada;
    _revisar();
  }

  void _programar() {
    final sesion = _sesion;
    if (sesion == null) return;
    final ahora = widget.reloj();
    _inactivo?.cancel();
    _inactivo = Timer(widget.inactividad - ahora.difference(_ultima), _revisar);
    _vence ??= Timer(sesion.expiraEn.difference(ahora), _revisar);
  }

  void _revisar() {
    final sesion = _sesion;
    if (sesion == null) return;
    final ahora = widget.reloj();
    if (!sesion.estaVigente(ahora)) {
      _cerrar(MotivoCierre.expirada);
    } else if (ahora.difference(_ultima) >= widget.inactividad) {
      _cerrar(MotivoCierre.inactividad);
    } else {
      _vence?.cancel();
      _vence = null;
      _programar();
    }
  }

  void _cerrar(MotivoCierre motivo) {
    _cancelar();
    unawaited(widget.auth.cerrarSesion(motivo: motivo));
  }

  void _actividad() {
    if (_sesion == null) return;
    _ultima = widget.reloj();
    _programar();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_sesion == null) return;
    if (state == AppLifecycleState.resumed) {
      _revisar();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      unawaited(_guardar());
    }
  }

  Future<void> _guardar() async {
    try {
      await widget.registro.guardar(_ultima);
    } catch (_) {
      // Sin almacenamiento: solo se vigila mientras la app esté abierta.
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (_) => _actividad(),
    child: widget.child,
  );
}
