// HU-AD-08: historial de uso del administrador (filtros, orden y páginas).
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:scei_qr/core/compartir/compartir_archivo.dart';
import 'package:scei_qr/core/errors/app_exception.dart';
import 'package:scei_qr/dominio/exportacion.dart';
import 'package:scei_qr/features/exportacion/domain/repositories/exportacion_repository.dart';
import 'package:scei_qr/dominio/equipo.dart';
import 'package:scei_qr/dominio/filtro_historial_uso.dart';
import 'package:scei_qr/dominio/rol.dart';
import 'package:scei_qr/dominio/sesion.dart';
import 'package:scei_qr/dominio/uso.dart';
import 'package:scei_qr/features/auth/domain/usecases/cerrar_sesion_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/login_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/restore_session_usecase.dart';
import 'package:scei_qr/features/auth/presentation/providers/auth_provider.dart';
import 'package:scei_qr/features/auth/presentation/screens/home_screen.dart';
import 'package:scei_qr/features/equipos/domain/repositories/equipos_repository.dart';
import 'package:scei_qr/features/equipos/domain/usecases/listar_equipos_usecase.dart';
import 'package:scei_qr/features/usos/data/datasources/http_usos_data_source.dart';
import 'package:scei_qr/features/usos/data/models/uso_model.dart';
import 'package:scei_qr/features/usos/data/repositories/historial_uso_repository_impl.dart';
import 'package:scei_qr/features/usos/domain/pagina_historial_uso.dart';
import 'package:scei_qr/features/usos/domain/repositories/historial_uso_repository.dart';
import 'package:scei_qr/features/usos/domain/usecases/consultar_historial_uso_usecase.dart';
import 'package:scei_qr/features/usos/domain/usecases/finalizar_uso_admin_usecase.dart';
import 'package:scei_qr/features/usos/presentation/providers/historial_uso_provider.dart';
import 'package:scei_qr/features/usos/presentation/screens/historial_uso_screen.dart';

import 'fakes_auth.dart';
import 'fakes_exportacion.dart';

const _a1 = Equipo(
  id: 1,
  identificador: 'PC-A1',
  ubicacion: 'Fila 1',
  laboratorio: 'Lab A',
  activo: true,
);
const _a2 = Equipo(
  id: 2,
  identificador: 'PC-A2',
  ubicacion: 'Fila 2',
  laboratorio: 'Lab A',
  activo: false,
);
const _b1 = Equipo(
  id: 3,
  identificador: 'PC-B1',
  ubicacion: 'Fila 1',
  laboratorio: 'Lab B',
  activo: true,
);
const _sinLab = Equipo(
  id: 4,
  identificador: 'PC-00',
  ubicacion: 'Bodega',
  activo: true,
);

/// Hora local: así lo que se ve no depende de la zona del equipo de pruebas.
Uso _uso(
  int id, {
  Equipo equipo = _a1,
  DateTime? inicio,
  Duration? duracion = const Duration(minutes: 90),
  String? matricula = 'A0001',
}) {
  final empieza = (inicio ?? DateTime(2026, 3, 10, 9, 5)).toUtc();
  return Uso(
    id: id,
    alumnoId: 50,
    equipoId: equipo.id,
    inicio: empieza,
    fin: duracion == null ? null : empieza.add(duracion),
    estado: duracion == null ? EstadoUso.activo : EstadoUso.finalizado,
    equipo: equipo,
    alumno: AlumnoDeUso(
      id: 50,
      nombre: 'Ana Núñez',
      usuario: 'ana',
      matricula: matricula,
    ),
  );
}

/// Responde con [registros] partidos en páginas; registra cada filtro.
class _Historial implements HistorialUsoRepository {
  _Historial([this.registros = const []]);

  List<Uso> registros;
  Object? error;
  final List<FiltroHistorialUso> filtros = [];

  /// HU-AL-04.
  final List<int> finalizados = [];
  Future<Uso> Function(int usoId)? alFinalizar;

  @override
  Future<Uso> finalizarUso(int usoId) async {
    finalizados.add(usoId);
    final responder = alFinalizar;
    if (responder != null) return responder(usoId);
    return registros.firstWhere((uso) => uso.id == usoId);
  }

  @override
  Future<PaginaHistorialUso> consultarHistorial(
    FiltroHistorialUso filtro,
  ) async {
    filtros.add(filtro);
    final fallo = error;
    if (fallo != null) throw fallo;
    const tamano = FiltroHistorialUso.tamano;
    return PaginaHistorialUso(
      registros: registros
          .skip((filtro.pagina - 1) * tamano)
          .take(tamano)
          .toList(),
      total: registros.length,
      pagina: filtro.pagina,
      tamano: tamano,
    );
  }
}

class _Equipos implements EquiposRepository {
  final List<Equipo> equipos = const [_b1, _a2, _a1, _sinLab];
  Object? error;
  int consultas = 0;

