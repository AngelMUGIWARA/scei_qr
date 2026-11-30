import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:scei_qr/core/errors/app_exception.dart';
import 'package:scei_qr/dominio/uso.dart';
import 'package:scei_qr/features/usos/domain/pagina_usos.dart';
import 'package:scei_qr/features/usos/domain/repositories/usos_repository.dart';
import 'package:scei_qr/features/usos/domain/usecases/obtener_mis_registros_usecase.dart';
import 'package:scei_qr/features/usos/presentation/providers/mis_registros_provider.dart';

Uso _uso(int id) => Uso(
  id: id,
  alumnoId: 9,
  equipoId: 12,
  inicio: DateTime.utc(2026, 11, 8, 15, 30),
  fin: DateTime.utc(2026, 11, 8, 17),
  estado: EstadoUso.finalizado,
);

PaginaUsos _pagina(List<int> ids, {bool hayMas = false}) =>
    PaginaUsos(registros: ids.map(_uso).toList(), hayMas: hayMas);

class _FakeUsosRepository implements UsosRepository {
  _FakeUsosRepository(this.responder);

  Future<PaginaUsos> Function(int desde) responder;
  final List<int> desdes = [];
  int? cantidad;

  @override
  Future<PaginaUsos> obtenerMisRegistros({
    required int desde,
    required int cantidad,
  }) {
    desdes.add(desde);
    this.cantidad = cantidad;
    return responder(desde);
  }

  @override
  Future<Uso> iniciarUso(
    String qrToken, {
    required String accessToken,
    String? idempotencyKey,
  }) async => throw UnimplementedError();

  @override
  Future<Uso?> obtenerUsoActivo() async => throw UnimplementedError();

  @override
  Future<Uso> finalizarUso(int usoId) async => throw UnimplementedError();
}

MisRegistrosProvider _provider(_FakeUsosRepository repo) =>
    MisRegistrosProvider(
      obtenerMisRegistrosUseCase: ObtenerMisRegistrosUseCase(repo),
    );

List<int> _ids(MisRegistrosProvider provider) => [
  for (final uso in provider.registros) uso.id,
];

