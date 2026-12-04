// HU-GEN-02: cerrar sesión, expiración (inactividad y token) y rutas protegidas.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:scei_qr/core/errors/app_exception.dart';
import 'package:scei_qr/core/sesion/cliente_con_sesion.dart';
import 'package:scei_qr/core/storage/secure_storage_service.dart';
import 'package:scei_qr/dominio/rol.dart';
import 'package:scei_qr/dominio/sesion.dart';
import 'package:scei_qr/features/auth/data/datasources/http_auth_data_source.dart';
import 'package:scei_qr/features/auth/data/models/auth_response_model.dart';
import 'package:scei_qr/features/auth/data/local/registro_actividad.dart';
import 'package:scei_qr/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:scei_qr/features/auth/domain/usecases/cerrar_sesion_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/login_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/restore_session_usecase.dart';
import 'package:scei_qr/features/auth/presentation/providers/auth_provider.dart';
import 'package:scei_qr/features/auth/presentation/screens/homes/boton_cerrar_sesion.dart';
import 'package:scei_qr/features/auth/presentation/screens/login_screen.dart';
import 'package:scei_qr/features/auth/presentation/widgets/vigilante_sesion.dart';

import 'fakes_auth.dart';

const _base = 'https://api.test/api/v1';

String _jwt({int sub = 1, Duration vigencia = const Duration(hours: 8)}) =>
    jwtDePrueba(
      expira: DateTime.now().add(vigencia),
      claims: {'sub': sub, 'n': '$sub-${vigencia.inSeconds}'},
    );

Sesion _sesion({
  String token = 'token-de-prueba',
  DateTime? expiraEn,
  int usuarioId = 1,
}) => Sesion(
  token: token,
  rol: Rol.alumno,
  expiraEn: expiraEn ?? DateTime.now().add(const Duration(hours: 8)),
  usuarioId: usuarioId,
  username: 'alumno1',
  nombreCompleto: 'Lucía Fernández',
);

AuthProvider _auth(FakeAuthRepository repo) => AuthProvider(
  loginUseCase: LoginUseCase(repo),
  restoreSessionUseCase: RestoreSessionUseCase(repo),
  cerrarSesionUseCase: CerrarSesionUseCase(repo),
);

class _Registro implements RegistroActividad {
  DateTime? guardada;
  int guardados = 0;
  Object? error;

  @override
  Future<DateTime?> leer() async {
    final fallo = error;
    if (fallo != null) throw fallo;
    return guardada;
  }

  @override
  Future<void> guardar(DateTime momento) async {
    final fallo = error;
    if (fallo != null) throw fallo;
    guardados++;
    guardada = momento;
  }
}