  @override
  Future<List<Equipo>> listarEquipos({
    String? q,
    String? ubicacion,
    String? laboratorio,
    bool? activo,
  }) async {
    consultas++;
    final fallo = error;
    if (fallo != null) throw fallo;
    return equipos;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('FiltroHistorialUso', () {
    const base = FiltroHistorialUso();

    test('por defecto: inicio más reciente primero, página 1, sin filtros', () {
      expect(base.orden, ColumnaUso.inicio);
      expect(base.descendente, isTrue);
      expect(base.pagina, 1);
      expect(base.vacio, isTrue);
      expect(FiltroHistorialUso.tamano, 20);
    });

    test('la misma columna invierte; otra empieza en su sentido', () {
      expect(base.ordenarPor(ColumnaUso.inicio).descendente, isFalse);
      expect(
        base
            .ordenarPor(ColumnaUso.inicio)
            .ordenarPor(ColumnaUso.inicio)
            .descendente,
        isTrue,
      );
      for (final columna in [
        ColumnaUso.equipo,
        ColumnaUso.laboratorio,
        ColumnaUso.alumno,
      ]) {
        final f = base.ordenarPor(columna);
        expect((f.orden, f.descendente), (columna, false));
      }
      for (final columna in [ColumnaUso.fin, ColumnaUso.duracion]) {
        final f = base.ordenarPor(ColumnaUso.alumno).ordenarPor(columna);
        expect((f.orden, f.descendente), (columna, true));
      }
    });

    test('filtrar u ordenar vuelve a la página 1 y conserva lo demás', () {
      final f = base
          .conAlumno('ana')
          .conLaboratorio('Lab A')
          .conEquipo(1)
          .ordenarPor(ColumnaUso.equipo)
          .enPagina(3);
      expect(f.pagina, 3);
      for (final otro in [
        f.conAlumno('x'),
        f.conLaboratorio('Lab A'),
        f.conEquipo(2),
        f.conFechas(DateTime(2026), DateTime(2026, 1, 2)),
        f.ordenarPor(ColumnaUso.fin),
      ]) {
        expect(otro.pagina, 1);
      }
      final otro = f.conFechas(DateTime(2026), DateTime(2026, 1, 2));
      expect(otro.alumno, 'ana');
      expect(otro.laboratorio, 'Lab A');
      expect(otro.equipoId, 1);
      expect((otro.orden, otro.descendente), (ColumnaUso.equipo, false));
      expect(f.enPagina(4).alumno, 'ana');
      expect(f.enPagina(0).pagina, 1);
    });

    test('cambiar de laboratorio quita el equipo; el mismo lo conserva', () {
      final f = base.conLaboratorio('Lab A').conEquipo(1);
      expect(f.conLaboratorio('Lab A').equipoId, 1);
      expect(f.conLaboratorio('Lab B').equipoId, isNull);
      expect(f.conLaboratorio(null).equipoId, isNull);
    });

    test('el alumno se recorta y vacío es sin filtro', () {
      expect(base.conAlumno('  ana ').alumno, 'ana');
      expect(base.conAlumno('   ').alumno, isNull);
      expect(base.conAlumno(null).alumno, isNull);
      expect(base.conAlumno('x').vacio, isFalse);
    });

    test('sin filtros conserva el orden', () {
      final f = base
          .ordenarPor(ColumnaUso.alumno)
          .conAlumno('x')
          .conEquipo(1)
          .conLaboratorio('L')
          .conFechas(DateTime(2026), DateTime(2026));
      final limpio = f.sinFiltros();
      expect(limpio.vacio, isTrue);
      expect((limpio.orden, limpio.descendente), (ColumnaUso.alumno, false));
      for (final filtro in [
        base.conEquipo(1),
        base.conLaboratorio('L'),
        base.conFechas(DateTime(2026), null),
        base.conFechas(null, DateTime(2026)),
      ]) {
        expect(filtro.vacio, isFalse);
      }
    });

    test('las fechas son días locales completos', () {
      final f = base.conFechas(
        DateTime(2026, 3, 10, 15),
        DateTime(2026, 3, 31, 8),
      );
      expect(f.inicio, DateTime(2026, 3, 10));
      expect(f.fin, DateTime(2026, 4, 1));
      expect(base.inicio, isNull);
      expect(base.fin, isNull);
    });
  });

  group('PaginaHistorialUso', () {
    PaginaHistorialUso pagina(int total, int numero) => PaginaHistorialUso(
      registros: const [],
      total: total,
      pagina: numero,
      tamano: 20,
    );

    test('cuenta las páginas', () {
      expect(pagina(0, 1).totalPaginas, 1);
      expect(pagina(1, 1).totalPaginas, 1);
      expect(pagina(20, 1).totalPaginas, 1);
      expect(pagina(21, 1).totalPaginas, 2);
      expect(pagina(134, 1).totalPaginas, 7);
    });

    test('anterior y siguiente', () {
      expect(pagina(41, 1).hayAnterior, isFalse);
      expect(pagina(41, 1).haySiguiente, isTrue);
      expect(pagina(41, 2).hayAnterior, isTrue);
      expect(pagina(41, 3).haySiguiente, isFalse);
      expect(pagina(0, 1).haySiguiente, isFalse);
    });
  });

  group('UsoModel — alumno', () {
    final base = {
      'id': 1,
      'alumnoId': 50,
      'equipoId': 1,
      'inicio': '2026-03-10T15:05:00.000Z',
      'fin': null,
      'estado': 'ACTIVO',
    };

    test('lee nombre, usuario y matrícula', () {
      final uso = UsoModel.fromJson({
        ...base,
        'alumno': {
          'id': 50,
          'username': 'ana',
          'fullName': 'Ana Núñez',
          'matricula': 'A0001',
        },
      }).toEntity();
      expect(uso.alumno!.nombre, 'Ana Núñez');
      expect(uso.alumno!.usuario, 'ana');
      expect(uso.alumno!.matricula, 'A0001');
      expect(uso.alumno!.id, 50);
    });

    test('sin nombre usa el usuario; sin matrícula queda nula', () {
      final alumno = UsoModel.fromJson({
        ...base,
        'alumno': {
          'id': 50,
          'username': 'ana',
          'fullName': '',
          'matricula': '',
        },
      }).toEntity().alumno!;
      expect(alumno.nombre, 'ana');
      expect(alumno.matricula, isNull);
    });

    test('sin alumno o incompleto queda nulo', () {
      expect(UsoModel.fromJson(base).toEntity().alumno, isNull);
      expect(
        UsoModel.fromJson({
          ...base,
          'alumno': {'id': 50},
        }).toEntity().alumno,
        isNull,
      );
    });
  });

  group('HttpUsosDataSource — historial', () {
    late http.Request peticion;

    HistorialUsoRepositoryImpl repo(Object? cuerpo, {int status = 200}) =>
        HistorialUsoRepositoryImpl(
          HttpUsosDataSource(
            baseUrl: 'http://localhost:3000/api/v1/',
            tokenProvider: () async => 'jwt-admin',
            client: MockClient((r) async {
              peticion = r;
              return http.Response.bytes(
                utf8.encode(jsonEncode(cuerpo)),
                status,
                headers: {'content-type': 'application/json'},
              );
            }),
          ),
        );

    const vacia = {'items': <Object>[], 'total': 0, 'pagina': 1, 'tamano': 20};

    test('sin filtros pide la primera página ordenada por inicio', () async {
      await repo(vacia).consultarHistorial(const FiltroHistorialUso());
      expect(peticion.method, 'GET');
      expect(peticion.url.path, '/api/v1/usos/historial');
      expect(peticion.headers['Authorization'], 'Bearer jwt-admin');
      expect(peticion.url.queryParameters, {
        'orden': 'inicio',
        'dir': 'desc',
        'pagina': '1',
        'tamano': '20',
      });
    });

    test('envía cada filtro, el orden y la página', () async {
      final filtro = const FiltroHistorialUso()
          .conFechas(DateTime(2026, 3, 1), DateTime(2026, 3, 31))
          .conLaboratorio('Lab A')
          .conEquipo(7)
          .conAlumno('Núñez')
          .ordenarPor(ColumnaUso.duracion)
          .ordenarPor(ColumnaUso.duracion)
          .enPagina(3);
      await repo(vacia).consultarHistorial(filtro);
      expect(peticion.url.queryParameters, {
        'desde': DateTime(2026, 3).toUtc().toIso8601String(),
        'hasta': DateTime(2026, 4).toUtc().toIso8601String(),
        'laboratorio': 'Lab A',
        'equipoId': '7',
        'alumno': 'Núñez',
        'orden': 'duracion',
        'dir': 'asc',
        'pagina': '3',
        'tamano': '20',
      });
    });

    test('lee los registros y el total', () async {
      final pagina = await repo({
        'items': [
          {
            'id': 9,
            'alumnoId': 50,
            'equipoId': 1,
            'inicio': '2026-03-10T15:05:00.000Z',
            'fin': '2026-03-10T16:35:00.000Z',
            'estado': 'FINALIZADO',
            'equipo': {
              'id': 1,
              'codigo': 'PC-A1',
              'nombre': 'PC',
              'ubicacion': 'Fila 1',
              'laboratorio': 'Lab A',
              'activo': true,
            },
            'alumno': {'id': 50, 'username': 'ana', 'fullName': 'Ana'},
          },
        ],
        'total': 41,
        'pagina': 2,
        'tamano': 20,
      }).consultarHistorial(const FiltroHistorialUso().enPagina(2));
      expect(pagina.total, 41);
      expect(pagina.pagina, 2);
      expect(pagina.totalPaginas, 3);
      final uso = pagina.registros.single;
      expect(uso.duracion, const Duration(minutes: 90));
      expect(uso.equipo!.laboratorio, 'Lab A');
      expect(uso.alumno!.nombre, 'Ana');
    });

    test('400 conserva el motivo del servidor', () async {
      await expectLater(
        repo({
          'message': 'Búsqueda inválida',
        }, status: 400).consultarHistorial(const FiltroHistorialUso()),
        throwsA(
          isA<ValidationException>().having(
            (e) => e.message,
            'mensaje',
            'Búsqueda inválida',
          ),
        ),
      );
    });

    test('403 explica que es solo para el administrador', () async {
      await expectLater(
        repo({}, status: 403).consultarHistorial(const FiltroHistorialUso()),
        throwsA(
          isA<ForbiddenException>().having(
            (e) => e.message,
            'mensaje',
            contains('administrador'),
          ),
        ),
      );
    });

    for (final (status, tipo) in [
      (401, isA<AuthException>()),
      (500, isA<ServerException>()),
    ]) {
      test('$status produce su error', () async {
        await expectLater(
          repo(
            {},
            status: status,
          ).consultarHistorial(const FiltroHistorialUso()),
          throwsA(tipo),
        );
      });
    }

    for (final cuerpo in <Object?>[
      [],
      {'items': null, 'total': 0},
      {'items': [], 'total': 'x'},
      {
        'items': [
          {'id': 'x'},
        ],
        'total': 1,
      },
    ]) {
      test('respuesta mal formada $cuerpo es error del servidor', () async {
        await expectLater(
          repo(cuerpo).consultarHistorial(const FiltroHistorialUso()),
          throwsA(isA<ServerException>()),
        );
      });
    }
  });

  group('HistorialUsoProvider', () {
    HistorialUsoProvider provider(_Historial repo, [_Equipos? equipos]) =>
        HistorialUsoProvider(
          consultar: ConsultarHistorialUsoUseCase(repo),
          listarEquipos: ListarEquiposUseCase(equipos ?? _Equipos()),
        );

    test(
      'laboratorios de todos los equipos, ordenados y sin repetir',
      () async {
        final p = provider(_Historial());
        await p.cargar();
        expect(p.laboratorios, ['Lab A', 'Lab B']);
        expect(p.equipos.map((e) => e.identificador), [
          'PC-00',
          'PC-A1',
          'PC-A2',
          'PC-B1',
        ]);
        await p.filtrar(p.filtro.conLaboratorio('Lab A'));
        // Incluye el dado de baja: su historial cuenta.
        expect(p.equipos.map((e) => e.identificador), ['PC-A1', 'PC-A2']);
      },
    );

    test('el laboratorio elegido sigue en la lista aunque no exista', () async {
      final p = provider(_Historial());
      await p.cargar();
      await p.filtrar(p.filtro.conLaboratorio('Lab Z'));
      expect(p.laboratorios, ['Lab A', 'Lab B', 'Lab Z']);
      expect(p.equipos, isEmpty);
    });

    test('los equipos se piden una vez; si fallan, en la siguiente', () async {
      final equipos = _Equipos()..error = const NetworkException();
      final p = provider(_Historial(), equipos);
      await p.cargar();
      expect(p.laboratorios, isEmpty);
      expect(p.status.name, 'listo');
      equipos.error = null;
      await p.irAPagina(1);
      await p.irAPagina(1);
      expect(p.laboratorios, ['Lab A', 'Lab B']);
      expect(equipos.consultas, 2);
    });

    test('si la página ya no existe, muestra la última', () async {
      final repo = _Historial([for (var i = 0; i < 45; i++) _uso(i)]);
      final p = provider(repo);
      await p.cargar();
      await p.irAPagina(3);
      expect(p.datos!.registros, hasLength(5));
      repo.registros = repo.registros.take(25).toList();
      await p.cargar();
      expect(p.filtro.pagina, 2);
      expect(p.datos!.pagina, 2);
      expect(p.datos!.registros, hasLength(5));
    });

    test('sin registros no busca otra página', () async {
      final repo = _Historial();
      final p = provider(repo);
      await p.cargar();
      expect(repo.filtros, hasLength(1));
    });

    test('limpiar quita los filtros y conserva el orden', () async {
      final repo = _Historial();
      final p = provider(repo);
      await p.cargar();
      await p.ordenarPor(ColumnaUso.alumno);
      await p.filtrar(p.filtro.conAlumno('ana'));
      await p.limpiarFiltros();
      expect(repo.filtros.last.vacio, isTrue);
      expect(repo.filtros.last.orden, ColumnaUso.alumno);
    });
  });

  Future<AuthProvider> montar(
    WidgetTester tester,
    _Historial repo,
    Widget home, {
    Rol rol = Rol.administrador,
    FakeExportacion? exportacion,
    FakeCompartir? compartir,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sesiones = FakeAuthRepository(
      alLogin: (usuario, _) async => Sesion(
        token: 'jwt-$usuario',
        rol: rol,
        expiraEn: DateTime.now().add(const Duration(hours: 8)),
        usuarioId: int.parse(usuario),
        username: usuario,
        nombreCompleto: 'Persona $usuario',
      ),
    );
    final auth = AuthProvider(
      loginUseCase: LoginUseCase(sesiones),
      restoreSessionUseCase: RestoreSessionUseCase(sesiones),
      cerrarSesionUseCase: CerrarSesionUseCase(sesiones),
    );
    await auth.login('1', 'Password123!');
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<HistorialUsoRepository>.value(value: repo),
          Provider<EquiposRepository>.value(value: _Equipos()),
          Provider<ExportacionRepository>.value(
            value: exportacion ?? FakeExportacion(),
          ),
          Provider<CompartirArchivo>.value(value: compartir ?? FakeCompartir()),
          ChangeNotifierProvider.value(value: auth),
        ],
        child: MaterialApp(home: home),
      ),
    );
    await tester.pumpAndSettle();
    return auth;
  }

  Future<void> tocar(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder columna(String titulo) =>
      find.byKey(ValueKey('historial_uso_columna_$titulo'));

  group('Pantalla', () {
    testWidgets('el administrador la abre desde su menú', (tester) async {
      final repo = _Historial([_uso(1)]);
      await montar(tester, repo, const HomeScreen());
      await tocar(tester, find.text('Consultar historial de uso'));
      expect(find.text('Historial de uso'), findsOneWidget);
      expect(repo.filtros, hasLength(1));
      expect(
        find.byKey(const ValueKey('historial_uso_fila_1')),
        findsOneWidget,
      );
    });

    testWidgets('soporte no puede entrar', (tester) async {
      final repo = _Historial([_uso(1)]);
      await montar(
        tester,
        repo,
        Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                Navigator.of(context).push(HistorialUsoScreen.ruta()),
            child: const Text('abrir'),
          ),
        ),
        rol: Rol.soporteTecnico,
      );
      await tocar(tester, find.text('abrir'));
      expect(repo.filtros, isEmpty);
      expect(find.byKey(const Key('historial_uso_tabla')), findsNothing);
    });

    testWidgets('la tabla muestra cada columna', (tester) async {
      final repo = _Historial([
        _uso(1),
        _uso(2, equipo: _sinLab, duracion: null, matricula: null),
        _uso(
          3,
          equipo: _a2,
          inicio: DateTime(2026, 3, 10, 23, 30),
          duracion: const Duration(hours: 1),
        ),
      ]);
      await montar(tester, repo, const HistorialUsoScreen());

      for (final titulo in [
        'Equipo',
        'Laboratorio',
        'Alumno',
        'Fecha',
        'Inicio',
        'Fin',
        'Duración',
      ]) {
        expect(columna(titulo), findsOneWidget, reason: titulo);
      }
      expect(find.text('PC-A1'), findsOneWidget);
      expect(find.text('Lab A'), findsWidgets);
      expect(find.text('Ana Núñez'), findsNWidgets(3));
      expect(find.text('A0001'), findsNWidgets(2));
      expect(find.text('10/03/2026'), findsNWidgets(3));
      expect(find.text('09:05'), findsNWidgets(2));
      expect(find.text('10:35'), findsOneWidget);
      expect(find.text('1 h 30 min'), findsOneWidget);
      // En curso: sin fin ni duración; sin matrícula, el usuario.
      expect(
        find.byKey(const ValueKey('historial_uso_en_curso_2')),
        findsOneWidget,
      );
      expect(find.text('—'), findsNWidgets(2));
      expect(find.text('ana'), findsOneWidget);
      // Terminó al día siguiente.
      expect(find.text('00:30 (11/03/2026)'), findsOneWidget);
      expect(find.text('1 h 00 min'), findsOneWidget);
      expect(find.text('Página 1 de 1 · 3 registros'), findsOneWidget);
    });

    testWidgets('tocar un encabezado ordena; otra vez invierte', (
      tester,
    ) async {
      final repo = _Historial([_uso(1)]);
      await montar(tester, repo, const HistorialUsoScreen());
      DataTable tabla() => tester.widget<DataTable>(find.byType(DataTable));
      expect(tabla().sortColumnIndex, 3);
      expect(tabla().sortAscending, isFalse);

      await tocar(tester, columna('Alumno'));
      expect(repo.filtros.last.orden, ColumnaUso.alumno);
      expect(repo.filtros.last.descendente, isFalse);
      expect(tabla().sortColumnIndex, 2);
      expect(tabla().sortAscending, isTrue);

      await tocar(tester, columna('Alumno'));
      expect(repo.filtros.last.descendente, isTrue);
      expect(tabla().sortAscending, isFalse);

      final esperadas = {
        'Equipo': ColumnaUso.equipo,
        'Laboratorio': ColumnaUso.laboratorio,
        'Inicio': ColumnaUso.inicio,
        'Fin': ColumnaUso.fin,
        'Duración': ColumnaUso.duracion,
      };
      for (final MapEntry(key: titulo, value: orden) in esperadas.entries) {
        await tocar(tester, columna(titulo));
        expect(repo.filtros.last.orden, orden, reason: titulo);
      }
      expect(tabla().sortColumnIndex, 6);
    });

    testWidgets('las páginas avanzan y regresan', (tester) async {
      final repo = _Historial([for (var i = 1; i <= 45; i++) _uso(i)]);
      await montar(tester, repo, const HistorialUsoScreen());
      IconButton boton(String key) =>
          tester.widget<IconButton>(find.byKey(Key(key)));

      expect(find.text('Página 1 de 3 · 45 registros'), findsOneWidget);
      expect(boton('historial_uso_anterior').onPressed, isNull);
      expect(
        find.byKey(const ValueKey('historial_uso_fila_20')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('historial_uso_fila_21')), findsNothing);

      await tocar(tester, find.byKey(const Key('historial_uso_siguiente')));
      await tocar(tester, find.byKey(const Key('historial_uso_siguiente')));
      expect(repo.filtros.last.pagina, 3);
      expect(find.text('Página 3 de 3 · 45 registros'), findsOneWidget);
      expect(boton('historial_uso_siguiente').onPressed, isNull);
      expect(
        find.byKey(const ValueKey('historial_uso_fila_41')),
        findsOneWidget,
      );

      await tocar(tester, find.byKey(const Key('historial_uso_anterior')));
      expect(repo.filtros.last.pagina, 2);
      // Ordenar vuelve a la primera.
      await tocar(tester, columna('Equipo'));
      expect(repo.filtros.last.pagina, 1);
    });

    testWidgets('un solo registro en singular', (tester) async {
      await montar(tester, _Historial([_uso(1)]), const HistorialUsoScreen());
      expect(find.text('Página 1 de 1 · 1 registro'), findsOneWidget);
    });

    testWidgets('laboratorio y equipo: el equipo depende del laboratorio', (
      tester,
    ) async {
      final repo = _Historial([_uso(1)]);
      await montar(tester, repo, const HistorialUsoScreen());

      await tocar(
        tester,
        find.byKey(const Key('historial_uso_filtro_laboratorio')),
      );
      await tocar(tester, find.text('Lab A').last);
      expect(repo.filtros.last.laboratorio, 'Lab A');

      await tocar(
        tester,
        find.byKey(const ValueKey('historial_uso_filtro_equipo_Lab A')),
      );
      expect(find.text('PC-B1'), findsNothing);
      expect(find.text('PC-A2 (baja)'), findsOneWidget);
      await tocar(tester, find.text('PC-A2 (baja)').last);
      expect(repo.filtros.last.equipoId, 2);

      await tocar(
        tester,
        find.byKey(const Key('historial_uso_filtro_laboratorio')),
      );
      await tocar(tester, find.text('Lab B').last);
      expect(repo.filtros.last.laboratorio, 'Lab B');
      expect(repo.filtros.last.equipoId, isNull);
    });

    testWidgets('buscar alumno y quitar la búsqueda', (tester) async {
      final repo = _Historial([_uso(1)]);
      await montar(tester, repo, const HistorialUsoScreen());
      await tester.enterText(
        find.byKey(const Key('historial_uso_buscar_alumno')),
        '  A0001 ',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(repo.filtros.last.alumno, 'A0001');

      await tocar(
        tester,
        find.byKey(const Key('historial_uso_buscar_limpiar')),
      );
      expect(repo.filtros.last.alumno, isNull);
    });

    testWidgets('rango de fechas: elegir, cancelar y quitar', (tester) async {
      final repo = _Historial([_uso(1)]);
      DateTimeRange? respuesta = DateTimeRange(
        start: DateTime(2026, 3, 1),
        end: DateTime(2026, 3, 31),
      );
      DateTimeRange? recibido;
      await montar(
        tester,
        repo,
        HistorialUsoScreen(
          selectorRango: (context, actual) async {
            recibido = actual;
            return respuesta;
          },
        ),
      );
      expect(find.text('Todas las fechas'), findsOneWidget);
      await tocar(tester, find.byKey(const Key('historial_uso_filtro_fechas')));
      expect(recibido, isNull);
      expect(repo.filtros.last.desde, DateTime(2026, 3, 1));
      expect(repo.filtros.last.hasta, DateTime(2026, 3, 31));
      expect(find.text('01/03/2026 – 31/03/2026'), findsOneWidget);

      final antes = repo.filtros.length;
      respuesta = null;
      await tocar(tester, find.byKey(const Key('historial_uso_filtro_fechas')));
      expect(recibido!.start, DateTime(2026, 3, 1));
      expect(repo.filtros, hasLength(antes));

      await tocar(tester, find.byKey(const Key('historial_uso_quitar_fechas')));
      expect(repo.filtros.last.desde, isNull);
      expect(find.text('Todas las fechas'), findsOneWidget);
    });

    testWidgets('un solo día se muestra una vez', (tester) async {
      await montar(
        tester,
        _Historial([_uso(1)]),
        HistorialUsoScreen(
          selectorRango: (_, _) async => DateTimeRange(
            start: DateTime(2026, 3, 10),
            end: DateTime(2026, 3, 10),
          ),
        ),
      );
      await tocar(tester, find.byKey(const Key('historial_uso_filtro_fechas')));
      expect(find.text('10/03/2026'), findsWidgets);
      expect(find.textContaining('–'), findsNothing);
    });

    testWidgets('sin registros y sin resultados son avisos distintos', (
      tester,
    ) async {
      final repo = _Historial();
      await montar(tester, repo, const HistorialUsoScreen());
      expect(find.byKey(const Key('historial_uso_vacio')), findsOneWidget);
      expect(find.byKey(const Key('historial_uso_limpiar')), findsNothing);

      await tester.enterText(
        find.byKey(const Key('historial_uso_buscar_alumno')),
        'nadie',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('historial_uso_sin_resultados')),
        findsOneWidget,
      );

      repo.registros = [_uso(1)];
      await tocar(tester, find.text('Limpiar filtros').last);
      expect(repo.filtros.last.vacio, isTrue);
      final campo = tester.widget<TextField>(
        find.byKey(const Key('historial_uso_buscar_alumno')),
      );
      expect(campo.controller!.text, isEmpty);
      expect(
        find.byKey(const ValueKey('historial_uso_fila_1')),
        findsOneWidget,
      );
    });

    testWidgets('error: reintentar; al actualizar conserva la tabla', (
      tester,
    ) async {
      final repo = _Historial([_uso(1)])..error = const NetworkException();
      await montar(tester, repo, const HistorialUsoScreen());
      expect(find.byKey(const Key('historial_uso_error')), findsOneWidget);

      repo.error = null;
      await tocar(tester, find.byKey(const Key('historial_uso_reintentar')));
      expect(
        find.byKey(const ValueKey('historial_uso_fila_1')),
        findsOneWidget,
      );

      repo.error = const NetworkException();
      await tester.fling(find.byType(DataTable), const Offset(0, 800), 1500);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('historial_uso_fila_1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('historial_uso_error_banner')),
        findsOneWidget,
      );
    });
  });

  group('Exportar (HU-AD-11)', () {
    testWidgets('exporta con el filtro y el orden de la tabla', (tester) async {
      final exportacion = FakeExportacion();
      final compartir = FakeCompartir();
      final repo = _Historial([for (var i = 1; i <= 25; i++) _uso(i)]);
      await montar(
        tester,
        repo,
        const HistorialUsoScreen(),
        exportacion: exportacion,
        compartir: compartir,
      );
      await tocar(tester, columna('Alumno'));
      await tocar(tester, find.byKey(const ValueKey('historial_uso_exportar')));
      await tocar(
        tester,
        find.byKey(const ValueKey('historial_uso_exportar_csv')),
      );
      final (filtro, formato, zona) = exportacion.pedidos.single;
      expect(filtro, same(repo.filtros.last));
      expect((filtro as FiltroHistorialUso).orden, ColumnaUso.alumno);
      expect(formato, FormatoExportacion.csv);
      expect(zona, DateTime.now().timeZoneOffset.inMinutes);
      expect(compartir.archivos.single.nombre, 'historial-uso.csv');
    });

    testWidgets('sin registros no se puede exportar', (tester) async {
      await montar(tester, _Historial(), const HistorialUsoScreen());
      final boton = tester.widget<IconButton>(
        find.byKey(const ValueKey('historial_uso_exportar')),
      );
      expect(boton.onPressed, isNull);
    });
  });

  group('HU-AL-04 finalizar desde el historial', () {
    Uso cerrado(int id, CierreUso cierre, {String? por}) {
      final base = _uso(id);
      return Uso(
        id: base.id,
        alumnoId: base.alumnoId,
        equipoId: base.equipoId,
        inicio: base.inicio,
        fin: base.fin,
        estado: base.estado,
        equipo: base.equipo,
        alumno: base.alumno,
        cierre: cierre,
        cerradoPor: por,
      );
    }

    Uso finalizadoDe(Uso uso) => Uso(
      id: uso.id,
      alumnoId: uso.alumnoId,
      equipoId: uso.equipoId,
      inicio: uso.inicio,
      fin: uso.inicio.add(const Duration(minutes: 30)),
      estado: EstadoUso.finalizado,
      equipo: uso.equipo,
      alumno: uso.alumno,
      cierre: CierreUso.admin,
      cerradoPor: 'Persona 1',
    );

    Finder boton(int id) => find.byKey(ValueKey('historial_uso_finalizar_$id'));

    String textoDialogo(WidgetTester tester) =>
        (tester
                    .widget<AlertDialog>(
                      find.byKey(const Key('historial_uso_finalizar_dialogo')),
                    )
                    .content!
                as Text)
            .data!;

    testWidgets('solo los usos en curso tienen "Finalizar"', (tester) async {
      final repo = _Historial([_uso(1), _uso(2, duracion: null)]);
      await montar(tester, repo, const HistorialUsoScreen());

      expect(boton(2), findsOneWidget);
      expect(boton(1), findsNothing);
    });

    testWidgets('cancelar no finaliza', (tester) async {
      final repo = _Historial([_uso(2, duracion: null)]);
      await montar(tester, repo, const HistorialUsoScreen());

      await tocar(tester, boton(2));
      expect(
        textoDialogo(tester),
        'El uso de PC-A1 terminará ahora. Si Ana Núñez sigue en el equipo, '
        'tendrá que escanear su QR de nuevo.',
      );
      await tocar(
        tester,
        find.byKey(const Key('historial_uso_finalizar_cancelar')),
      );

      expect(repo.finalizados, isEmpty);
      expect(boton(2), findsOneWidget);
    });

    testWidgets('al confirmar lo finaliza y vuelve a consultar', (
      tester,
    ) async {
      final activo = _uso(2, duracion: null);
      final repo = _Historial([activo]);
      repo.alFinalizar = (_) async {
        repo.registros = [finalizadoDe(activo)];
        return repo.registros.single;
      };
      await montar(tester, repo, const HistorialUsoScreen());
      final consultas = repo.filtros.length;

      await tocar(tester, boton(2));
      await tocar(
        tester,
        find.byKey(const Key('historial_uso_finalizar_aceptar')),
      );

      expect(repo.finalizados, [2]);
      expect(repo.filtros.length, consultas + 1);
      expect(find.text('Uso de PC-A1 finalizado'), findsOneWidget);
      expect(boton(2), findsNothing);
      expect(
        find.byKey(const ValueKey('historial_uso_en_curso_2')),
        findsNothing,
      );
      expect(find.text('Finalizado por Persona 1'), findsOneWidget);
    });

    testWidgets('si ya estaba cerrado muestra el motivo y actualiza', (
      tester,
    ) async {
      final repo = _Historial([_uso(2, duracion: null)]);
      repo.alFinalizar = (_) async => throw const ConflictException(
        'El uso se cerró automáticamente al cumplir 4 horas.',
      );
      await montar(tester, repo, const HistorialUsoScreen());
      final consultas = repo.filtros.length;

      await tocar(tester, boton(2));
      await tocar(
        tester,
        find.byKey(const Key('historial_uso_finalizar_aceptar')),
      );

      expect(
        find.text('El uso se cerró automáticamente al cumplir 4 horas.'),
        findsOneWidget,
      );
      expect(repo.filtros.length, consultas + 1);
    });

    testWidgets('sin red avisa y no vuelve a consultar', (tester) async {
      final repo = _Historial([_uso(2, duracion: null)]);
      repo.alFinalizar = (_) async => throw const NetworkException();
      await montar(tester, repo, const HistorialUsoScreen());
      final consultas = repo.filtros.length;

      await tocar(tester, boton(2));
      await tocar(
        tester,
        find.byKey(const Key('historial_uso_finalizar_aceptar')),
      );

      expect(find.text(const NetworkException().message), findsOneWidget);
      expect(repo.filtros.length, consultas);
      expect(tester.widget<FilledButton>(boton(2)).onPressed, isNotNull);
    });

    testWidgets('mientras se envía no se puede volver a tocar', (tester) async {
      final repo = _Historial([_uso(2, duracion: null)]);
      final respuesta = Completer<Uso>();
      repo.alFinalizar = (_) => respuesta.future;
      await montar(tester, repo, const HistorialUsoScreen());

      await tocar(tester, boton(2));
      await tester.tap(
        find.byKey(const Key('historial_uso_finalizar_aceptar')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(tester.widget<FilledButton>(boton(2)).onPressed, isNull);
      respuesta.complete(_uso(2));
      await tester.pumpAndSettle();
      expect(repo.finalizados, [2]);
    });

    testWidgets('mientras se envía muestra "Finalizando…" con spinner', (
      tester,
    ) async {
      final repo = _Historial([_uso(2, duracion: null)]);
      final respuesta = Completer<Uso>();
      repo.alFinalizar = (_) => respuesta.future;
      await montar(tester, repo, const HistorialUsoScreen());
      final spinner = find.byKey(const ValueKey('historial_uso_finalizando_2'));

      expect(
        find.descendant(of: boton(2), matching: find.text('Finalizar')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: boton(2),
          matching: find.byIcon(Icons.stop_circle_outlined),
        ),
        findsOneWidget,
      );
      expect(spinner, findsNothing);

      await tocar(tester, boton(2));
      await tester.tap(
        find.byKey(const Key('historial_uso_finalizar_aceptar')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.descendant(of: boton(2), matching: find.text('Finalizando…')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: spinner,
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.stop_circle_outlined), findsNothing);

      // Falla: vuelve a su estado normal.
      respuesta.completeError(const NetworkException());
      await tester.pumpAndSettle();
      expect(spinner, findsNothing);
      expect(
        find.descendant(of: boton(2), matching: find.text('Finalizar')),
        findsOneWidget,
      );
    });

    testWidgets('el botón dice a qué uso afecta (tooltip y lector)', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      final repo = _Historial([_uso(2, duracion: null)]);
      await montar(tester, repo, const HistorialUsoScreen());
      const mensaje = 'Finalizar uso de PC-A1 (Ana Núñez)';

      expect(find.byTooltip(mensaje), findsOneWidget);
      expect(
        tester.getSemantics(boton(2)),
        isSemantics(
          label: 'Finalizar',
          tooltip: mensaje,
          isButton: true,
          isEnabled: true,
        ),
      );
      semantica.dispose();
    });

    testWidgets('es compacto pero con área táctil de 48 dp', (tester) async {
      final repo = _Historial([_uso(2, duracion: null)]);
      await montar(tester, repo, const HistorialUsoScreen());

      final tamano = tester.getSize(boton(2));
      expect(tamano.height, greaterThanOrEqualTo(48));
      expect(tamano.width, greaterThanOrEqualTo(48));
      final estilo = tester.widget<FilledButton>(boton(2)).style!;
      expect(estilo.tapTargetSize, MaterialTapTargetSize.padded);
      expect(
        estilo.visualDensity!.horizontal,
        VisualDensity.compact.horizontal,
      );
    });

    testWidgets('"En curso" es un chip separado del botón', (tester) async {
      final repo = _Historial([_uso(2, duracion: null)]);
      await montar(tester, repo, const HistorialUsoScreen());
      final chip = find.byKey(const ValueKey('historial_uso_en_curso_2'));

      expect(
        find.descendant(of: chip, matching: find.byType(Chip)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: chip, matching: find.text('En curso')),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(boton(2)).dx - tester.getTopRight(chip).dx,
        greaterThanOrEqualTo(12),
      );
    });

    testWidgets('dice cómo terminó si no lo finalizó el alumno', (
      tester,
    ) async {
      final repo = _Historial([
        cerrado(1, CierreUso.alumno, por: 'Ana Núñez'),
        cerrado(2, CierreUso.admin, por: 'Ana Torres'),
        cerrado(3, CierreUso.admin),
        cerrado(4, CierreUso.automatico),
      ]);
      await montar(tester, repo, const HistorialUsoScreen());

      Finder cierre(int id) => find.byKey(ValueKey('historial_uso_cierre_$id'));
      expect(cierre(1), findsNothing);
      expect(tester.widget<Text>(cierre(2)).data, 'Finalizado por Ana Torres');
      expect(
        tester.widget<Text>(cierre(3)).data,
        'Finalizado por administración',
      );
      expect(tester.widget<Text>(cierre(4)).data, 'Cerrado automáticamente');
    });

    test('el proveedor sin caso de uso no finaliza', () async {
      final repo = _Historial([_uso(2, duracion: null)]);
      final p = HistorialUsoProvider(
        consultar: ConsultarHistorialUsoUseCase(repo),
        listarEquipos: ListarEquiposUseCase(_Equipos()),
      );
      addTearDown(p.dispose);
      expect(p.puedeFinalizar, isFalse);
      expect(await p.finalizarUso(_uso(2)), 'No se pudo finalizar el uso.');
      expect(repo.finalizados, isEmpty);
    });

    test('el mensaje de éxito nombra el equipo', () async {
      final repo = _Historial([_uso(2, duracion: null)]);
      final p = HistorialUsoProvider(
        consultar: ConsultarHistorialUsoUseCase(repo),
        listarEquipos: ListarEquiposUseCase(_Equipos()),
        finalizar: FinalizarUsoAdminUseCase(repo),
      );
      addTearDown(p.dispose);
      await p.cargar();

      expect(await p.finalizarUso(_uso(2)), 'Uso de PC-A1 finalizado');
      expect(repo.finalizados, [2]);
      expect(p.estaFinalizando(2), isFalse);

      // Sin el detalle del equipo, se nombra por su id.
      final sinDetalle = Uso(
        id: 3,
        alumnoId: 50,
        equipoId: 7,
        inicio: DateTime.utc(2026, 3, 10, 9),
        estado: EstadoUso.activo,
      );
      repo.alFinalizar = (_) async => sinDetalle;
      expect(await p.finalizarUso(sinDetalle), 'Uso de Equipo 7 finalizado');
    });

    test('un error inesperado no deja el uso bloqueado', () async {
      final repo = _Historial([_uso(2, duracion: null)]);
      repo.alFinalizar = (_) async => throw StateError('x');
      final p = HistorialUsoProvider(
        consultar: ConsultarHistorialUsoUseCase(repo),
        listarEquipos: ListarEquiposUseCase(_Equipos()),
        finalizar: FinalizarUsoAdminUseCase(repo),
      );
      addTearDown(p.dispose);
      await p.cargar();
      final consultas = repo.filtros.length;

      expect(
        await p.finalizarUso(_uso(2)),
        'No se pudo finalizar el uso. Inténtalo de nuevo.',
      );
      expect(p.estaFinalizando(2), isFalse);
      expect(repo.filtros.length, consultas);
    });

    test('el servidor recibe PATCH y su 403 se explica', () async {
      final pedidos = <http.Request>[];
      var codigo = 200;
      final fuente = HttpUsosDataSource(
        baseUrl: 'http://localhost:3000/api/v1',
        tokenProvider: () async => 'jwt',
        client: MockClient((request) async {
          pedidos.add(request);
          if (codigo != 200) {
            return http.Response(jsonEncode({'message': 'x'}), codigo);
          }
          return http.Response(
            jsonEncode({
              'id': 2,
              'alumnoId': 50,
              'equipoId': 1,
              'inicio': '2026-03-10T15:05:00.000Z',
              'fin': '2026-03-10T15:35:00.000Z',
              'estado': 'FINALIZADO',
              'cierre': 'ADMIN',
              'cerradoPor': {'id': 1, 'username': 'admin', 'fullName': 'Ana'},
            }),
            200,
          );
        }),
      );
      final repo = HistorialUsoRepositoryImpl(fuente);

      final uso = await repo.finalizarUso(2);
      expect(pedidos.single.method, 'PATCH');
      expect(pedidos.single.url.path, '/api/v1/usos/2/finalizar');
      expect(uso.cierre, CierreUso.admin);
      expect(uso.cerradoPor, 'Ana');

      codigo = 403;
      await expectLater(
        repo.finalizarUso(2),
        throwsA(
          isA<ForbiddenException>().having(
            (e) => e.message,
            'message',
            'Solo el administrador puede finalizar usos de otros alumnos.',
          ),
        ),
      );
      codigo = 409;
      await expectLater(
        repo.finalizarUso(2),
        throwsA(
          isA<ConflictException>().having((e) => e.message, 'message', 'x'),
        ),
      );
    });
  });
}
