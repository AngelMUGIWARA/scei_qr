import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:scei_qr/core/errors/app_exception.dart';
import 'package:scei_qr/features/usos/data/datasources/local/cola_usos_local_data_source.dart';
import 'package:scei_qr/features/usos/data/repositories/cola_usos_pendientes_repository_impl.dart';
import 'package:scei_qr/features/usos/domain/uso_pendiente.dart';
import 'package:shared_preferences/shared_preferences.dart';

UsoPendiente _pendiente(
  String clave, {
  int intentos = 0,
  int alumnoId = 9,
}) {
  return UsoPendiente(
    idempotencyKey: clave,
    alumnoId: alumnoId,
    qrToken: 'qr-$clave',
    equipoId: 12,
    equipoIdentificador: 'LAB-PC-001',
    creadoEn: DateTime.utc(2026, 11, 24, 10, 30),
    intentos: intentos,
  );
}

/// Como el plugin real: cambia la memoria antes de escribir en disco.
class _PrefsConFallo implements SharedPreferences {
  _PrefsConFallo(this.disco) : _memoria = {...disco};

  final Map<String, String> disco;
  final Map<String, String> _memoria;
  bool falla = false;
  bool lanza = false;

  @override
  String? getString(String key) => _memoria[key];

  @override
  Future<bool> setString(String key, String value) async {
    _memoria[key] = value;
    if (lanza) throw Exception('sin espacio');
    if (falla) return false;
    disco[key] = value;
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    _memoria.remove(key);
    if (falla) return false;
    disco.remove(key);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

ColaUsosPendientesRepositoryImpl _repoCon(SharedPreferences prefs) {
  return ColaUsosPendientesRepositoryImpl(
    SharedPreferencesColaUsosLocalDataSource(obtenerPrefs: () async => prefs),
  );
}

ColaUsosPendientesRepositoryImpl _repo() {
  return ColaUsosPendientesRepositoryImpl(
    SharedPreferencesColaUsosLocalDataSource(),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('ColaUsosPendientesRepositoryImpl — HU-AL-03', () {
    test('guarda, lista y cuenta los pendientes de forma persistente', () async {
      final repo = _repo();
      await repo.guardar(_pendiente('a'));
      await repo.guardar(_pendiente('b'));

      final recuperados = await _repo().listar();

      expect(recuperados, hasLength(2));
      expect(recuperados.map((p) => p.idempotencyKey), ['a', 'b']);
      expect(await _repo().contar(), 2);
    });

    test('guardar con la misma clave actualiza sin duplicar', () async {
      final repo = _repo();
      await repo.guardar(_pendiente('a'));
      await repo.guardar(_pendiente('a', intentos: 3));

      final pendientes = await repo.listar();

      expect(pendientes, hasLength(1));
      expect(pendientes.single.intentos, 3);
    });

    test('separa los pendientes de cada alumno', () async {
      final repo = _repo();
      await repo.guardar(_pendiente('a', alumnoId: 7));
      await repo.guardar(_pendiente('b'));

      final pendientes = await repo.listar(alumnoId: 9);

      expect(pendientes.single.idempotencyKey, 'b');
      expect(pendientes.single.alumnoId, 9);
      expect(await repo.contar(alumnoId: 7), 1);
    });

    test('escrituras simultáneas no se pisan', () async {
      final repo = _repo();
      await Future.wait([
        for (var i = 0; i < 10; i++) repo.guardar(_pendiente('$i')),
      ]);

      expect(await repo.contar(), 10);
    });

    test('un elemento corrupto no borra el resto de la cola', () async {
      final repo = _repo();
      await repo.guardar(_pendiente('a'));
      final prefs = await SharedPreferences.getInstance();
      final items = jsonDecode(prefs.getString('usos_pendientes_v1')!) as List;
      await prefs.setString(
        'usos_pendientes_v1',
        jsonEncode([
          {'qrToken': 5},
          ...items,
        ]),
      );

      expect((await repo.listar()).single.idempotencyKey, 'a');
    });

    for (final lanza in [false, true]) {
      final caso = lanza ? 'lanza' : 'devuelve false';

      test('si la escritura $caso, guardar falla y no aparenta éxito', () async {
        final disco = <String, String>{};
        final prefs = _PrefsConFallo(disco)
          ..falla = true
          ..lanza = lanza;
        final repo = _repoCon(prefs);

        await expectLater(
          repo.guardar(_pendiente('a')),
          throwsA(isA<PersistenciaException>()),
        );

        expect(await repo.listar(), isEmpty);
        // Tras reiniciar se lee del disco.
        expect(await _repoCon(_PrefsConFallo(disco)).listar(), isEmpty);
      });

      test('si la escritura $caso, se conserva lo ya guardado', () async {
        final disco = <String, String>{};
        final prefs = _PrefsConFallo(disco);
        final repo = _repoCon(prefs);
        await repo.guardar(_pendiente('a'));

        prefs
          ..falla = true
          ..lanza = lanza;
        await expectLater(
          repo.guardar(_pendiente('b')),
          throwsA(isA<PersistenciaException>()),
        );
        await expectLater(
          repo.eliminar('a'),
          throwsA(isA<PersistenciaException>()),
        );

        expect((await repo.listar()).single.idempotencyKey, 'a');
        final reinicio = await _repoCon(_PrefsConFallo(disco)).listar();
        expect(reinicio.single.idempotencyKey, 'a');
      });
    }

    test('rechazar cambia el pendiente por su aviso y sobrevive al reinicio', () async {
      final disco = <String, String>{};
      final repo = _repoCon(_PrefsConFallo(disco));
      await repo.guardar(_pendiente('a'));
      await repo.guardar(_pendiente('b'));

      await repo.rechazar(_pendiente('a'), 'El equipo ya está en uso.');

      final reinicio = _repoCon(_PrefsConFallo(disco));
      expect((await reinicio.listar()).single.idempotencyKey, 'b');
      expect(await reinicio.contar(), 1);
      final aviso = (await reinicio.listarRechazados(alumnoId: 9)).single;
      expect(aviso.pendiente.idempotencyKey, 'a');
      expect(aviso.motivo, 'El equipo ya está en uso.');
      expect(await reinicio.listarRechazados(alumnoId: 7), isEmpty);
    });

    test('si no se puede guardar el aviso, el pendiente no se pierde', () async {
      final disco = <String, String>{};
      final prefs = _PrefsConFallo(disco);
      final repo = _repoCon(prefs);
      await repo.guardar(_pendiente('a'));

      prefs.falla = true;
      await expectLater(
        repo.rechazar(_pendiente('a'), 'motivo'),
        throwsA(isA<PersistenciaException>()),
      );

      final reinicio = _repoCon(_PrefsConFallo(disco));
      expect((await reinicio.listar()).single.idempotencyKey, 'a');
      expect(await reinicio.listarRechazados(alumnoId: 9), isEmpty);
    });

    test('olvidar avisos no borra pendientes', () async {
      final repo = _repo();
      await repo.guardar(_pendiente('a'));
      await repo.guardar(_pendiente('b'));
      await repo.rechazar(_pendiente('b'), 'motivo');

      await repo.olvidarRechazos(['a', 'b']);

      expect((await repo.listar()).single.idempotencyKey, 'a');
      expect(await repo.listarRechazados(alumnoId: 9), isEmpty);
    });

    test('un fallo de lectura se informa con su tipo en toda operación', () async {
      final repo = ColaUsosPendientesRepositoryImpl(
        SharedPreferencesColaUsosLocalDataSource(
          obtenerPrefs: () async => throw Exception('sin acceso'),
        ),
      );
      final falla = throwsA(isA<PersistenciaException>());

      await expectLater(repo.listar(), falla);
      await expectLater(repo.contar(), falla);
      await expectLater(repo.listarRechazados(alumnoId: 9), falla);
      await expectLater(repo.guardar(_pendiente('a')), falla);
      await expectLater(repo.eliminar('a'), falla);
      await expectLater(repo.rechazar(_pendiente('a'), 'm'), falla);
      await expectLater(repo.olvidarRechazos(['a']), falla);
    });

    test('un fallo de escritura no bloquea la siguiente', () async {
      final prefs = _PrefsConFallo({})..falla = true;
      final repo = _repoCon(prefs);
      await expectLater(
        repo.guardar(_pendiente('a')),
        throwsA(isA<PersistenciaException>()),
      );

      prefs.falla = false;
      await repo.guardar(_pendiente('b'));

      expect((await repo.listar()).single.idempotencyKey, 'b');
    });

    test('eliminar quita solo el pendiente indicado', () async {
      final repo = _repo();
      await repo.guardar(_pendiente('a'));
      await repo.guardar(_pendiente('b'));

      await repo.eliminar('a');

      final pendientes = await repo.listar();
      expect(pendientes, hasLength(1));
      expect(pendientes.single.idempotencyKey, 'b');
    });
  });
}
