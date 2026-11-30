import 'package:flutter_test/flutter_test.dart';
import 'package:scei_qr/core/errors/app_exception.dart';
import 'package:scei_qr/dominio/uso.dart';
import 'package:scei_qr/features/usos/domain/pagina_usos.dart';
import 'package:scei_qr/features/usos/domain/repositories/usos_repository.dart';
import 'package:scei_qr/features/usos/domain/usecases/sincronizar_usos_pendientes_usecase.dart';
import 'package:scei_qr/features/usos/domain/uso_pendiente.dart';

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

  _FakeUsosRepository({this.errorPorToken = const {}});

  final Map<String, Object> errorPorToken;
  final List<String> tokens = [];
  final List<String> claves = [];
  final List<String> accesos = [];

  @override
  Future<Uso> iniciarUso(
    String qrToken, {
    required String accessToken,
    String? idempotencyKey,
  }) async {
    tokens.add(qrToken);
    claves.add(idempotencyKey ?? '');
    accesos.add(accessToken);
    final error = errorPorToken[qrToken];
    if (error != null) throw error;
    return Uso(
      id: 1,
      alumnoId: 9,
      equipoId: 12,
      inicio: DateTime.utc(2026, 11, 24, 10, 30),
      estado: EstadoUso.activo,
    );
  }
}

UsoPendiente _pendiente(String clave, {int alumnoId = 9}) {
  return UsoPendiente(
    idempotencyKey: clave,
    alumnoId: alumnoId,
    qrToken: 'qr-$clave',
    equipoId: 12,
    equipoIdentificador: 'LAB-PC-001',
    creadoEn: DateTime.utc(2026, 11, 24, 10, 30),
  );
}

int _lecturas = 0;

void main() {
  setUp(() => _lecturas = 0);

  group('SincronizarUsosPendientesUseCase — HU-AL-03', () {
    test('envía los pendientes con su misma clave y vacía la cola', () async {
      final repo = _FakeUsosRepository();
      final cola = FakeColaUsosPendientes([_pendiente('a'), _pendiente('b')]);

      final resultado = await SincronizarUsosPendientesUseCase(
        repo,
        cola,
        sesionAlumno,
      )();

      expect(resultado.sincronizados, 2);
      expect(resultado.fallidos, 0);
      expect(cola.items, isEmpty);
      expect(repo.tokens, ['qr-a', 'qr-b']);
      expect(repo.claves, ['a', 'b']);
    });

    test('sin conexión se detiene y conserva la cola', () async {
      final repo = _FakeUsosRepository(
        errorPorToken: {'qr-a': const NetworkException()},
      );
      final cola = FakeColaUsosPendientes([_pendiente('a'), _pendiente('b')]);

      final resultado = await SincronizarUsosPendientesUseCase(
        repo,
        cola,
        sesionAlumno,
      )();

      expect(resultado.interrumpido, isTrue);
      expect(resultado.sincronizados, 0);
      expect(cola.items, hasLength(2));
      expect(repo.tokens, ['qr-a']);
    });

    test('un 409 descarta el pendiente para no bloquear la cola', () async {
      final repo = _FakeUsosRepository(
        errorPorToken: {
          'qr-a': const ConflictException('El equipo ya está en uso.'),
        },
      );
      final cola = FakeColaUsosPendientes([_pendiente('a'), _pendiente('b')]);

      final resultado = await SincronizarUsosPendientesUseCase(
        repo,
        cola,
        sesionAlumno,
      )();

      expect(resultado.sincronizados, 1);
      expect(resultado.descartados.single.pendiente.idempotencyKey, 'a');
      expect(resultado.descartados.single.motivo, 'El equipo ya está en uso.');
      expect(cola.items, isEmpty);
    });

    test('no envía los pendientes de otro alumno', () async {
      final repo = _FakeUsosRepository();
      final cola = FakeColaUsosPendientes([
        _pendiente('a', alumnoId: 7),
        _pendiente('b'),
      ]);

      await SincronizarUsosPendientesUseCase(repo, cola, sesionAlumno)();

      expect(repo.claves, ['b']);
      expect(cola.items.single.idempotencyKey, 'a');
    });

    test('se detiene si cambia la sesión a mitad del envío', () async {
      final repo = _FakeUsosRepository();
      final cola = FakeColaUsosPendientes([_pendiente('a'), _pendiente('b')]);

      final resultado = await SincronizarUsosPendientesUseCase(
        repo,
        cola,
        () => sesionAlumno(repo.claves.isEmpty ? 9 : 7),
      )();

      expect(resultado.interrumpido, isTrue);
      expect(repo.claves, ['a']);
      expect(cola.items.single.idempotencyKey, 'b');
    });

    test('cambiar de cuenta justo tras validarla no cambia el token', () async {
      var sesion = sesionAlumno();
      final repo = _FakeUsosRepository();
      final cola = FakeColaUsosPendientes([_pendiente('a'), _pendiente('b')]);

      final resultado = await SincronizarUsosPendientesUseCase(repo, cola, () {
        final leida = sesion;
        // La 1.ª lectura es al listar; la 2.ª valida el primer envío.
        if (++_lecturas == 2) sesion = sesionAlumno(7);
        return leida;
      })();

      expect(repo.accesos, ['jwt-9']);
      expect(repo.claves, ['a']);
      expect(resultado.interrumpido, isTrue);
      expect(cola.items.single.idempotencyKey, 'b');
      expect(cola.items.single.alumnoId, 9);
    });

    test('no poder escribir en la cola no convierte un envío en rechazo', () async {
      final repo = _FakeUsosRepository(
        errorPorToken: {
          'qr-b': const ConflictException('El equipo ya está en uso.'),
          'qr-c': const ServerException(),
        },
      );
      final cola = FakeColaUsosPendientes([
        _pendiente('a'),
        _pendiente('b'),
        _pendiente('c'),
        _pendiente('d'),
      ])..fallaEscritura = true;

      final resultado = await SincronizarUsosPendientesUseCase(
        repo,
        cola,
        sesionAlumno,
      )();

      expect(repo.claves, ['a', 'b', 'c', 'd']);
      expect(resultado.sincronizados, 2);
      expect(resultado.fallidos, 2);
      expect(resultado.descartados, isEmpty);
    });

    test('sin alumno con sesión no envía nada', () async {
      final repo = _FakeUsosRepository();
      final cola = FakeColaUsosPendientes([_pendiente('a')]);

      await SincronizarUsosPendientesUseCase(repo, cola, () => null)();

      expect(repo.claves, isEmpty);
      expect(cola.items, hasLength(1));
    });

    test('un error de servidor incrementa los intentos y conserva el item', () async {
      final repo = _FakeUsosRepository(
        errorPorToken: {'qr-a': const ServerException()},
      );
      final cola = FakeColaUsosPendientes([_pendiente('a')]);

      final resultado = await SincronizarUsosPendientesUseCase(
        repo,
        cola,
        sesionAlumno,
      )();

      expect(resultado.fallidos, 1);
      expect(cola.items.single.intentos, 1);
    });
  });
}
