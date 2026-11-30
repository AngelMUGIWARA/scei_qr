import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scei_qr/core/errors/app_exception.dart';
import 'package:scei_qr/dominio/uso.dart';
import 'package:scei_qr/features/usos/domain/repositories/usos_repository.dart';
import 'package:scei_qr/features/usos/domain/usecases/sincronizar_usos_pendientes_usecase.dart';
import 'package:scei_qr/features/usos/domain/uso_pendiente.dart';
import 'package:scei_qr/features/usos/presentation/providers/sincronizacion_usos_provider.dart';
import 'package:scei_qr/features/usos/presentation/widgets/usos_pendientes_card.dart';

import 'fakes_usos.dart';

class _FakeUsosRepository implements UsosRepository {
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

void main() {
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
    alumno = null;
    provider = SincronizacionUsosProvider(
      sincronizarUseCase: SincronizarUsosPendientesUseCase(
        repo,
        cola,
        () => alumno == null ? null : sesionAlumno(alumno!),
      ),
      cola: cola,
      cambiosConectividad: red.stream,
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
