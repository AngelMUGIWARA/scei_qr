import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scei_qr/core/errors/app_exception.dart';
import 'package:scei_qr/core/utils/registrar_error.dart';
import 'package:scei_qr/dominio/uso.dart';
import 'package:scei_qr/features/usos/domain/pagina_usos.dart';
import 'package:scei_qr/features/usos/domain/repositories/usos_repository.dart';
import 'package:scei_qr/features/usos/domain/usecases/sincronizar_usos_pendientes_usecase.dart';
import 'package:scei_qr/features/usos/domain/uso_pendiente.dart';
import 'package:scei_qr/features/usos/presentation/providers/sincronizacion_usos_provider.dart';
import 'package:scei_qr/features/usos/presentation/widgets/usos_pendientes_card.dart';

import 'fakes_usos.dart';

class _FakeUsosRepository implements UsosRepository {
  // HU-AL-05: no se usa en estas pruebas.
  @override
  Future<PaginaUsos> obtenerMisRegistros({
    required int desde,
    required int cantidad,
  }) async => throw UnimplementedError();

  // HU-AL-04: no se usa en estas pruebas.
  @override
  Future<Uso?> obtenerUsoActivo() async => null;

  @override
  Future<Uso> finalizarUso(int usoId) async => throw UnimplementedError();

  Object? error;
  Completer<void>? espera;
  final List<String?> claves = [];

  @override
  Future<Uso> iniciarUso(
    String qrToken, {
    required String accessToken,
    String? idempotencyKey,
  }) async {
    claves.add(idempotencyKey);
    await espera?.future;
    if (error != null) throw error!;
    return Uso(
      id: 1,
      alumnoId: 9,
      equipoId: 12,
      inicio: DateTime.utc(2026, 11, 24),
      estado: EstadoUso.activo,
    );
  }
}

UsoPendiente _pendiente(String clave, {int alumnoId = 9}) => UsoPendiente(
  idempotencyKey: clave,
  alumnoId: alumnoId,
  qrToken: 'qr-$clave',
  equipoId: 12,
  equipoIdentificador: 'LAB-PC-$clave',
  creadoEn: DateTime.utc(2026, 11, 24),
);

class _TimerFalso implements Timer {
  _TimerFalso(this.espera, this._accion);

  final Duration espera;
  final void Function() _accion;
  bool _activo = true;

  void vencer() {
    if (!_activo) return;
    _activo = false;
    _accion();
  }

  @override
  void cancel() => _activo = false;

  @override
  bool get isActive => _activo;

  @override
  int get tick => 0;
}

