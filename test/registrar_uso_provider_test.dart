import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:scei_qr/core/errors/app_exception.dart';
import 'package:scei_qr/dominio/equipo.dart';
import 'package:scei_qr/dominio/uso.dart';
import 'package:scei_qr/features/usos/domain/repositories/usos_repository.dart';
import 'package:scei_qr/features/usos/domain/usecases/registrar_uso_usecase.dart';
import 'package:scei_qr/features/usos/presentation/providers/registrar_uso_provider.dart';

import 'fakes_usos.dart';

class _FakeUsosRepository implements UsosRepository {
  _FakeUsosRepository({this.uso, this.error});

  Uso? uso;
  Object? error;
  Completer<Uso>? espera;
  final List<String> tokens = [];
  final List<String?> clavesIdempotencia = [];
  final List<String> accesos = [];

  @override
  Future<Uso> iniciarUso(
    String qrToken, {
    required String accessToken,
    String? idempotencyKey,
  }) async {
    tokens.add(qrToken);
    clavesIdempotencia.add(idempotencyKey);
    accesos.add(accessToken);
    final pendiente = espera;
    if (pendiente != null) return pendiente.future;
    if (error != null) throw error!;
    return uso!;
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

    test('sin red y sin poder guardar no dice pendiente y se reintenta', () async {
      final repo = _FakeUsosRepository(error: const NetworkException());
      final cola = FakeColaUsosPendientes()..fallaEscritura = true;
      final provider = _provider(repo, cola);
      addTearDown(provider.dispose);

      await provider.confirmar();

      expect(provider.status, RegistroUsoStatus.error);
      expect(provider.error, contains('no se pudo guardar'));
      expect(provider.reintentable, isTrue);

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
      final cola = FakeColaUsosPendientes()..fallaEscritura = true;
      final provider = _provider(repo, cola);
      addTearDown(provider.dispose);

      await provider.confirmar();

      expect(provider.status, RegistroUsoStatus.registrado);
    });

    test('no poder limpiar la cola no oculta el motivo del rechazo', () async {
      final repo = _FakeUsosRepository(
        error: const ConflictException('El equipo ya está en uso.'),
      );
      final cola = FakeColaUsosPendientes()..fallaEscritura = true;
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

    test('error de servidor permite reintentar y no encola', () async {
      final repo = _FakeUsosRepository(error: const ServerException());
      final cola = FakeColaUsosPendientes();
      final provider = _provider(repo, cola);
      addTearDown(provider.dispose);

      await provider.confirmar();

      expect(provider.status, RegistroUsoStatus.error);
      expect(provider.reintentable, isTrue);
      expect(cola.items, isEmpty);
    });
  });
}
