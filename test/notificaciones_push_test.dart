// HU-AL-09 y HU-ST-08: notificaciones push del alumno y de soporte.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:scei_qr/core/errors/app_exception.dart';
import 'package:scei_qr/core/push/push_service.dart';
import 'package:scei_qr/dominio/aviso_push.dart';
import 'package:scei_qr/dominio/incidencia.dart';
import 'package:scei_qr/dominio/rol.dart';
import 'package:scei_qr/dominio/sesion.dart';
import 'package:scei_qr/features/auth/domain/usecases/cerrar_sesion_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/login_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/restore_session_usecase.dart';
import 'package:scei_qr/features/auth/presentation/providers/auth_provider.dart';
import 'package:scei_qr/features/incidencias/domain/repositories/incidencias_repository.dart';
import 'package:scei_qr/features/incidencias/presentation/screens/detalle_incidencia_screen.dart';
import 'package:scei_qr/features/incidencias/presentation/screens/detalle_reporte_screen.dart';
import 'package:scei_qr/features/notificaciones/data/http_notificaciones_repository.dart';
import 'package:scei_qr/features/notificaciones/domain/notificaciones_repository.dart';
import 'package:scei_qr/features/notificaciones/presentation/abrir_incidencia_screen.dart';
import 'package:scei_qr/features/notificaciones/presentation/coordinador_push.dart';

import 'fakes_auth.dart';
import 'fakes_incidencias.dart';

const _base = 'https://api.test/api/v1';

class _Push implements PushService {
  final abiertosCtl = StreamController<AvisoPush>.broadcast();
  final recibidosCtl = StreamController<AvisoPush>.broadcast();
  final renovadoCtl = StreamController<String>.broadcast();
  String? telefono = 'tel-1';
  AvisoPush? alAbrir;
  int permisos = 0;

  @override
  Future<bool> pedirPermiso() async {
    permisos++;
    return true;
  }

  @override
  Future<String?> token() async => telefono;

  @override
  Stream<String> get tokenRenovado => renovadoCtl.stream;

  @override
  Stream<AvisoPush> get abiertos => abiertosCtl.stream;

  @override
  Stream<AvisoPush> get recibidos => recibidosCtl.stream;

  @override
  Future<AvisoPush?> inicial() async => alAbrir;
}

class _Notificaciones implements NotificacionesRepository {
  final List<String> registrados = [];
  int quitados = 0;
  Object? error;
  Completer<void>? esperaQuitar;

  @override
  Future<void> registrar(String tokenTelefono) async {
    final fallo = error;
    if (fallo != null) throw fallo;
    registrados.add(tokenTelefono);
  }

  @override
  Future<void> quitar() async {
    quitados++;
    await esperaQuitar?.future;
    final fallo = error;
    if (fallo != null) throw fallo;
  }
}

class _Permiso implements PermisoNotificaciones {
  bool pedido = false;

  @override
  Future<bool> yaSePidio() async => pedido;

  @override
  Future<void> marcarPedido() async => pedido = true;
}

/// Detalle que puede tardar hasta completar [espera].
class _Lento extends FakeIncidenciasRepository {
  Completer<void>? espera;

  @override
  Future<Incidencia> obtenerDetalle(int incidenciaId) async {
    await espera?.future;
    return super.obtenerDetalle(incidenciaId);
  }
}

AvisoPush _aviso({
  TipoAviso tipo = TipoAviso.reporte,
  int usuario = 1,
  int id = 42,
}) => AvisoPush(
  tipo: tipo,
  incidenciaId: id,
  usuarioId: usuario,
  titulo: 'Tu reporte INC-2026-0042 está en atención',
  cuerpo: 'LAB-PC-001 · Lab 1 — Lo atiende Carlos',
);

AuthProvider _auth(FakeAuthRepository sesiones) => AuthProvider(
  loginUseCase: LoginUseCase(sesiones),
  restoreSessionUseCase: RestoreSessionUseCase(sesiones),
  cerrarSesionUseCase: CerrarSesionUseCase(sesiones),
);