void main() {
  late List<_TimerFalso> timers;
  late List<(String, Object)> errores;
  late _FakeUsosRepository repo;
  late FakeColaUsosPendientes cola;
  late StreamController<List<ConnectivityResult>> red;
  late SincronizacionUsosProvider provider;
  int? alumno;

  setUp(() {
    repo = _FakeUsosRepository();
    cola = FakeColaUsosPendientes([
      _pendiente('a'),
      _pendiente('x', alumnoId: 7),
    ]);
    red = StreamController<List<ConnectivityResult>>(sync: true);
    timers = [];
    errores = [];
    alumno = null;
    provider = SincronizacionUsosProvider(
      sincronizarUseCase: SincronizarUsosPendientesUseCase(
        repo,
        cola,
        () => alumno == null ? null : sesionAlumno(alumno!),
      ),
      cola: cola,
      cambiosConectividad: red.stream,
      crearTimer: (espera, accion) {
        final timer = _TimerFalso(espera, accion);
        timers.add(timer);
        return timer;
      },
      registrarError: (contexto, error, _) => errores.add((contexto, error)),
    )..iniciar();
  });

  tearDown(() {
    provider.dispose();
    red.close();
  });

  Future<void> entrar(int? id) {
    alumno = id;
    return provider.cambiarAlumno(id);
  }

  group('SincronizacionUsosProvider — HU-AL-03', () {
    test('sin sesión no envía; al iniciarla envía solo lo suyo', () async {
      red.add([ConnectivityResult.wifi]);
      await pumpEventQueue();
      expect(repo.claves, isEmpty);

      await entrar(9);

      expect(repo.claves, ['a']);
      expect(provider.pendientes, isEmpty);
      expect(cola.items.single.alumnoId, 7);
    });

    test('al recuperar la conexión reenvía con la misma clave', () async {
      repo.error = const NetworkException();
      await entrar(9);
      expect(provider.pendientes, hasLength(1));

      red.add([ConnectivityResult.none]);
      await pumpEventQueue();
      expect(repo.claves, hasLength(1));

      repo.error = null;
      red.add([ConnectivityResult.wifi]);
      await pumpEventQueue();

      expect(repo.claves, ['a', 'a']);
      expect(provider.pendientes, isEmpty);
    });

    test('una señal durante el envío se atiende al terminar', () async {
      repo.espera = Completer<void>();
      final sesion = entrar(9);
      await pumpEventQueue();
      await cola.guardar(_pendiente('b'));
      red.add([ConnectivityResult.wifi]);

      repo.espera!.complete();
      await sesion;

      expect(repo.claves, ['a', 'b']);
      expect(provider.pendientes, isEmpty);
    });

    test('encolar sin envío en curso lo sincroniza sin otra señal', () async {
      await entrar(9);
      await cola.guardar(_pendiente('nuevo'));

      await provider.colaCambiada(encolado: true);

      expect(repo.claves, ['a', 'nuevo']);
      expect(provider.pendientes, isEmpty);
    });

    test('encolar tras la lista del envío en curso lo repite', () async {
      repo.espera = Completer<void>();
      final sesion = entrar(9);
      await pumpEventQueue();
      expect(repo.claves, ['a'], reason: 'la lista ya se tomó');

      await cola.guardar(_pendiente('nuevo'));
      await provider.colaCambiada(encolado: true);
      expect(
        provider.pendientes.map((p) => p.idempotencyKey),
        contains('nuevo'),
        reason: 'se ve sin esperar al envío',
      );

      repo.espera!.complete();
      await sesion;

      expect(repo.claves, ['a', 'nuevo']);
      expect(provider.pendientes, isEmpty);
    });

    test('varios registros en cada pasada se envían todos', () async {
      repo.espera = Completer<void>();
      final sesion = entrar(9);
      await pumpEventQueue();
      for (final clave in ['n1', 'n2']) {
        await cola.guardar(_pendiente(clave));
        await provider.colaCambiada(encolado: true);
      }
      final primera = repo.espera!;
      repo.espera = Completer<void>();
      primera.complete();
      await pumpEventQueue();
      expect(repo.claves, ['a', 'n1']);

      await cola.guardar(_pendiente('n3'));
      await provider.colaCambiada(encolado: true);
      repo.espera!.complete();
      await sesion;

      expect(repo.claves, ['a', 'n1', 'n2', 'n3']);
    });

    test('si la pasada falla de forma inesperada, se repite igual', () async {
      await entrar(9);
      await cola.guardar(_pendiente('b'));
      cola
        ..fallaLectura = true
        ..alLeer = () {
          cola.alLeer = null;
          cola.fallaLectura = false;
          unawaited(provider.colaCambiada(encolado: true));
        };

      await provider.sincronizar();
      await pumpEventQueue();

      expect(repo.claves, ['a', 'b']);
    });

    test('sin conexión, encolar intenta una vez y no entra en bucle', () async {
      repo.error = const NetworkException();
      await entrar(9);
      await cola.guardar(_pendiente('nuevo'));

      await provider.colaCambiada(encolado: true);
      await pumpEventQueue();

      expect(repo.claves, ['a', 'a']);
      expect(provider.sincronizando, isFalse);
      expect(provider.pendientes, hasLength(2));
    });

    test('un cambio sin encolar solo refresca la lista', () async {
      await entrar(9);
      await cola.guardar(_pendiente('otro'));

      await provider.colaCambiada(encolado: false);

      expect(repo.claves, ['a']);
      expect(provider.pendientes, hasLength(1));
    });

    test('un fallo al leer la cola no se escapa y conserva lo mostrado', () async {
      repo.error = const NetworkException();
      await entrar(9);
      expect(provider.pendientes, hasLength(1));
      cola.fallaLectura = true;

      await provider.colaCambiada(encolado: false);
      await provider.colaCambiada(encolado: true);

      expect(provider.pendientes, hasLength(1));
      expect(provider.sincronizando, isFalse);
    });

    test('al cambiar de alumno no quedan avisos del anterior', () async {
      repo.error = const ConflictException('El equipo ya está en uso.');
      await entrar(9);
      expect(provider.descartados, hasLength(1));

      await entrar(null);

      expect(provider.descartados, isEmpty);
      expect(provider.pendientes, isEmpty);
    });

    SincronizacionUsosProvider reiniciar() {
      final nuevo = SincronizacionUsosProvider(
        sincronizarUseCase: SincronizarUsosPendientesUseCase(
          repo,
          cola,
          () => alumno == null ? null : sesionAlumno(alumno!),
        ),
        cola: cola,
        cambiosConectividad: const Stream.empty(),
      );
      addTearDown(nuevo.dispose);
      return nuevo;
    }

    test('el aviso sobrevive al reinicio hasta que el alumno lo ve', () async {
      repo.error = const ConflictException('El equipo ya está en uso.');
      await entrar(9);

      final reabierta = reiniciar();
      await reabierta.cambiarAlumno(9);
      expect(
        reabierta.descartados.single.motivo,
        'El equipo ya está en uso.',
      );
      expect(repo.claves, ['a'], reason: 'un rechazado no se reenvía');

      await reabierta.descartarAvisos();
      expect(reabierta.descartados, isEmpty);

      final otraVez = reiniciar();
      await otraVez.cambiarAlumno(9);
      expect(otraVez.descartados, isEmpty);
    });

    test('el aviso espera a su dueño si cambia la cuenta', () async {
      repo.error = const ConflictException('El equipo ya está en uso.');
      await entrar(9);

      repo.error = const NetworkException();
      await entrar(7);
      expect(provider.descartados, isEmpty);

      await entrar(9);
      expect(provider.descartados.single.pendiente.alumnoId, 9);
    });

    test('cambiar de cuenta durante el envío no pierde el rechazo', () async {
      repo
        ..espera = Completer<void>()
        ..error = const ConflictException('El equipo ya está en uso.');
      final primera = entrar(9);
      await pumpEventQueue();
      final salida = entrar(null);
      repo.espera!.complete();
      await Future.wait([primera, salida]);
      expect(provider.descartados, isEmpty);

      await entrar(9);

      expect(provider.descartados.single.pendiente.idempotencyKey, 'a');
    });

    test('el aviso se ve aunque la sincronización siga en curso', () async {
      await cola.rechazar(_pendiente('r'), 'motivo');
      repo.espera = Completer<void>();

      final sesion = entrar(9);
      await pumpEventQueue();

      expect(provider.sincronizando, isTrue);
      expect(provider.descartados.single.motivo, 'motivo');
      repo.espera!.complete();
      await sesion;
    });

    test('si no se puede borrar el aviso, sigue visible', () async {
      await cola.rechazar(_pendiente('r'), 'motivo');
      await entrar(9);

      cola.fallaEscritura = true;
      await provider.descartarAvisos();

      expect(provider.descartados, hasLength(1));
    });
  });

  group('Reintentos sin cambio de red — HU-AL-03', () {
    Iterable<_TimerFalso> activos() => timers.where((t) => t.isActive);

    Future<void> vencer() async {
      activos().single.vencer();
      await pumpEventQueue();
    }

    test('si el internet vuelve sin otra señal, se envía solo', () async {
      repo.error = const NetworkException();
      await entrar(9);
      expect(activos().single.espera, const Duration(seconds: 15));

      repo.error = null;
      await vencer();

      expect(repo.claves, ['a', 'a']);
      expect(provider.pendientes, isEmpty);
      expect(activos(), isEmpty);
    });

    test('la espera crece y se queda en la máxima', () async {
      repo.error = const NetworkException();
      await entrar(9);
      for (var i = 0; i < 6; i++) {
        await vencer();
      }

      expect(timers.map((t) => t.espera), [
        ...SincronizacionUsosProvider.esperas,
        SincronizacionUsosProvider.esperas.last,
        SincronizacionUsosProvider.esperas.last,
      ]);
      expect(activos(), hasLength(1));
    });

    test('una señal nueva vuelve a la espera más corta', () async {
      repo.error = const NetworkException();
      await entrar(9);
      await vencer();
      await vencer();

      red.add([ConnectivityResult.wifi]);
      await pumpEventQueue();

      expect(activos().single.espera, const Duration(seconds: 15));
    });

    test('un error del servidor también se reintenta', () async {
      repo.error = const ServerException();
      await entrar(9);

      expect(activos(), hasLength(1));
    });

    test('sesión expirada o rechazo no programan reintentos', () async {
      repo.error = const AuthException();
      await entrar(9);
      expect(activos(), isEmpty);

      repo.error = const ConflictException('En uso.');
      await provider.sincronizar();
      expect(activos(), isEmpty);
    });

    test('sin pendientes no hay reintentos', () async {
      await entrar(9);

      expect(timers, isEmpty);
    });

    test('al salir de la cuenta se cancela', () async {
      repo.error = const NetworkException();
      await entrar(9);

      await entrar(null);

      expect(activos(), isEmpty);
    });

    test('al cerrar el provider se cancela', () async {
      repo.error = const NetworkException();
      await entrar(9);
      final otro = SincronizacionUsosProvider(
        sincronizarUseCase: provider.sincronizarUseCase,
        cola: cola,
        crearTimer: (espera, accion) {
          final timer = _TimerFalso(espera, accion);
          timers.add(timer);
          return timer;
        },
      );
      await otro.cambiarAlumno(9);
      expect(activos(), hasLength(2));

      otro.dispose();

      expect(activos(), hasLength(1));
    });

    test('un registro nuevo durante la espera no deja dos reintentos', () async {
      repo.error = const NetworkException();
      await entrar(9);
      await cola.guardar(_pendiente('nuevo'));

      await provider.colaCambiada(encolado: true);

      expect(activos(), hasLength(1));
    });

    testWidgets('al volver a la app se envía; oculta no reintenta', (
      tester,
    ) async {
      void estado(AppLifecycleState valor) =>
          tester.binding.handleAppLifecycleStateChanged(valor);
      addTearDown(() => estado(AppLifecycleState.resumed));
      estado(AppLifecycleState.resumed);
      final visible = SincronizacionUsosProvider(
        sincronizarUseCase: provider.sincronizarUseCase,
        cola: cola,
        cambiosConectividad: const Stream.empty(),
        crearTimer: (espera, accion) {
          final timer = _TimerFalso(espera, accion);
          timers.add(timer);
          return timer;
        },
      )..iniciar();
      addTearDown(visible.dispose);
      alumno = 9;
      repo.error = const NetworkException();
      await visible.cambiarAlumno(9);
      expect(activos(), hasLength(1));

      estado(AppLifecycleState.inactive);
      expect(activos(), hasLength(1), reason: 'aún a la vista');
      estado(AppLifecycleState.hidden);
      estado(AppLifecycleState.paused);
      expect(activos(), isEmpty);

      repo.error = null;
      estado(AppLifecycleState.hidden);
      estado(AppLifecycleState.inactive);
      estado(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(repo.claves, ['a', 'a']);
      expect(visible.pendientes, isEmpty);
    });

    testWidgets('un envío que termina con la app oculta no deja reintento', (
      tester,
    ) async {
      void estado(AppLifecycleState valor) =>
          tester.binding.handleAppLifecycleStateChanged(valor);
      addTearDown(() => estado(AppLifecycleState.resumed));
      estado(AppLifecycleState.resumed);
      alumno = 9;
      repo
        ..espera = Completer<void>()
        ..error = const NetworkException();
      final visible = SincronizacionUsosProvider(
        sincronizarUseCase: provider.sincronizarUseCase,
        cola: cola,
        cambiosConectividad: const Stream.empty(),
        crearTimer: (espera, accion) {
          final timer = _TimerFalso(espera, accion);
          timers.add(timer);
          return timer;
        },
      )..iniciar();
      addTearDown(visible.dispose);
      final envio = visible.cambiarAlumno(9);
      await tester.pump();
      estado(AppLifecycleState.inactive);
      estado(AppLifecycleState.hidden);
      estado(AppLifecycleState.paused);

      repo.espera!.complete();
      await envio;

      expect(activos(), isEmpty);
    });
  });

  group('Diagnóstico de fallos — HU-AL-03', () {
    test('sin conexión es espera normal: no hay error ni registro', () async {
      repo.error = const NetworkException();
      await entrar(9);

      expect(provider.error, isNull);
      expect(errores, isEmpty);
    });

    test('un error inesperado se registra y se muestra', () async {
      repo.error = StateError('dato-sensible');
      await entrar(9);

      expect(provider.error, contains('Se volverá a intentar'));
      expect(provider.error, isNot(contains('dato-sensible')));
      expect(errores.single.$2, isA<StateError>());
      expect(timers.where((t) => t.isActive), hasLength(1));
    });

    test('los fallos repetidos se cuentan y al recuperarse se limpian', () async {
      repo.error = const ServerException();
      await entrar(9);
      await provider.sincronizar();
      await provider.sincronizar();

      expect(errores.map((e) => e.$1), [
        contains('fallo seguido 1'),
        contains('fallo seguido 2'),
        contains('fallo seguido 3'),
      ]);
      expect(provider.error, const ServerException().message);

      repo.error = null;
      await provider.sincronizar();
      expect(provider.error, isNull);
      expect(errores, hasLength(3));

      await cola.guardar(_pendiente('b'));
      repo.error = const ServerException();
      await provider.sincronizar();
      expect(errores.last.$1, contains('fallo seguido 1'));
    });

    test('sesión rechazada por el servidor: pide entrar de nuevo', () async {
      repo.error = const AuthException('Tu sesión expiró.');
      await entrar(9);

      expect(provider.error, 'Tu sesión expiró.');
      expect(errores.single.$2, isA<AuthException>());
      expect(provider.pendientes, hasLength(1));
    });

    test('no poder leer la cola se registra, se muestra y se reintenta', () async {
      cola.fallaLectura = true;
      await entrar(9);

      expect(provider.error, contains('revisar tus registros'));
      expect(
        errores.map((e) => e.$1),
        contains('Leer usos pendientes'),
      );
      final activo = timers.where((t) => t.isActive).single;

      cola.fallaLectura = false;
      activo.vencer();
      await pumpEventQueue();

      expect(provider.error, isNull);
      expect(repo.claves, ['a']);
    });

    test('si solo falla el refresco tras enviar, también se reintenta', () async {
      cola.fallaLeerRechazos = true;
      await entrar(9);

      expect(repo.claves, ['a'], reason: 'el envío sí funcionó');
      expect(provider.error, isNotNull);
      final activo = timers.where((t) => t.isActive).single;

      cola.fallaLeerRechazos = false;
      activo.vencer();
      await pumpEventQueue();
      expect(provider.error, isNull);
    });

    test('un refresco fallido sin nada encolado también se reintenta', () async {
      await entrar(9);
      cola.fallaLectura = true;

      await provider.colaCambiada(encolado: false);

      expect(provider.error, isNotNull);
      expect(timers.where((t) => t.isActive), hasLength(1));
    });

    test('no poder escribir en la cola se registra', () async {
      cola.fallaEscritura = true;
      await entrar(9);

      expect(errores.single.$2, isA<PersistenciaException>());
      expect(provider.error, isNotNull);
    });

    test('no poder borrar un aviso se registra y se muestra', () async {
      await cola.rechazar(_pendiente('r'), 'motivo');
      await entrar(9);
      cola.fallaEscritura = true;

      await provider.descartarAvisos();

      expect(errores.single.$1, 'Borrar avisos de rechazo');
      expect(provider.error, isNotNull);
      expect(provider.descartados, hasLength(1));
    });

    test('el error de un alumno no se muestra a otro', () async {
      repo.error = const ServerException();
      await entrar(9);
      expect(provider.error, isNotNull);

      await entrar(null);

      expect(provider.error, isNull);
    });

    test('un fallo del aviso de red se registra', () async {
      red.addError(StateError('plugin'));
      await pumpEventQueue();

      expect(errores.single.$1, 'Cambios de conectividad');
    });

    testWidgets('la tarjeta muestra el error y permite reintentar', (
      tester,
    ) async {
      cola.fallaLectura = true;
      await entrar(9);
      await tester.pumpWidget(
        ChangeNotifierProvider<SincronizacionUsosProvider>.value(
          value: provider,
          child: const MaterialApp(home: Scaffold(body: UsosPendientesCard())),
        ),
      );
      expect(find.byKey(const Key('usos_pendientes_error')), findsOneWidget);

      cola.fallaLectura = false;
      await tester.tap(find.byKey(const Key('usos_pendientes_reintentar')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('usos_pendientes_card')), findsNothing);
    });

    test('el log indica dónde y qué tipo, nunca el contenido', () {
      final lineas = <String?>[];
      final original = debugPrint;
      debugPrint = (mensaje, {wrapWidth}) => lineas.add(mensaje);
      addTearDown(() => debugPrint = original);

      registrarErrorEnLog('Sincronizar', StateError('token-secreto'), null);

      expect(lineas, ['[ERROR] Sincronizar: StateError']);
    });
  });

  group('UsosPendientesCard — HU-AL-03', () {
    Future<void> pantalla(WidgetTester tester) => tester.pumpWidget(
      ChangeNotifierProvider<SincronizacionUsosProvider>.value(
        value: provider,
        child: const MaterialApp(home: Scaffold(body: UsosPendientesCard())),
      ),
    );

    testWidgets('muestra el pendiente y lo reintenta', (tester) async {
      repo.error = const NetworkException();
      await entrar(9);
      await pantalla(tester);
      expect(find.text('LAB-PC-a'), findsOneWidget);

      repo.error = null;
      await tester.tap(find.byKey(const Key('usos_pendientes_reintentar')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('usos_pendientes_card')), findsNothing);
      expect(repo.claves, ['a', 'a']);
    });

    testWidgets('informa el motivo de un registro rechazado', (tester) async {
      repo.error = const ConflictException('El equipo ya está en uso.');
      await entrar(9);
      await pantalla(tester);
      expect(
        find.text('LAB-PC-a: El equipo ya está en uso.'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('usos_pendientes_entendido')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('usos_pendientes_descartados')),
        findsNothing,
      );
    });
  });
}