void main() {
  group('MisRegistrosProvider — HU-AL-05', () {
    test('carga la primera página de 20 conservando el orden', () async {
      final repo = _FakeUsosRepository((_) async => _pagina([9, 8, 7]));
      final provider = _provider(repo);
      expect(provider.status, MisRegistrosStatus.cargando);

      await provider.cargar();

      expect(provider.status, MisRegistrosStatus.listo);
      expect(_ids(provider), [9, 8, 7]);
      expect(repo.desdes, [0]);
      expect(repo.cantidad, 20);
      expect(provider.hayMas, isFalse);
      expect(provider.estaVacio, isFalse);
    });

    test('sin registros queda vacío y no pide más', () async {
      final repo = _FakeUsosRepository((_) async => _pagina([]));
      final provider = _provider(repo);

      await provider.cargar();
      await provider.cargarMas();

      expect(provider.estaVacio, isTrue);
      expect(repo.desdes, [0]);
    });

    test('carga más hasta terminar', () async {
      final repo = _FakeUsosRepository(
        (desde) async =>
            desde == 0 ? _pagina([4, 3], hayMas: true) : _pagina([2, 1]),
      );
      final provider = _provider(repo);

      await provider.cargar();
      await provider.cargarMas();
      await provider.cargarMas();

      expect(_ids(provider), [4, 3, 2, 1]);
      expect(repo.desdes, [0, 2]);
    });

    test('un uso nuevo entre páginas no duplica registros', () async {
      final paginas = {
        0: _pagina([4, 3], hayMas: true),
        2: _pagina([3, 2], hayMas: true),
        4: _pagina([1]),
      };
      final repo = _FakeUsosRepository((desde) async => paginas[desde]!);
      final provider = _provider(repo);

      await provider.cargar();
      await provider.cargarMas();
      await provider.cargarMas();

      expect(_ids(provider), [4, 3, 2, 1]);
    });

    test('una página sin nada nuevo detiene la carga', () async {
      final repo = _FakeUsosRepository(
        (_) async => _pagina([2, 1], hayMas: true),
      );
      final provider = _provider(repo);

      await provider.cargar();
      await provider.cargarMas();
      await provider.cargarMas();

      expect(_ids(provider), [2, 1]);
      expect(provider.hayMas, isFalse);
      expect(repo.desdes, [0, 2]);
    });

    test('no lanza dos peticiones de la misma página', () async {
      final espera = Completer<PaginaUsos>();
      final repo = _FakeUsosRepository(
        (desde) async => desde == 0 ? _pagina([2], hayMas: true) : espera.future,
      );
      final provider = _provider(repo);
      await provider.cargar();

      final primera = provider.cargarMas();
      await provider.cargarMas();
      expect(provider.cargandoMas, isTrue);
      espera.complete(_pagina([1]));
      await primera;

      expect(repo.desdes, [0, 1]);
      expect(provider.cargandoMas, isFalse);
    });

    test('si falla la primera página queda en error y se recupera', () async {
      final repo = _FakeUsosRepository(
        (_) async => throw const NetworkException(),
      );
      final provider = _provider(repo);

      await provider.cargar();
      expect(provider.status, MisRegistrosStatus.error);
      expect(provider.mensaje, const NetworkException().message);

      repo.responder = (_) async => _pagina([1]);
      await provider.cargar();
      expect(provider.status, MisRegistrosStatus.listo);
      expect(provider.mensaje, isNull);
    });

    test('un error inesperado muestra un mensaje genérico', () async {
      final provider = _provider(
        _FakeUsosRepository((_) async => throw StateError('interno')),
      );

      await provider.cargar();

      expect(provider.mensaje, isNot(contains('interno')));
      expect(provider.status, MisRegistrosStatus.error);
    });

    test('si falla otra página conserva lo cargado y solo sigue al '
        'reintentar', () async {
      var falla = true;
      final repo = _FakeUsosRepository((desde) async {
        if (desde == 0) return _pagina([2], hayMas: true);
        if (falla) throw const NetworkException();
        return _pagina([1]);
      });
      final provider = _provider(repo);
      await provider.cargar();

      await provider.cargarMas();
      expect(_ids(provider), [2]);
      expect(provider.mensajeMas, isNotNull);

      await provider.cargarMas();
      expect(repo.desdes, [0, 1]);

      falla = false;
      await provider.cargarMas(reintentar: true);
      expect(_ids(provider), [2, 1]);
      expect(provider.mensajeMas, isNull);
    });

    test('si falla al actualizar conserva la lista', () async {
      final repo = _FakeUsosRepository((_) async => _pagina([1]));
      final provider = _provider(repo);
      await provider.cargar();

      repo.responder = (_) async => throw const NetworkException();
      await provider.cargar();

      expect(provider.status, MisRegistrosStatus.listo);
      expect(_ids(provider), [1]);
      expect(provider.mensaje, isNotNull);
    });

    test('al actualizar descarta la página anterior en curso', () async {
      final espera = Completer<PaginaUsos>();
      final repo = _FakeUsosRepository(
        (desde) async => desde == 0 ? _pagina([3], hayMas: true) : espera.future,
      );
      final provider = _provider(repo);
      await provider.cargar();
      final vieja = provider.cargarMas();

      repo.responder = (_) async => _pagina([4, 3]);
      await provider.cargar();
      espera.complete(_pagina([1]));
      await vieja;

      expect(_ids(provider), [4, 3]);
      expect(provider.cargandoMas, isFalse);
    });

    test('no notifica después de cerrarse la pantalla', () async {
      final espera = Completer<PaginaUsos>();
      final provider = _provider(_FakeUsosRepository((_) => espera.future));
      final carga = provider.cargar();

      provider.dispose();
      espera.complete(_pagina([1]));

      await expectLater(carga, completes);
    });
  });
}