/// Usuario "N" inicia sesión con el id N; el rol se elige por nombre.
FakeAuthRepository _sesiones() => FakeAuthRepository(
  alLogin: (usuario, _) async {
    final (id, rol) = switch (usuario) {
      'alumno' => (1, Rol.alumno),
      'otro' => (2, Rol.alumno),
      'soporte' => (3, Rol.soporteTecnico),
      _ => (4, Rol.administrador),
    };
    return Sesion(
      token: 'jwt-$usuario',
      rol: rol,
      expiraEn: DateTime.now().add(const Duration(hours: 8)),
      usuarioId: id,
      username: usuario,
      nombreCompleto: 'Persona $usuario',
    );
  },
);

void main() {
  group('AvisoPush.deDatos', () {
    test('lee tipo, incidencia y destinatario', () {
      final aviso = AvisoPush.deDatos(
        {'tipo': 'incidencia', 'incidenciaId': '7', 'usuarioId': '3'},
        titulo: 'Nueva incidencia',
        cuerpo: 'LAB',
      )!;
      expect(aviso.tipo, TipoAviso.incidencia);
      expect(aviso.incidenciaId, 7);
      expect(aviso.usuarioId, 3);
      expect(aviso.titulo, 'Nueva incidencia');
      expect(aviso.cuerpo, 'LAB');
      expect(
        AvisoPush.deDatos({
          'tipo': 'reporte',
          'incidenciaId': '1',
          'usuarioId': '1',
        })!.tipo,
        TipoAviso.reporte,
      );
    });

    test('incompletos o ajenos no son avisos', () {
      for (final datos in <Map<String, dynamic>>[
        {},
        {'tipo': 'otra', 'incidenciaId': '1', 'usuarioId': '1'},
        {'tipo': 'reporte', 'usuarioId': '1'},
        {'tipo': 'reporte', 'incidenciaId': '1'},
        {'tipo': 'reporte', 'incidenciaId': 'x', 'usuarioId': '1'},
        {'tipo': 'reporte', 'incidenciaId': '0', 'usuarioId': '1'},
        {'tipo': 'reporte', 'incidenciaId': '1', 'usuarioId': '0'},
      ]) {
        expect(AvisoPush.deDatos(datos), isNull, reason: '$datos');
      }
    });
  });

  group('PushDesactivado', () {
    test('no hace nada', () async {
      const push = PushDesactivado();
      expect(await push.pedirPermiso(), isFalse);
      expect(await push.token(), isNull);
      expect(await push.inicial(), isNull);
      expect(await push.abiertos.isEmpty, isTrue);
      expect(await push.recibidos.isEmpty, isTrue);
      expect(await push.tokenRenovado.isEmpty, isTrue);
    });
  });

  group('HttpNotificacionesRepository', () {
    late http.Request pedido;

    HttpNotificacionesRepository repo(
      http.Response respuesta, {
      String? token = 'jwt',
    }) => HttpNotificacionesRepository(
      baseUrl: '$_base/',
      tokenProvider: () async => token,
      client: MockClient((request) async {
        pedido = request;
        return respuesta;
      }),
    );

    test('registra el teléfono', () async {
      await repo(http.Response('{}', 201)).registrar('tel-1');
      expect(pedido.method, 'POST');
      expect(pedido.url.toString(), '$_base/notificaciones/token');
      expect(pedido.headers['Authorization'], 'Bearer jwt');
      expect(pedido.headers['Content-Type'], startsWith('application/json'));
      expect(jsonDecode(pedido.body), {'token': 'tel-1'});
    });

    test('lo quita', () async {
      await repo(http.Response('', 204)).quitar();
      expect(pedido.method, 'DELETE');
      expect(pedido.url.toString(), '$_base/notificaciones/token');
    });

    Future<Object?> fallo(http.Response r, {String? token = 'jwt'}) => repo(
      r,
      token: token,
    ).registrar('t').then<Object?>((_) => null, onError: (Object e) => e);

    test('errores', () async {
      expect(await fallo(http.Response('', 401)), isA<AuthException>());
      expect(await fallo(http.Response('', 400)), isA<ValidationException>());
      expect(await fallo(http.Response('', 422)), isA<ValidationException>());
      expect(await fallo(http.Response('', 500)), isA<ServerException>());
      expect(await fallo(http.Response('', 200)), isA<ServerException>());
      expect(
        await fallo(http.Response('', 201), token: null),
        isA<AuthException>(),
      );
      expect(
        await fallo(http.Response('', 201), token: ''),
        isA<AuthException>(),
      );
      final red = HttpNotificacionesRepository(
        baseUrl: _base,
        tokenProvider: () async => 'jwt',
        client: MockClient((_) async => throw http.ClientException('x')),
      );
      expect(
        await red.quitar().then<Object?>((_) => null, onError: (Object e) => e),
        isA<NetworkException>(),
      );
      expect(
        await repo(http.Response('', 200))
            .quitar()
            .then<Object?>((_) => null, onError: (Object e) => e),
        isA<ServerException>(),
      );
    });
  });

  group('AuthProvider.antesDeCerrar', () {
    test(
      'recibe la sesión antes de cerrarla; si falla, se cierra igual',
      () async {
        final sesiones = _sesiones();
        final auth = _auth(sesiones);
        await auth.login('alumno', 'Password123!');
        final vistas = <(int, int)>[];
        auth.antesDeCerrar = (sesion) async {
          vistas.add((sesion.usuarioId, sesiones.cerrarSesionLlamadas));
          throw StateError('sin red');
        };
        await auth.cerrarSesion();
        expect(vistas, [(1, 0)]);
        expect(auth.session, isNull);
        expect(sesiones.cerrarSesionLlamadas, 1);
        // Sin sesión no se llama.
        await auth.cerrarSesion();
        expect(vistas, hasLength(1));
      },
    );
  });

  group('CoordinadorPush', () {
    late _Push push;
    late _Notificaciones notificaciones;
    late _Permiso permiso;
    late AuthProvider auth;
    late FakeIncidenciasRepository incidencias;
    late GlobalKey<NavigatorState> navegador;
    late GlobalKey<ScaffoldMessengerState> mensajes;
    late CoordinadorPush coordinador;

    Future<void> montar(
      WidgetTester tester, {
      String? usuario,
      AvisoPush? alAbrir,
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      push = _Push()..alAbrir = alAbrir;
      notificaciones = _Notificaciones();
      permiso = _Permiso();
      auth = _auth(_sesiones());
      incidencias = FakeIncidenciasRepository()..detalle = incidenciaDePrueba();
      navegador = GlobalKey<NavigatorState>();
      mensajes = GlobalKey<ScaffoldMessengerState>();
      if (usuario != null) await auth.login(usuario, 'Password123!');
      coordinador = CoordinadorPush(
        push: push,
        notificaciones: notificaciones,
        permiso: permiso,
        auth: auth,
        navegador: navegador,
        mensajes: mensajes,
      );
      addTearDown(coordinador.dispose);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<IncidenciasRepository>.value(value: incidencias),
            ChangeNotifierProvider.value(value: auth),
          ],
          child: MaterialApp(
            navigatorKey: navegador,
            scaffoldMessengerKey: mensajes,
            home: const Scaffold(body: Text('inicio')),
          ),
        ),
      );
      await coordinador.iniciar();
      await tester.pumpAndSettle();
    }

    testWidgets('el alumno registra su teléfono y el permiso se pide una vez', (
      tester,
    ) async {
      await montar(tester, usuario: 'alumno');
      expect(push.permisos, 1);
      expect(permiso.pedido, isTrue);
      expect(notificaciones.registrados, ['tel-1']);
      // Cerrar e iniciar otra vez: se registra, pero no se vuelve a pedir.
      await auth.cerrarSesion();
      await auth.login('alumno', 'Password123!');
      await tester.pumpAndSettle();
      expect(push.permisos, 1);
      expect(notificaciones.registrados, ['tel-1', 'tel-1']);
    });

    testWidgets('soporte también; el administrador no', (tester) async {
      await montar(tester, usuario: 'soporte');
      expect(notificaciones.registrados, ['tel-1']);
      await auth.cerrarSesion();
      await auth.login('admin', 'Password123!');
      await tester.pumpAndSettle();
      expect(notificaciones.registrados, ['tel-1']);
      expect(notificaciones.quitados, 1);
      // Cerrar la sesión del administrador no toca el token.
      await auth.cerrarSesion();
      expect(notificaciones.quitados, 1);
    });

    testWidgets('cambiar de cuenta registra para la nueva', (tester) async {
      await montar(tester, usuario: 'alumno');
      await auth.login('otro', 'Password123!');
      await tester.pumpAndSettle();
      expect(notificaciones.registrados, ['tel-1', 'tel-1']);
      // Notificar de nuevo con la misma sesión no repite.
      auth.clearError();
      await auth.login('otro', 'Password123!');
      await tester.pumpAndSettle();
      expect(notificaciones.registrados, hasLength(2));
    });

    testWidgets('sin token o con error no pasa nada', (tester) async {
      await montar(tester);
      push.telefono = null;
      await auth.login('alumno', 'Password123!');
      await tester.pumpAndSettle();
      expect(notificaciones.registrados, isEmpty);
      await auth.cerrarSesion();
      push.telefono = '';
      await auth.login('alumno', 'Password123!');
      await tester.pumpAndSettle();
      expect(notificaciones.registrados, isEmpty);
      await auth.cerrarSesion();
      push.telefono = 'tel-2';
      notificaciones.error = const NetworkException();
      await auth.login('alumno', 'Password123!');
      await tester.pumpAndSettle();
      expect(notificaciones.registrados, isEmpty);
      expect(auth.session, isNotNull);
    });

    testWidgets('token renovado se registra solo con alumno o soporte', (
      tester,
    ) async {
      await montar(tester, usuario: 'alumno');
      push.renovadoCtl.add('tel-nuevo');
      await tester.pumpAndSettle();
      expect(notificaciones.registrados.last, 'tel-nuevo');
      await auth.cerrarSesion();
      await auth.login('admin', 'Password123!');
      push.renovadoCtl.add('tel-3');
      await tester.pumpAndSettle();
      expect(notificaciones.registrados, isNot(contains('tel-3')));
    });

    testWidgets('cerrar sesión quita el token aunque no haya red', (
      tester,
    ) async {
      await montar(tester, usuario: 'alumno');
      notificaciones.error = const NetworkException();
      await auth.cerrarSesion();
      expect(notificaciones.quitados, 1);
      expect(auth.session, isNull);
    });

    testWidgets('si quitar tarda, la sesión se cierra a los 5 s', (
      tester,
    ) async {
      expect(CoordinadorPush.esperaQuitar, const Duration(seconds: 5));
      await montar(tester, usuario: 'alumno');
      notificaciones.esperaQuitar = Completer<void>();
      var cerrada = false;
      unawaited(auth.cerrarSesion().then((_) => cerrada = true));
      await tester.pump(const Duration(seconds: 4));
      expect(cerrada, isFalse);
      await tester.pump(const Duration(seconds: 2));
      expect(cerrada, isTrue);
      expect(auth.session, isNull);
    });

    testWidgets('al tocarla el alumno ve el detalle de su reporte', (
      tester,
    ) async {
      await montar(tester, usuario: 'alumno');
      push.abiertosCtl.add(_aviso());
      await tester.pumpAndSettle();
      expect(find.byType(DetalleReporteScreen), findsOneWidget);
      expect(find.byType(AbrirIncidenciaScreen), findsNothing);
      expect(incidencias.detallesPedidos.first, 42);
      // Atrás vuelve a donde estaba, no a la pantalla de carga.
      navegador.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.text('inicio'), findsOneWidget);
    });

    testWidgets('soporte ve el detalle de la incidencia', (tester) async {
      await montar(tester, usuario: 'soporte');
      push.abiertosCtl.add(_aviso(tipo: TipoAviso.incidencia, usuario: 3));
      await tester.pumpAndSettle();
      expect(find.byType(DetalleIncidenciaScreen), findsOneWidget);
    });

    testWidgets('si es de otra cuenta, avisa y no abre nada', (tester) async {
      await montar(tester, usuario: 'otro');
      push.abiertosCtl.add(_aviso());
      await tester.pumpAndSettle();
      expect(find.text(CoordinadorPush.otraCuenta), findsOneWidget);
      expect(find.byType(AbrirIncidenciaScreen), findsNothing);
      expect(incidencias.detallesPedidos, isEmpty);
    });

    testWidgets('con la app cerrada y sin sesión, abre tras iniciar sesión', (
      tester,
    ) async {
      await montar(tester, alAbrir: _aviso());
      expect(find.byType(AbrirIncidenciaScreen), findsNothing);
      await auth.login('alumno', 'Password123!');
      await tester.pumpAndSettle();
      expect(find.byType(DetalleReporteScreen), findsOneWidget);
    });

    testWidgets('con la app cerrada y la sesión iniciada, abre de inmediato', (
      tester,
    ) async {
      await montar(tester, usuario: 'alumno', alAbrir: _aviso());
      expect(find.byType(DetalleReporteScreen), findsOneWidget);
    });

    testWidgets('con la app abierta, aviso con "Ver"', (tester) async {
      await montar(tester, usuario: 'alumno');
      push.recibidosCtl.add(_aviso());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const Key('aviso_push')), findsOneWidget);
      expect(
        find.text(
          'Tu reporte INC-2026-0042 está en atención\n'
          'LAB-PC-001 · Lab 1 — Lo atiende Carlos',
        ),
        findsOneWidget,
      );
      expect(find.byType(AbrirIncidenciaScreen), findsNothing);
      final ver = tester.widget<SnackBarAction>(find.byType(SnackBarAction));
      expect(ver.label, 'Ver');
      ver.onPressed();
      await tester.pumpAndSettle();
      expect(find.byType(DetalleReporteScreen), findsOneWidget);
    });

    testWidgets('con la app abierta, sin texto usa uno genérico', (
      tester,
    ) async {
      await montar(tester, usuario: 'alumno');
      push.recibidosCtl.add(
        const AvisoPush(
          tipo: TipoAviso.reporte,
          incidenciaId: 1,
          usuarioId: 1,
          cuerpo: ' ',
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Tienes una notificación'), findsOneWidget);
    });

    testWidgets('con la app abierta, la de otra cuenta no se muestra', (
      tester,
    ) async {
      await montar(tester, usuario: 'otro');
      push.recibidosCtl.add(_aviso());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const Key('aviso_push')), findsNothing);
    });

    testWidgets('al quitarlo deja de escuchar', (tester) async {
      await montar(tester, usuario: 'alumno');
      expect(push.abiertosCtl.hasListener, isTrue);
      coordinador.dispose();
      expect(auth.antesDeCerrar, isNull);
      expect(push.abiertosCtl.hasListener, isFalse);
      expect(push.recibidosCtl.hasListener, isFalse);
      expect(push.renovadoCtl.hasListener, isFalse);
      push.abiertosCtl.add(_aviso());
      await tester.pumpAndSettle();
      expect(find.byType(AbrirIncidenciaScreen), findsNothing);
    });
  });

  group('AbrirIncidenciaScreen', () {
    testWidgets('cargando, error con reintentar y luego el detalle', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final auth = _auth(_sesiones());
      await auth.login('alumno', 'Password123!');
      final incidencias = _Lento()
        ..errorConsulta = const NetworkException('Sin conexión.');
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<IncidenciasRepository>.value(value: incidencias),
            ChangeNotifierProvider.value(value: auth),
          ],
          child: MaterialApp(home: AbrirIncidenciaScreen(aviso: _aviso())),
        ),
      );
      expect(
        find.byKey(const Key('abrir_incidencia_cargando')),
        findsOneWidget,
      );
      expect(find.text('Cargando…'), findsOneWidget);
      expect(
        find.text('Tu reporte INC-2026-0042 está en atención'),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
      expect(find.text('Sin conexión.'), findsOneWidget);
      incidencias
        ..errorConsulta = null
        ..detalle = incidenciaDePrueba();
      incidencias.espera = Completer<void>();
      await tester.tap(find.byKey(const Key('abrir_incidencia_reintentar')));
      await tester.pump();
      // Mientras vuelve a cargar, el error desaparece.
      expect(find.text('Sin conexión.'), findsNothing);
      expect(
        find.byKey(const Key('abrir_incidencia_cargando')),
        findsOneWidget,
      );
      incidencias.espera!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(DetalleReporteScreen), findsOneWidget);
      expect(incidencias.detallesPedidos.take(2), [42, 42]);
    });

    testWidgets('un error inesperado usa un mensaje genérico', (tester) async {
      final auth = _auth(_sesiones());
      await auth.login('alumno', 'Password123!');
      final incidencias = FakeIncidenciasRepository()
        ..errorConsulta = StateError('x');
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<IncidenciasRepository>.value(value: incidencias),
            ChangeNotifierProvider.value(value: auth),
          ],
          child: MaterialApp(
            home: AbrirIncidenciaScreen(
              aviso: const AvisoPush(
                tipo: TipoAviso.incidencia,
                incidenciaId: 5,
                usuarioId: 1,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No se pudo abrir la incidencia.'), findsOneWidget);
      expect(find.text('Incidencia'), findsOneWidget);
    });
  });
}