void main() {
  group('ClienteConSesion', () {
    late List<String> rechazados;

    ClienteConSesion cliente(int codigo) {
      rechazados = [];
      return ClienteConSesion(
        MockClient((_) async => http.Response('{}', codigo)),
      )..alNoAutorizado = rechazados.add;
    }

    test('un 401 con token avisa con ese token', () async {
      final c = cliente(401);
      final r = await c.get(
        Uri.parse('$_base/usos'),
        headers: {'Authorization': 'Bearer jwt-1'},
      );
      expect(r.statusCode, 401);
      expect(rechazados, ['jwt-1']);
    });

    test('sin token, otro esquema u otro código no avisa', () async {
      var c = cliente(401);
      await c.post(Uri.parse('$_base/auth/login'));
      await c.get(Uri.parse('$_base/x'), headers: {'Authorization': 'Basic a'});
      await c.get(Uri.parse('$_base/x'), headers: {'Authorization': 'Bearer '});
      expect(rechazados, isEmpty);
      for (final codigo in [200, 403, 500]) {
        c = cliente(codigo);
        await c.get(
          Uri.parse('$_base/x'),
          headers: {'Authorization': 'Bearer jwt'},
        );
        expect(rechazados, isEmpty, reason: '$codigo');
      }
    });

    test('sin oyente no falla y cerrar cierra el interno', () async {
      var cerrado = false;
      final interno = _ClienteQueCierra(() => cerrado = true);
      final c = ClienteConSesion(interno);
      final r = await c.get(
        Uri.parse('$_base/x'),
        headers: {'Authorization': 'Bearer jwt'},
      );
      expect(r.statusCode, 401);
      c.close();
      expect(cerrado, isTrue);
    });
  });

  group('HttpAuthDataSource.logout', () {
    late http.Request pedido;

    HttpAuthDataSource fuente(Future<http.Response> Function() respuesta) =>
        HttpAuthDataSource(
          baseUrl: '$_base/',
          client: MockClient((request) async {
            pedido = request;
            return respuesta();
          }),
        );

    test('avisa con el token de la sesión', () async {
      await fuente(() async => http.Response('{}', 200)).logout('jwt-1');
      expect(pedido.method, 'POST');
      expect(pedido.url.toString(), '$_base/auth/logout');
      expect(pedido.headers['Authorization'], 'Bearer jwt-1');
    });

    test('204 y 401 (el token ya no servía) también terminan bien', () async {
      await fuente(() async => http.Response('', 204)).logout('a');
      await fuente(() async => http.Response('{}', 401)).logout('a');
    });

    test('error del servidor o sin red', () async {
      Future<Object?> fallo(Future<http.Response> Function() r) =>
          fuente(r)
              .logout('a')
              .then<Object?>((_) => null, onError: (Object e) => e);
      expect(
        await fallo(() async => http.Response('', 500)),
        isA<ServerException>(),
      );
      expect(
        await fallo(() async => http.Response('', 403)),
        isA<ServerException>(),
      );
      expect(
        await fallo(() async => throw http.ClientException('x')),
        isA<NetworkException>(),
      );
    });
  });

  group('SecureStorageService: cierres pendientes', () {
    late TestFlutterSecureStoragePlatform plataforma;
    late FlutterSecureStoragePlatform original;
    late SecureStorageService storage;

    setUp(() {
      original = FlutterSecureStoragePlatform.instance;
      plataforma = TestFlutterSecureStoragePlatform({
        'auth_session': '{"token":"t","user":"{}"}',
      });
      FlutterSecureStoragePlatform.instance = plataforma;
      storage = SecureStorageService(storage: const FlutterSecureStorage());
    });
    tearDown(() => FlutterSecureStoragePlatform.instance = original);

    test('guarda, lee y no los borra al limpiar la sesión', () async {
      expect(await storage.leerCierresPendientes(), isEmpty);
      await storage.guardarCierresPendientes(['a', 'b']);
      expect(await storage.leerCierresPendientes(), ['a', 'b']);
      await storage.clear();
      expect(plataforma.data.containsKey('auth_session'), isFalse);
      expect(await storage.leerCierresPendientes(), ['a', 'b']);
      await storage.guardarCierresPendientes([]);
      expect(plataforma.data.containsKey('auth_cierres_pendientes'), isFalse);
    });

    test('conserva solo los últimos 10', () async {
      expect(SecureStorageService.maxCierresPendientes, 10);
      await storage.guardarCierresPendientes([
        for (var i = 0; i < 12; i++) 't$i',
      ]);
      final quedan = await storage.leerCierresPendientes();
      expect(quedan, hasLength(10));
      expect(quedan.first, 't2');
      expect(quedan.last, 't11');
    });

    test('datos dañados cuentan como ninguno', () async {
      for (final valor in ['no-json', '{"a":1}', '[1, "", "ok"]']) {
        plataforma.data['auth_cierres_pendientes'] = valor;
        expect(
          await storage.leerCierresPendientes(),
          valor.startsWith('[') ? ['ok'] : isEmpty,
          reason: valor,
        );
      }
    });
  });

  group('AuthRepositoryImpl: cerrar sesión', () {
    late FakeRemoteDataSource remoto;
    late FakeStorage storage;
    late AuthRepositoryImpl repo;

    setUp(() {
      remoto = FakeRemoteDataSource(respuesta: respuestaLogin());
      storage = FakeStorage();
      repo = AuthRepositoryImpl(remote: remoto, storage: storage);
    });

    Future<String> conSesion({int sub = 1}) async {
      final token = _jwt(sub: sub);
      await storage.saveSession(token: token, userJson: '{}');
      return token;
    }

    test('avisa al servidor con el token y borra la sesión', () async {
      final token = await conSesion();
      await repo.cerrarSesion();
      expect(remoto.cierres, [token]);
      expect(storage.fueLimpiado, isTrue);
      expect(storage.cierresPendientes, isEmpty);
    });

    test('sin conexión cierra igual y deja el aviso pendiente', () async {
      final token = await conSesion();
      remoto.errorCierre = const NetworkException();
      await repo.cerrarSesion();
      expect(storage.fueLimpiado, isTrue);
      expect(storage.cierresPendientes, [token]);
      // Cerrar otra vez el mismo token no lo duplica.
      await storage.saveSession(token: token, userJson: '{}');
      await repo.cerrarSesion();
      expect(storage.cierresPendientes, [token]);
    });

    test('con el token vencido no se avisa al servidor', () async {
      await conSesion();
      await repo.cerrarSesion(avisarServidor: false);
      expect(remoto.cierres, isEmpty);
      expect(storage.fueLimpiado, isTrue);
    });

    test('sin token guardado solo limpia', () async {
      await repo.cerrarSesion();
      expect(remoto.cierres, isEmpty);
      expect(storage.fueLimpiado, isTrue);
    });

    testWidgets('si el servidor no responde, espera 5 s y cierra', (
      tester,
    ) async {
      expect(AuthRepositoryImpl.esperaServidor, const Duration(seconds: 5));
      final token = await conSesion();
      remoto.esperaCierre = Completer<void>();
      var cerrada = false;
      unawaited(repo.cerrarSesion().then((_) => cerrada = true));
      await tester.pump(const Duration(seconds: 4));
      expect(cerrada, isFalse);
      await tester.pump(const Duration(seconds: 2));
      expect(cerrada, isTrue);
      expect(storage.cierresPendientes, [token]);
    });

    test('al iniciar sesión primero avisa los pendientes', () async {
      final viejo = _jwt(sub: 2);
      final vencido = _jwt(sub: 3, vigencia: const Duration(minutes: -1));
      storage.cierresPendientes = [viejo, vencido];
      final orden = <String>[];
      remoto.esperaCierre = null;
      final repoOrden = AuthRepositoryImpl(
        remote: _RemotoConOrden(remoto, orden),
        storage: storage,
      );
      await repoOrden.login('alumno1', 'Password123!');
      expect(orden, ['logout', 'login']);
      // El vencido se descarta sin llamar al servidor.
      expect(remoto.cierres, [viejo]);
      expect(storage.cierresPendientes, isEmpty);
    });

    testWidgets('si el servidor no responde al reintentar, el login sigue', (
      tester,
    ) async {
      final viejo = _jwt(sub: 2);
      storage.cierresPendientes = [viejo];
      remoto.esperaCierre = Completer<void>();
      var entro = false;
      unawaited(
        repo.login('alumno1', 'Password123!').then((_) => entro = true),
      );
      await tester.pump(const Duration(seconds: 4));
      expect(entro, isFalse);
      await tester.pump(const Duration(seconds: 2));
      expect(entro, isTrue);
      expect(storage.cierresPendientes, [viejo]);
    });

    test('lo que no se pudo avisar se conserva para después', () async {
      final viejo = _jwt(sub: 2);
      storage.cierresPendientes = [viejo];
      remoto.errorCierre = const NetworkException();
      await repo.login('alumno1', 'Password123!');
      expect(storage.cierresPendientes, [viejo]);
    });

    test('al entrar a la misma cuenta se olvidan sus pendientes', () async {
      // Avisarlos después cerraría también la sesión nueva.
      final mismo = _jwt(sub: 1);
      final otro = _jwt(sub: 2);
      storage.cierresPendientes = [mismo, otro];
      remoto.errorCierre = const NetworkException();
      await repo.login('alumno1', 'Password123!');
      expect(storage.cierresPendientes, [otro]);
    });

    test('al abrir la app se reintentan', () async {
      final viejo = _jwt(sub: 2);
      storage.cierresPendientes = [viejo];
      await repo.restoreSession();
      await Future<void>.delayed(Duration.zero);
      expect(remoto.cierres, [viejo]);
      expect(storage.cierresPendientes, isEmpty);
    });

    test('si el almacenamiento falla, se cierra igual', () async {
      final roto = _StorageRoto();
      final r = AuthRepositoryImpl(
        remote: remoto..errorCierre = const NetworkException(),
        storage: roto,
      );
      await r.cerrarSesion();
      expect(remoto.cierres, ['tok']);
      expect(roto.fueLimpiado, isTrue);
      await r.reintentarCierresPendientes();

      final sinToken = _StorageRoto(sinToken: true);
      remoto.cierres.clear();
      await AuthRepositoryImpl(
        remote: remoto,
        storage: sinToken,
      ).cerrarSesion();
      expect(remoto.cierres, isEmpty);
      expect(sinToken.fueLimpiado, isTrue);
    });
  });

  group('AuthProvider: motivos de cierre', () {
    test('el usuario cierra: avisa al servidor y sin mensaje', () async {
      final repo = FakeAuthRepository(alLogin: (_, _) async => _sesion());
      final auth = _auth(repo);
      await auth.login('alumno1', 'Password123!');
      await auth.cerrarSesion();
      expect(auth.session, isNull);
      expect(auth.status, AuthStatus.unauthenticated);
      expect(repo.avisosServidor, [true]);
      expect(auth.avisoCierre, isNull);
    });

    test('inactividad: avisa al servidor y lo explica', () async {
      final repo = FakeAuthRepository(alLogin: (_, _) async => _sesion());
      final auth = _auth(repo);
      await auth.login('alumno1', 'Password123!');
      await auth.cerrarSesion(motivo: MotivoCierre.inactividad);
      expect(repo.avisosServidor, [true]);
      expect(
        auth.avisoCierre,
        'Tu sesión se cerró por inactividad. Inicia sesión de nuevo.',
      );
    });

    test('expirada: no avisa al servidor y lo explica', () async {
      final repo = FakeAuthRepository(alLogin: (_, _) async => _sesion());
      final auth = _auth(repo);
      await auth.login('alumno1', 'Password123!');
      await auth.cerrarSesion(motivo: MotivoCierre.expirada);
      expect(repo.avisosServidor, [false]);
      expect(auth.avisoCierre, 'Tu sesión expiró. Inicia sesión de nuevo.');
      // Un nuevo intento de login limpia el mensaje.
      await auth.login('alumno1', 'Password123!');
      expect(auth.avisoCierre, isNull);
    });

    test('sin sesión, un cierre automático no hace nada', () async {
      final repo = FakeAuthRepository();
      final auth = _auth(repo);
      await auth.cerrarSesion(motivo: MotivoCierre.inactividad);
      await auth.cerrarSesion(motivo: MotivoCierre.expirada);
      expect(repo.cerrarSesionLlamadas, 0);
      expect(auth.avisoCierre, isNull);
      // El del usuario sí limpia, como antes.
      await auth.cerrarSesion();
      expect(repo.cerrarSesionLlamadas, 1);
    });

    test('dos cierres a la vez cierran una sola vez', () async {
      final repo = FakeAuthRepository(alLogin: (_, _) async => _sesion());
      final auth = _auth(repo);
      await auth.login('alumno1', 'Password123!');
      await Future.wait([
        auth.cerrarSesion(motivo: MotivoCierre.expirada),
        auth.cerrarSesion(motivo: MotivoCierre.expirada),
        auth.cerrarSesion(),
      ]);
      expect(repo.cerrarSesionLlamadas, 1);
    });

    test('un 401 cierra solo si es el token de la sesión actual', () async {
      final repo = FakeAuthRepository(
        alLogin: (_, _) async => _sesion(token: 'actual'),
      );
      final auth = _auth(repo);
      await auth.login('alumno1', 'Password123!');
      auth.sesionNoAutorizada('de-una-sesion-anterior');
      await Future<void>.delayed(Duration.zero);
      expect(auth.session, isNotNull);
      auth.sesionNoAutorizada('actual');
      await Future<void>.delayed(Duration.zero);
      expect(auth.session, isNull);
      expect(repo.avisosServidor, [false]);
      expect(auth.avisoCierre, MotivoCierre.expirada.aviso);
    });

    test('sabe si la sesión se restauró o fue un login', () async {
      final repo = FakeAuthRepository(
        alLogin: (_, _) async => _sesion(),
        alRestaurar: () async => _sesion(),
      );
      final auth = _auth(repo);
      await auth.restoreSession();
      expect(auth.sesionRestaurada, isTrue);
      await auth.login('alumno1', 'Password123!');
      expect(auth.sesionRestaurada, isFalse);
      repo.alRestaurar = () async => null;
      await auth.restoreSession();
      expect(auth.sesionRestaurada, isFalse);
    });
  });

  group('VigilanteSesion', () {
    late DateTime ahora;
    late FakeAuthRepository repo;
    late AuthProvider auth;
    late _Registro registro;

    Future<void> montar(
      WidgetTester tester, {
      Sesion? sesion,
      bool restaurar = false,
    }) async {
      ahora = DateTime(2026, 12, 3, 10);
      registro = _Registro();
      final s =
          sesion ?? _sesion(expiraEn: ahora.add(const Duration(hours: 8)));
      repo = FakeAuthRepository(
        alLogin: (_, _) async => s,
        alRestaurar: () async => s,
      );
      auth = _auth(repo);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => VigilanteSesion(
            auth: auth,
            registro: registro,
            reloj: () => ahora,
            child: child!,
          ),
          home: const Scaffold(body: Center(child: Text('dentro'))),
        ),
      );
      if (restaurar) {
        await auth.restoreSession();
      } else {
        await auth.login('alumno1', 'Password123!');
      }
      await tester.pump();
    }

    Future<void> avanzar(WidgetTester tester, Duration d) async {
      ahora = ahora.add(d);
      await tester.pump(d);
    }

    testWidgets('a los 15 minutos sin tocar la pantalla cierra', (
      tester,
    ) async {
      expect(VigilanteSesion.limiteInactividad, const Duration(minutes: 15));
      await montar(tester);
      await avanzar(tester, const Duration(minutes: 14, seconds: 59));
      expect(auth.session, isNotNull);
      await avanzar(tester, const Duration(seconds: 1));
      expect(auth.session, isNull);
      expect(auth.avisoCierre, MotivoCierre.inactividad.aviso);
      expect(repo.avisosServidor, [true]);
    });

    testWidgets('tocar la pantalla reinicia la cuenta', (tester) async {
      await montar(tester);
      await avanzar(tester, const Duration(minutes: 10));
      await tester.tap(find.text('dentro'));
      await avanzar(tester, const Duration(minutes: 10));
      expect(auth.session, isNotNull);
      await avanzar(tester, const Duration(minutes: 5));
      expect(auth.session, isNull);
    });

    testWidgets('el token vence con la app abierta', (tester) async {
      final inicio = DateTime(2026, 12, 3, 10);
      await montar(
        tester,
        sesion: _sesion(expiraEn: inicio.add(const Duration(minutes: 5))),
      );
      await avanzar(tester, const Duration(minutes: 4));
      await tester.tap(find.text('dentro'));
      await avanzar(tester, const Duration(minutes: 1));
      expect(auth.session, isNull);
      expect(auth.avisoCierre, MotivoCierre.expirada.aviso);
      expect(repo.avisosServidor, [false]);
    });

    testWidgets('al volver de segundo plano cuenta el tiempo fuera', (
      tester,
    ) async {
      await montar(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(registro.guardados, 1);
      expect(registro.guardada, DateTime(2026, 12, 3, 10));
      // El sistema congela los temporizadores en segundo plano.
      ahora = ahora.add(const Duration(minutes: 20));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(auth.session, isNull);
      expect(auth.avisoCierre, MotivoCierre.inactividad.aviso);
    });

    testWidgets('si vuelve antes de 15 minutos sigue la sesión', (
      tester,
    ) async {
      await montar(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      ahora = ahora.add(const Duration(minutes: 5));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(auth.session, isNotNull);
    });

    testWidgets('si el sistema cerró la app, al abrirla cuenta el tiempo', (
      tester,
    ) async {
      await montar(tester, restaurar: true);
      expect(auth.session, isNotNull);
      registro.guardada = ahora.subtract(const Duration(minutes: 20));
      // Se vuelve a restaurar como al abrir la app.
      await auth.cerrarSesion();
      await auth.restoreSession();
      await tester.pump();
      expect(auth.session, isNull);
      expect(auth.avisoCierre, MotivoCierre.inactividad.aviso);
    });

    testWidgets('restaurada con uso reciente, sigue y cuenta desde ahí', (
      tester,
    ) async {
      await montar(tester);
      registro.guardada = ahora.subtract(const Duration(minutes: 10));
      await auth.cerrarSesion();
      await auth.restoreSession();
      await tester.pump();
      expect(auth.session, isNotNull);
      await avanzar(tester, const Duration(minutes: 5));
      expect(auth.session, isNull);
    });

    testWidgets('un login nuevo no usa la actividad guardada', (tester) async {
      await montar(tester);
      registro.guardada = ahora.subtract(const Duration(hours: 1));
      await auth.cerrarSesion();
      await auth.login('alumno1', 'Password123!');
      await tester.pump();
      expect(auth.session, isNotNull);
    });

    testWidgets('sin almacenamiento sigue vigilando con la app abierta', (
      tester,
    ) async {
      await montar(tester);
      registro.error = StateError('sin almacenamiento');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await auth.cerrarSesion();
      await auth.restoreSession();
      await tester.pump();
      expect(auth.session, isNotNull);
      await avanzar(tester, const Duration(minutes: 15));
      expect(auth.session, isNull);
    });

    testWidgets('sin sesión no hace nada', (tester) async {
      await montar(tester);
      await auth.cerrarSesion();
      final cierres = repo.cerrarSesionLlamadas;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await avanzar(tester, const Duration(hours: 9));
      expect(repo.cerrarSesionLlamadas, cierres);
      expect(registro.guardados, 0);
    });

    testWidgets('al quitarlo deja de vigilar', (tester) async {
      await montar(tester);
      await tester.pumpWidget(const SizedBox());
      await avanzar(tester, const Duration(minutes: 30));
      expect(auth.session, isNotNull);
      // Tampoco reacciona a una sesión nueva.
      await auth.cerrarSesion();
      await auth.login('alumno1', 'Password123!');
      await avanzar(tester, const Duration(minutes: 30));
      expect(auth.session, isNotNull);
    });
  });

  group('Pantallas', () {
    testWidgets('el login explica por qué se cerró la sesión', (tester) async {
      final repo = FakeAuthRepository(alLogin: (_, _) async => _sesion());
      final auth = _auth(repo);
      await auth.login('alumno1', 'Password123!');
      await auth.cerrarSesion(motivo: MotivoCierre.inactividad);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: auth,
          child: const MaterialApp(home: LoginScreen()),
        ),
      );
      expect(
        find.text(
          'Tu sesión se cerró por inactividad. Inicia sesión de nuevo.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('login_aviso_cierre')), findsOneWidget);
    });

    testWidgets('el botón pide confirmación antes de cerrar', (tester) async {
      final repo = FakeAuthRepository(alLogin: (_, _) async => _sesion());
      final auth = _auth(repo);
      await auth.login('alumno1', 'Password123!');
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: auth,
          child: MaterialApp(
            home: Scaffold(
              appBar: AppBar(actions: const [BotonCerrarSesion()]),
            ),
          ),
        ),
      );
      expect(find.byTooltip('Cerrar sesión'), findsOneWidget);
      await tester.tap(find.byKey(const Key('logout_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('confirmar_cierre')), findsOneWidget);
      expect(
        find.text(
          'Tendrás que iniciar sesión de nuevo para usar la aplicación.',
        ),
        findsOneWidget,
      );
      // Tocar fuera del diálogo tampoco cierra.
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(repo.cerrarSesionLlamadas, 0);
      expect(auth.session, isNotNull);

      await tester.tap(find.byKey(const Key('logout_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirmar_cierre_aceptar')));
      await tester.pumpAndSettle();
      expect(repo.cerrarSesionLlamadas, 1);
      expect(auth.session, isNull);
      expect(find.byKey(const Key('confirmar_cierre')), findsNothing);
    });
  });
}

class _ClienteQueCierra extends http.BaseClient {
  _ClienteQueCierra(this.alCerrar);

  final void Function() alCerrar;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      http.StreamedResponse(Stream.value(utf8.encode('{}')), 401);

  @override
  void close() => alCerrar();
}

/// Anota el orden de las llamadas al servidor.
class _RemotoConOrden extends FakeRemoteDataSource {
  _RemotoConOrden(this.interno, this.orden);

  final FakeRemoteDataSource interno;
  final List<String> orden;

  @override
  Future<void> logout(String token) {
    orden.add('logout');
    return interno.logout(token);
  }

  @override
  Future<AuthResponseModel> login(String username, String password) {
    orden.add('login');
    return interno.login(username, password);
  }
}

class _StorageRoto extends FakeStorage {
  _StorageRoto({this.sinToken = false});

  final bool sinToken;

  @override
  Future<String?> readAccessToken() async =>
      sinToken ? throw StateError('roto') : 'tok';

  @override
  Future<List<String>> leerCierresPendientes() async =>
      throw StateError('roto');
}
