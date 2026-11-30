import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:scei_qr/core/errors/app_exception.dart';
import 'package:scei_qr/dominio/equipo.dart';
import 'package:scei_qr/dominio/uso.dart';
import 'package:scei_qr/features/usos/domain/pagina_usos.dart';
import 'package:scei_qr/features/usos/domain/repositories/usos_repository.dart';
import 'package:scei_qr/features/usos/domain/usecases/registrar_uso_usecase.dart';
import 'package:scei_qr/features/usos/domain/resultado_sincronizacion.dart';
import 'package:scei_qr/features/usos/domain/uso_pendiente.dart';
import 'package:scei_qr/features/usos/presentation/providers/registrar_uso_provider.dart';

import 'fakes_usos.dart';

class _FakeUsosRepository implements UsosRepository {
  // HU-AL-05: no se usa en estas pruebas.
  @override
  Future<PaginaUsos> obtenerMisRegistros({
    required int desde,
    required int cantidad,
  }) async => throw UnimplementedError();

  _FakeUsosRepository({this.uso, this.error, this.usoPorClave = const {}});

  final Map<String, Uso> usoPorClave;
  // HU-AL-04: no se usa en estas pruebas.
  @override
  Future<Uso?> obtenerUsoActivo() async => null;

  @override
  Future<Uso> finalizarUso(int usoId) async => throw UnimplementedError();


  Uso? uso;
  Object? error;
  Completer<Uso>? espera;
  void Function()? alEnviar;
  final List<String> tokens = [];
  final List<String?> clavesIdempotencia = [];
  final List<String> accesos = [];

  @override
  Future<Uso> iniciarUso(
    String qrToken, {
    required String accessToken,
    String? idempotencyKey,
  }) async {
    alEnviar?.call();
    tokens.add(qrToken);
    clavesIdempotencia.add(idempotencyKey);
    accesos.add(accessToken);
    final pendiente = espera;
    if (pendiente != null) return pendiente.future;
    if (error != null) throw error!;
    return usoPorClave[idempotencyKey] ?? uso!;
  }
}

const equipo = Equipo(
  id: 12,
  identificador: 'LAB-PC-001',
  nombre: 'LAB-PC-001',
  ubicacion: 'Fila A, Mesa 3',
  activo: true,
  qrToken: 'qr-token',
);

final usoRegistrado = Uso(
  id: 5,
  alumnoId: 9,
  equipoId: 12,
  inicio: DateTime.utc(2026, 11, 8, 15, 30),
  estado: EstadoUso.activo,
  equipo: equipo,
);

RegistrarUsoProvider _provider(
  _FakeUsosRepository repo,
  FakeColaUsosPendientes cola,
) {
  return RegistrarUsoProvider(
    registrarUsoUseCase: RegistrarUsoUseCase(repo, cola, sesionAlumno),
    equipo: equipo,
    qrToken: 'qr-token',
  );
}

void main() {
  group('RegistrarUsoProvider — HU-AL-03', () {
    UsoPendiente guardado(String clave, {int alumnoId = 9, String? qr}) =>
        UsoPendiente(
          idempotencyKey: clave,
          alumnoId: alumnoId,
          qrToken: qr ?? 'qr-token',
          equipoId: 12,
          equipoIdentificador: 'LAB-PC-001',
          creadoEn: DateTime.utc(2026, 11, 24),
        );

    test('inicia en estado confirmando (pide confirmación antes de guardar)', () {
      final cola = FakeColaUsosPendientes();
      final provider = _provider(
        _FakeUsosRepository(uso: usoRegistrado),
        cola,
      );
      addTearDown(provider.dispose);

      expect(provider.status, RegistroUsoStatus.confirmando);
      expect(provider.uso, isNull);
      expect(cola.items, isEmpty);
    });

    test('confirmar guarda el uso con el qrToken y una clave de idempotencia', () async {
      final repo = _FakeUsosRepository(uso: usoRegistrado);
      final cola = FakeColaUsosPendientes();
      final provider = _provider(repo, cola);
      addTearDown(provider.dispose);

      await provider.confirmar();

      expect(provider.status, RegistroUsoStatus.registrado);
      expect(provider.uso, same(usoRegistrado));
      expect(repo.tokens, ['qr-token']);
      expect(repo.clavesIdempotencia.single, isNotNull);
      expect(repo.clavesIdempotencia.single, isNotEmpty);
      expect(cola.items, isEmpty);
      expect(provider.error, isNull);
    });

    test('toques repetidos mientras guarda → una sola petición', () async {
      final repo = _FakeUsosRepository();
      final pendiente = Completer<Uso>();
      repo.espera = pendiente;
      final cola = FakeColaUsosPendientes();
      final provider = _provider(repo, cola);
      addTearDown(provider.dispose);

      final primero = provider.confirmar();
      final segundo = provider.confirmar();
      await Future<void>.delayed(Duration.zero);

      expect(provider.status, RegistroUsoStatus.registrando);
      expect(repo.tokens, hasLength(1));

      pendiente.complete(usoRegistrado);
      await Future.wait([primero, segundo]);

      expect(provider.status, RegistroUsoStatus.registrado);
    });

    test('sin conexión deja el uso en la cola y queda pendiente', () async {
      final repo = _FakeUsosRepository(error: const NetworkException());
      final cola = FakeColaUsosPendientes();
      final provider = _provider(repo, cola);
      addTearDown(provider.dispose);

      await provider.confirmar();

      expect(provider.status, RegistroUsoStatus.pendiente);
      expect(provider.error, isNull);
      expect(provider.uso, isNull);
      expect(cola.items, hasLength(1));
      expect(cola.items.single.qrToken, 'qr-token');
      expect(cola.items.single.equipoIdentificador, 'LAB-PC-001');
    });

    for (final fallo in const [NetworkException(), ServerException()]) {
      test('reintentar tras ${fallo.runtimeType} usa la misma clave', () async {
        final repo = _FakeUsosRepository(uso: usoRegistrado, error: fallo);
        final cola = FakeColaUsosPendientes();
        final provider = _provider(repo, cola);
        addTearDown(provider.dispose);

        await provider.confirmar();
        repo.error = null;
        await provider.reintentar();

        expect(provider.status, RegistroUsoStatus.registrado);
        expect(repo.clavesIdempotencia, hasLength(2));
        expect(repo.clavesIdempotencia.toSet(), hasLength(1));
        expect(cola.items, isEmpty);
      });
    }

    test('reintentar un pendiente rechazado lo saca de la cola', () async {
      final repo = _FakeUsosRepository(error: const NetworkException());
      final cola = FakeColaUsosPendientes();
      final provider = _provider(repo, cola);
      addTearDown(provider.dispose);

      await provider.confirmar();
      repo.error = const ConflictException('El equipo ya está en uso.');
      await provider.reintentar();

      expect(provider.status, RegistroUsoStatus.error);
      expect(provider.error, 'El equipo ya está en uso.');
      expect(cola.items, isEmpty);
    });

    for (final (nombre, error, encolado) in <(String, Object?, bool)>[
      ('registrado', null, false),
      ('sin conexión', const NetworkException(), true),
      ('error de servidor', const ServerException(), true),
      ('sesión expirada', const AuthException(), true),
      ('rechazado', const ConflictException('En uso.'), false),
    ]) {
      test('$nombre: avisa a la cola con encolado=$encolado', () async {
        final repo = _FakeUsosRepository(uso: usoRegistrado, error: error);
        final avisos = <bool>[];
        final provider = RegistrarUsoProvider(
          registrarUsoUseCase: RegistrarUsoUseCase(
            repo,
            FakeColaUsosPendientes(),
            sesionAlumno,
          ),
          equipo: equipo,
          qrToken: 'qr-token',
          alCambiarCola: ({required encolado}) async => avisos.add(encolado),
        );
        addTearDown(provider.dispose);

        await provider.confirmar();

        expect(avisos, [encolado]);
      });
    }

    group('resultado de la sincronización con la pantalla abierta', () {
      late StreamController<ResultadoSincronizacion> resultados;
      late _FakeUsosRepository repo;
      late FakeColaUsosPendientes cola;
      late RegistrarUsoProvider provider;

      setUp(() {
        resultados = StreamController.broadcast(sync: true);
        repo = _FakeUsosRepository(error: const NetworkException());
        cola = FakeColaUsosPendientes();
        provider = RegistrarUsoProvider(
          registrarUsoUseCase: RegistrarUsoUseCase(repo, cola, sesionAlumno),
          equipo: equipo,
          qrToken: 'qr-token',
          resultados: resultados.stream,
        );
      });

      tearDown(() {
        provider.dispose();
        resultados.close();
      });

      ResultadoSincronizacion confirmado(UsoPendiente pendiente, {Uso? uso}) =>
          ResultadoSincronizacion(
            confirmados: [
              UsoConfirmado(pendiente: pendiente, uso: uso ?? usoRegistrado),
            ],
          );

      ResultadoSincronizacion rechazado(UsoPendiente pendiente) =>
          ResultadoSincronizacion(
            descartados: [
              UsoDescartado(pendiente: pendiente, motivo: 'En uso.'),
            ],
          );

      test('confirmado → la pantalla pasa a registrado', () async {
        await provider.confirmar();
        expect(provider.status, RegistroUsoStatus.pendiente);
        var avisos = 0;
        provider.addListener(() => avisos++);

        resultados.add(confirmado(cola.items.single));

        expect(provider.status, RegistroUsoStatus.registrado);
        expect(provider.uso, same(usoRegistrado));
        expect(avisos, greaterThan(0));
      });

      test('confirmado tras un error de servidor → registrado', () async {
        repo.error = const ServerException();
        await provider.confirmar();

        resultados.add(confirmado(cola.items.single));

        expect(provider.status, RegistroUsoStatus.registrado);
        expect(provider.error, isNull);
        expect(provider.reintentable, isFalse);
      });

      test('rechazado → muestra el motivo y guarda el aviso hasta salir', () async {
        await provider.confirmar();
        final pendiente = cola.items.single;
        await cola.rechazar(pendiente, 'En uso.');

        resultados.add(rechazado(pendiente));
        await pumpEventQueue();

        expect(provider.status, RegistroUsoStatus.error);
        expect(provider.error, 'En uso.');
        expect(provider.reintentable, isFalse);
        expect(cola.rechazados, hasLength(1));

        await provider.avisoVisto();
        expect(cola.rechazados, isEmpty);
      });

      test('el resultado de otro registro no cambia la pantalla', () async {
        await provider.confirmar();

        resultados.add(confirmado(guardado('otro')));
        resultados.add(rechazado(guardado('otro')));

        expect(provider.status, RegistroUsoStatus.pendiente);
      });

      test('si llega durante un reintento propio sin red, se aplica', () async {
        await provider.confirmar();
        final pendiente = cola.items.single;
        repo.espera = Completer<Uso>();
        final reintento = provider.reintentar();
        await pumpEventQueue();

        resultados.add(confirmado(pendiente));
        expect(provider.status, RegistroUsoStatus.registrando);
        resultados.add(confirmado(guardado('otro')));
        repo.espera!.completeError(const NetworkException());
        await reintento;

        expect(provider.status, RegistroUsoStatus.registrado);
      });

      test('no cambia una respuesta definitiva ya mostrada', () async {
        await provider.confirmar();
        final pendiente = cola.items.single;
        resultados.add(confirmado(pendiente));

        resultados.add(rechazado(pendiente));

        expect(provider.status, RegistroUsoStatus.registrado);
      });

      test('un uso ya finalizado no se muestra como registrado', () async {
        await provider.confirmar();
        final primera = cola.items.single;
        await cola.eliminar(primera.idempotencyKey);

        resultados.add(
          confirmado(
            primera,
            uso: Uso(
              id: 4,
              alumnoId: 9,
              equipoId: 12,
              inicio: DateTime.utc(2026, 11, 7),
              fin: DateTime.utc(2026, 11, 7, 1),
              estado: EstadoUso.finalizado,
            ),
          ),
        );
        expect(provider.status, RegistroUsoStatus.error);
        expect(provider.reintentable, isTrue);

        repo
          ..error = null
          ..uso = usoRegistrado;
        await provider.reintentar();
        expect(provider.status, RegistroUsoStatus.registrado);
        expect(repo.clavesIdempotencia.toSet(), hasLength(2));
      });

      test('con la pantalla cerrada se ignora', () async {
        final otro = RegistrarUsoProvider(
          registrarUsoUseCase: RegistrarUsoUseCase(repo, cola, sesionAlumno),
          equipo: equipo,
          qrToken: 'qr-token',
          resultados: resultados.stream,
        );
        await otro.confirmar();
        final pendiente = cola.items.single;
        otro.dispose();

        resultados.add(confirmado(pendiente));

        expect(otro.status, RegistroUsoStatus.pendiente);
      });
    });

    for (final (nombre, aviso)
        in <(String, Future<void> Function({required bool encolado}))>[
          ('asíncrono', ({required encolado}) async => throw StateError('x')),
          ('síncrono', ({required encolado}) => throw StateError('x')),
        ]) {
      test('un fallo $nombre al refrescar la cola no se escapa', () async {
        final noCapturados = <Object>[];
        final registrados = <String>[];
        late RegistrarUsoProvider provider;
        await runZonedGuarded(() async {
          provider = RegistrarUsoProvider(
            registrarUsoUseCase: RegistrarUsoUseCase(
              _FakeUsosRepository(uso: usoRegistrado),
              FakeColaUsosPendientes(),
              sesionAlumno,
            ),
            equipo: equipo,
            qrToken: 'qr-token',
            alCambiarCola: aviso,
            registrarError: (contexto, _, _) => registrados.add(contexto),
          );
          await provider.confirmar();
          await pumpEventQueue();
        }, (error, _) => noCapturados.add(error));
        addTearDown(provider.dispose);

        expect(noCapturados, isEmpty);
        expect(registrados, ['Refrescar usos pendientes']);
        expect(provider.status, RegistroUsoStatus.registrado);
      });
    }

    test('refrescar la cola no retrasa el resultado en pantalla', () async {
      final refresco = Completer<void>();
      final provider = RegistrarUsoProvider(
        registrarUsoUseCase: RegistrarUsoUseCase(
          _FakeUsosRepository(uso: usoRegistrado),
          FakeColaUsosPendientes(),
          sesionAlumno,
        ),
        equipo: equipo,
        qrToken: 'qr-token',
        alCambiarCola: ({required encolado}) => refresco.future,
      );
      addTearDown(provider.dispose);

      await provider.confirmar();

      expect(provider.status, RegistroUsoStatus.registrado);
      expect(provider.enviando, isFalse);
      refresco.complete();
    });

    test('un error inesperado al registrar queda registrado', () async {
      final registrados = <String>[];
      final provider = RegistrarUsoProvider(
        registrarUsoUseCase: RegistrarUsoUseCase(
          _FakeUsosRepository(error: StateError('x')),
          FakeColaUsosPendientes(),
          sesionAlumno,
        ),
        equipo: equipo,
        qrToken: 'qr-token',
        registrarError: (contexto, _, _) => registrados.add(contexto),
      );
      addTearDown(provider.dispose);

      await provider.confirmar();

      expect(registrados, ['Registrar uso']);
      expect(provider.reintentable, isTrue);
    });

    test('rechazo visto en pantalla no deja aviso duplicado', () async {
      final repo = _FakeUsosRepository(
        error: const ConflictException('El equipo ya está en uso.'),
      );
      final cola = FakeColaUsosPendientes();
      final provider = _provider(repo, cola);
      addTearDown(provider.dispose);

      await provider.confirmar();

      expect(provider.error, 'El equipo ya está en uso.');
      expect(cola.rechazados, hasLength(1), reason: 'aún no sale');

      await provider.avisoVisto();
      expect(cola.rechazados, isEmpty);
    });

    test('rechazo con la pantalla ya cerrada queda como aviso', () async {
      final repo = _FakeUsosRepository()..espera = Completer<Uso>();
      final cola = FakeColaUsosPendientes();
      final provider = _provider(repo, cola);

      final envio = provider.confirmar();
      await pumpEventQueue();
      provider.dispose();
      repo.espera!.completeError(
        const ConflictException('El equipo ya está en uso.'),
      );
      await envio;

      expect(cola.items, isEmpty);
      expect(cola.rechazados.single.motivo, 'El equipo ya está en uso.');
    });

    test('sesión expirada conserva el registro en la cola', () async {
      final repo = _FakeUsosRepository(error: const AuthException('Expiró.'));
      final cola = FakeColaUsosPendientes();
      final provider = _provider(repo, cola);
      addTearDown(provider.dispose);

      await provider.confirmar();

      expect(provider.error, 'Expiró.');
      expect(cola.items, hasLength(1));
      expect(cola.rechazados, isEmpty);
    });

    test('sin poder guardar no envía, lo informa y se reintenta', () async {
      final repo = _FakeUsosRepository(error: const NetworkException());
      final cola = FakeColaUsosPendientes()..fallaEscritura = true;
      final provider = _provider(repo, cola);
      addTearDown(provider.dispose);

      await provider.confirmar();

      expect(provider.status, RegistroUsoStatus.error);
      expect(provider.error, contains('No se pudo guardar'));
      expect(provider.reintentable, isTrue);
      expect(repo.tokens, isEmpty);

      cola.fallaEscritura = false;
      await provider.reintentar();

      expect(provider.status, RegistroUsoStatus.pendiente);
      expect(cola.items, hasLength(1));
      expect(repo.clavesIdempotencia.toSet(), hasLength(1));
    });

    test('si ya estaba guardado, sigue pendiente aunque falle escribir', () async {
      final repo = _FakeUsosRepository(error: const NetworkException());
      final cola = FakeColaUsosPendientes();
      final provider = _provider(repo, cola);
      addTearDown(provider.dispose);

      await provider.confirmar();
      cola.fallaEscritura = true;
      await provider.reintentar();

      expect(provider.status, RegistroUsoStatus.pendiente);
      expect(cola.items, hasLength(1));
    });

    test('no poder limpiar la cola no oculta un registro exitoso', () async {
      final repo = _FakeUsosRepository(uso: usoRegistrado);
      final cola = FakeColaUsosPendientes();
      repo.alEnviar = () => cola.fallaEscritura = true;
      final provider = _provider(repo, cola);
      addTearDown(provider.dispose);

      await provider.confirmar();

      expect(provider.status, RegistroUsoStatus.registrado);
    });

    test('no poder limpiar la cola no oculta el motivo del rechazo', () async {
      final repo = _FakeUsosRepository(
        error: const ConflictException('El equipo ya está en uso.'),
      );
      final cola = FakeColaUsosPendientes();
      repo.alEnviar = () => cola.fallaEscritura = true;
      final provider = _provider(repo, cola);
      addTearDown(provider.dispose);

      await provider.confirmar();

      expect(provider.error, 'El equipo ya está en uso.');
    });

    test('reintentar con otra cuenta no envía ni toca la cola', () async {
      var sesion = sesionAlumno();
      final repo = _FakeUsosRepository(
        uso: usoRegistrado,
        error: const NetworkException(),
      );
      final cola = FakeColaUsosPendientes();
      final provider = RegistrarUsoProvider(
        registrarUsoUseCase: RegistrarUsoUseCase(repo, cola, () => sesion),
        equipo: equipo,
        qrToken: 'qr-token',
      );
      addTearDown(provider.dispose);

      await provider.confirmar();
      sesion = sesionAlumno(7);
      repo.error = null;
      await provider.reintentar();

      expect(provider.status, RegistroUsoStatus.error);
      expect(repo.accesos, ['jwt-9']);
      expect(cola.items.single.alumnoId, 9);
    });

    test('cambiar de cuenta durante el envío conserva token y dueño', () async {
      var sesion = sesionAlumno();
      final repo = _FakeUsosRepository()..espera = Completer<Uso>();
      final cola = FakeColaUsosPendientes();
      final provider = RegistrarUsoProvider(
        registrarUsoUseCase: RegistrarUsoUseCase(repo, cola, () => sesion),
        equipo: equipo,
        qrToken: 'qr-token',
      );
      addTearDown(provider.dispose);

      final envio = provider.confirmar();
      await pumpEventQueue();
      sesion = sesionAlumno(7);
      repo.espera!.completeError(const NetworkException());
      await envio;

      expect(repo.accesos, ['jwt-9']);
      expect(cola.items.single.alumnoId, 9);
    });

    test('sin sesión de alumno no envía ni encola', () async {
      final repo = _FakeUsosRepository(uso: usoRegistrado);
      final cola = FakeColaUsosPendientes();
      final provider = RegistrarUsoProvider(
        registrarUsoUseCase: RegistrarUsoUseCase(repo, cola, () => null),
        equipo: equipo,
        qrToken: 'qr-token',
      );
      addTearDown(provider.dispose);

      await provider.confirmar();

      expect(provider.status, RegistroUsoStatus.error);
      expect(repo.tokens, isEmpty);
      expect(cola.items, isEmpty);
    });

    test(
      'error 409 muestra el mensaje del backend sin reintento automático',
      () async {
        final repo = _FakeUsosRepository(
          error: const ConflictException(
            'El equipo ya está en uso. Finaliza el uso actual.',
          ),
        );
        final cola = FakeColaUsosPendientes();
        final provider = _provider(repo, cola);
        addTearDown(provider.dispose);

        await provider.confirmar();

        expect(provider.status, RegistroUsoStatus.error);
        expect(
          provider.error,
          'El equipo ya está en uso. Finaliza el uso actual.',
        );
        expect(provider.reintentable, isFalse);
        expect(cola.items, isEmpty);
      },
    );

    test('error de servidor permite reintentar y conserva la clave', () async {
      final repo = _FakeUsosRepository(error: const ServerException());
      final cola = FakeColaUsosPendientes();
      final provider = _provider(repo, cola);
      addTearDown(provider.dispose);

      await provider.confirmar();

      expect(provider.status, RegistroUsoStatus.error);
      expect(provider.reintentable, isTrue);
      // El servidor pudo haberlo registrado: la clave no se puede perder.
      expect(
        cola.items.single.idempotencyKey,
        repo.clavesIdempotencia.single,
      );
    });

    test('el registro y su clave ya están guardados al enviar', () async {
      final repo = _FakeUsosRepository(uso: usoRegistrado);
      final cola = FakeColaUsosPendientes();
      String? claveGuardada;
      repo.alEnviar = () => claveGuardada = cola.items.single.idempotencyKey;
      final provider = _provider(repo, cola);
      addTearDown(provider.dispose);

      await provider.confirmar();

      expect(claveGuardada, isNotNull);
      expect(repo.clavesIdempotencia.single, claveGuardada);
      expect(cola.items, isEmpty);
    });

    test('una confirmación posterior reutiliza la clave sin respuesta', () async {
      final repo = _FakeUsosRepository(uso: usoRegistrado);
      final cola = FakeColaUsosPendientes([guardado('previa')]);
      final provider = _provider(repo, cola);
      addTearDown(provider.dispose);

      await provider.confirmar();

      expect(provider.status, RegistroUsoStatus.registrado);
      expect(repo.clavesIdempotencia, ['previa']);
      expect(cola.items, isEmpty);
    });

    test('no reutiliza la clave de otro alumno ni de otro equipo', () async {
      final repo = _FakeUsosRepository(uso: usoRegistrado);
      final cola = FakeColaUsosPendientes([
        guardado('ajena', alumnoId: 7),
        guardado('otro-equipo', qr: 'otro-qr'),
      ]);
      final provider = _provider(repo, cola);
      addTearDown(provider.dispose);

      await provider.confirmar();

      expect(
        repo.clavesIdempotencia.single,
        isNot(anyOf('ajena', 'otro-equipo')),
      );
      expect(cola.items, hasLength(2));
    });

    test('si la sincronización lo envió, reintentar usa la misma clave', () async {
      final repo = _FakeUsosRepository(error: const NetworkException());
      final cola = FakeColaUsosPendientes();
      final provider = _provider(repo, cola);
      addTearDown(provider.dispose);
      await provider.confirmar();
      await cola.eliminar(repo.clavesIdempotencia.single!);

      repo
        ..error = null
        ..uso = usoRegistrado;
      await provider.reintentar();

      expect(provider.status, RegistroUsoStatus.registrado);
      expect(repo.clavesIdempotencia.toSet(), hasLength(1));
      expect(cola.items, isEmpty);
    });

    test('una clave de un uso ya finalizado no aparenta un uso nuevo', () async {
      final repo = _FakeUsosRepository(
        uso: usoRegistrado,
        usoPorClave: {
          'vieja': Uso(
            id: 4,
            alumnoId: 9,
            equipoId: 12,
            inicio: DateTime.utc(2026, 11, 7),
            fin: DateTime.utc(2026, 11, 7, 1),
            estado: EstadoUso.finalizado,
          ),
        },
      );
      final cola = FakeColaUsosPendientes([guardado('vieja')]);
      final provider = _provider(repo, cola);
      addTearDown(provider.dispose);

      await provider.confirmar();

      expect(provider.status, RegistroUsoStatus.registrado);
      expect(provider.uso, same(usoRegistrado));
      expect(repo.clavesIdempotencia, hasLength(2));
      expect(repo.clavesIdempotencia.first, 'vieja');
      expect(cola.items, isEmpty);
    });
  });
}
