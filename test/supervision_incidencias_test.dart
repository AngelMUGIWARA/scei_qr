// HU-AD-09: supervisión de incidencias del administrador.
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
import 'package:scei_qr/dominio/antiguedad_incidencia.dart';
import 'package:scei_qr/dominio/filtro_supervision.dart';
import 'package:scei_qr/dominio/incidencia.dart';
import 'package:scei_qr/dominio/rol.dart';
import 'package:scei_qr/dominio/sesion.dart';
import 'package:scei_qr/dominio/tecnico.dart';
import 'package:scei_qr/features/auth/domain/usecases/cerrar_sesion_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/login_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/restore_session_usecase.dart';
import 'package:scei_qr/features/auth/presentation/providers/auth_provider.dart';
import 'package:scei_qr/features/auth/presentation/screens/home_screen.dart';
import 'package:scei_qr/features/incidencias/data/datasources/http_incidencias_data_source.dart';
import 'package:scei_qr/features/incidencias/data/models/incidencia_model.dart';
import 'package:scei_qr/features/incidencias/data/repositories/supervision_repository_impl.dart';
import 'package:scei_qr/features/incidencias/domain/pagina_supervision.dart';
import 'package:scei_qr/features/incidencias/domain/repositories/incidencias_repository.dart';
import 'package:scei_qr/features/incidencias/domain/repositories/supervision_repository.dart';
import 'package:scei_qr/features/incidencias/domain/usecases/listar_laboratorios_usecase.dart';
import 'package:scei_qr/features/incidencias/domain/usecases/supervisar_incidencias_usecase.dart';
import 'package:scei_qr/features/incidencias/presentation/providers/supervision_provider.dart';
import 'package:scei_qr/features/incidencias/presentation/screens/supervision_incidencias_screen.dart';
import 'package:scei_qr/features/incidencias/presentation/widgets/filtros_incidencias.dart'
    show SelectorRango;
import 'package:scei_qr/features/usuarios/domain/repositories/usuarios_repository.dart';
import 'package:scei_qr/features/usuarios/domain/usecases/listar_tecnicos_usecase.dart';

import 'fakes_auth.dart';
import 'fakes_exportacion.dart';
import 'fakes_incidencias.dart';

/// Hora fija de las pruebas, en hora local.
final _ahora = DateTime(2026, 3, 10, 12);

Incidencia _incidencia(
  int id, {
  EstadoIncidencia estado = EstadoIncidencia.pendiente,
  Duration hace = const Duration(hours: 2),
  Duration? tardo,
  int? tecnicoId,
  String laboratorio = 'Lab A',
}) {
  final reporte = _ahora.subtract(hace).toUtc();
  return Incidencia(
    id: id,
    folio: 'INC-2026-${id.toString().padLeft(4, '0')}',
    equipoId: 3,
    alumnoId: 9,
    tipo: TipoProblema.red,
    descripcion: 'Sin red $id',
    estado: estado,
    fechaReporte: reporte,
    equipoIdentificador: 'PC-$id',
    laboratorio: laboratorio,
    alumnoNombre: 'Ana Núñez',
    alumnoMatricula: 'A0001',
    tecnicoId: tecnicoId,
    tecnicoNombre: tecnicoId == null ? null : 'Técnico $tecnicoId',
    resueltaEn: tardo == null ? null : reporte.add(tardo),
    solucion: tardo == null ? null : 'Cable cambiado',
  );
}

/// Responde con [incidencias] partidas en páginas; registra cada filtro.
class _Supervision implements SupervisionRepository {
  _Supervision([this.incidencias = const []]);

  List<Incidencia> incidencias;
  Object? error;
  final List<FiltroSupervision> filtros = [];

  @override
  Future<PaginaSupervision> consultar(FiltroSupervision filtro) async {
    filtros.add(filtro);
    final fallo = error;
    if (fallo != null) throw fallo;
    const tamano = FiltroSupervision.tamano;
    return PaginaSupervision(
      incidencias: incidencias
          .skip((filtro.pagina - 1) * tamano)
          .take(tamano)
          .toList(),
      total: incidencias.length,
      pagina: filtro.pagina,
      tamano: tamano,
    );
  }
}

class _Usuarios implements UsuariosRepository {
  Object? error;
  int consultas = 0;
  List<Tecnico> tecnicos = const [
    Tecnico(
      id: 2,
      nombreCompleto: 'Zoe Soporte',
      correo: 'z@x.mx',
      usuario: 'zoe',
      activo: true,
    ),
    Tecnico(
      id: 1,
      nombreCompleto: 'Beto Soporte',
      correo: 'b@x.mx',
      usuario: 'beto',
      activo: false,
    ),
  ];

  @override
  Future<List<Tecnico>> listarTecnicos({String? busqueda, bool? activo}) async {
    consultas++;
    final fallo = error;
    if (fallo != null) throw fallo;
    return tecnicos;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('FiltroSupervision', () {
    const base = FiltroSupervision();

    test('por defecto: sin orden (lo decide el servidor), página 1', () {
      expect(base.orden, isNull);
      expect(base.pagina, 1);
      expect(base.vacio, isTrue);
      expect(FiltroSupervision.tamano, 20);
    });

    test('la misma columna invierte; otra empieza en su sentido', () {
      for (final columna in ColumnaIncidencia.values) {
        final f = base.ordenarPor(columna);
        expect(f.orden, columna);
        expect(
          f.descendente,
          columna.descendentePorDefecto,
          reason: '$columna',
        );
        expect(f.ordenarPor(columna).descendente, !f.descendente);
      }
      expect(ColumnaIncidencia.values.where((c) => c.descendentePorDefecto), [
        ColumnaIncidencia.folio,
        ColumnaIncidencia.reporte,
        ColumnaIncidencia.antiguedad,
      ]);
    });

    test('filtrar u ordenar vuelve a la página 1 y conserva lo demás', () {
      final f = base
          .conEstado(EstadoIncidencia.enAtencion)
          .conLaboratorio('Lab A')
          .conTecnico(4)
          .conAtrasadas(true)
          .conFechas(DateTime(2026, 3), DateTime(2026, 3, 5))
          .ordenarPor(ColumnaIncidencia.alumno)
          .enPagina(3);
      expect(f.pagina, 3);
      for (final otro in [
        f.conEstado(null),
        f.conLaboratorio('Lab B'),
        f.conTecnico(null),
        f.soloSinAsignar(),
        f.conAtrasadas(false),
        f.conFechas(null, null),
        f.ordenarPor(ColumnaIncidencia.folio),
      ]) {
        expect(otro.pagina, 1);
      }
      final otro = f.conLaboratorio('Lab B');
      expect(otro.estado, EstadoIncidencia.enAtencion);
      expect(otro.tecnicoId, 4);
      expect(otro.atrasadas, isTrue);
      expect(otro.desde, DateTime(2026, 3));
      expect((otro.orden, otro.descendente), (ColumnaIncidencia.alumno, false));
      expect(f.enPagina(4).tecnicoId, 4);
      expect(f.enPagina(-2).pagina, 1);
    });

    test('quitar cada filtro deja los demás', () {
      final f = base
          .conEstado(EstadoIncidencia.pendiente)
          .conLaboratorio('L')
          .conFechas(DateTime(2026), DateTime(2026));
      expect(f.conEstado(null).estado, isNull);
      expect(f.conEstado(null).laboratorio, 'L');
      expect(f.conLaboratorio(null).laboratorio, isNull);
      expect(f.conLaboratorio(null).estado, EstadoIncidencia.pendiente);
      expect(f.conFechas(null, null).desde, isNull);
      expect(f.conFechas(null, null).hasta, isNull);
      expect(f.conFechas(DateTime(2026), null).desde, isNull);
    });

    test('técnico y sin asignar se excluyen', () {
      final sin = base.conTecnico(4).soloSinAsignar();
      expect((sin.tecnicoId, sin.sinAsignar), (null, true));
      final con = sin.conTecnico(5);
      expect((con.tecnicoId, con.sinAsignar), (5, false));
      final todos = sin.conTecnico(null);
      expect((todos.tecnicoId, todos.sinAsignar), (null, false));
    });

    test('vacío considera cada filtro; limpiar conserva el orden', () {
      for (final f in [
        base.conEstado(EstadoIncidencia.resuelta),
        base.conLaboratorio('L'),
        base.conTecnico(1),
        base.soloSinAsignar(),
        base.conAtrasadas(true),
        base.conFechas(DateTime(2026), DateTime(2026)),
      ]) {
        expect(f.vacio, isFalse);
        expect(f.sinFiltros().vacio, isTrue);
      }
      final limpio = base
          .ordenarPor(ColumnaIncidencia.tecnico)
          .ordenarPor(ColumnaIncidencia.tecnico)
          .conAtrasadas(true)
          .sinFiltros();
      expect(
        (limpio.orden, limpio.descendente),
        (ColumnaIncidencia.tecnico, true),
      );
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

  group('Antigüedad', () {
    test('abiertas: desde el reporte; resueltas: lo que tardaron', () {
      expect(
        antiguedadDe(_incidencia(1, hace: const Duration(hours: 5)), _ahora),
        const Duration(hours: 5),
      );
      expect(
        antiguedadDe(
          _incidencia(
            1,
            estado: EstadoIncidencia.resuelta,
            hace: const Duration(days: 9),
            tardo: const Duration(hours: 3),
          ),
          _ahora,
        ),
        const Duration(hours: 3),
      );
      // Resuelta sin fecha de resolución conocida.
      final sinFecha = Incidencia(
        id: 1,
        folio: 'F',
        equipoId: 1,
        alumnoId: 1,
        tipo: TipoProblema.red,
        descripcion: 'x',
        estado: EstadoIncidencia.resuelta,
        fechaReporte: _ahora,
      );
      expect(antiguedadDe(sinFecha, _ahora), isNull);
      // Reloj del dispositivo atrasado.
      expect(
        antiguedadDe(_incidencia(1, hace: const Duration(hours: -1)), _ahora),
        Duration.zero,
      );
    });

    test('niveles en sus límites exactos', () {
      NivelAtraso nivel(Duration hace, [EstadoIncidencia? estado]) => nivelDe(
        _incidencia(
          1,
          hace: hace,
          estado: estado ?? EstadoIncidencia.pendiente,
          tardo: estado == EstadoIncidencia.resuelta
              ? const Duration(hours: 1)
              : null,
        ),
        _ahora,
      );
      const minuto = Duration(minutes: 1);
      expect(nivel(const Duration(hours: 24) - minuto), NivelAtraso.aTiempo);
      expect(nivel(const Duration(hours: 24)), NivelAtraso.atrasada);
      expect(nivel(const Duration(hours: 72) - minuto), NivelAtraso.atrasada);
      expect(nivel(const Duration(hours: 72)), NivelAtraso.critica);
      expect(
        nivel(const Duration(hours: 30), EstadoIncidencia.enAtencion),
        NivelAtraso.atrasada,
      );
      // Una resuelta nunca está atrasada.
      expect(
        nivel(const Duration(days: 30), EstadoIncidencia.resuelta),
        NivelAtraso.aTiempo,
      );
      expect(horasAtraso, 24);
      expect(horasCritica, 72);
    });

    test('formato legible', () {
      expect(formatearAntiguedad(Duration.zero), '0 min');
      expect(formatearAntiguedad(const Duration(minutes: 59)), '59 min');
      expect(formatearAntiguedad(const Duration(minutes: 60)), '1 h');
      expect(
        formatearAntiguedad(const Duration(hours: 23, minutes: 59)),
        '23 h',
      );
      expect(formatearAntiguedad(const Duration(hours: 24)), '1 d');
      expect(formatearAntiguedad(const Duration(hours: 52)), '2 d 4 h');
      expect(formatearAntiguedad(const Duration(minutes: -5)), '0 min');
    });
  });

  group('PaginaSupervision', () {
    PaginaSupervision pagina(int total, int numero) => PaginaSupervision(
      incidencias: const [],
      total: total,
      pagina: numero,
      tamano: 20,
    );

    test('cuenta las páginas y sus botones', () {
      expect(pagina(0, 1).totalPaginas, 1);
      expect(pagina(20, 1).totalPaginas, 1);
      expect(pagina(21, 1).totalPaginas, 2);
      expect(pagina(41, 1).hayAnterior, isFalse);
      expect(pagina(41, 1).haySiguiente, isTrue);
      expect(pagina(41, 3).hayAnterior, isTrue);
      expect(pagina(41, 3).haySiguiente, isFalse);
    });
  });

  group('IncidenciaModel — matrícula', () {
    final base = {
      'id': 5,
      'folio': 'INC-2026-0005',
      'tipo': 'RED',
      'equipoId': 12,
      'reportadaPorId': 9,
      'descripcion': 'Sin red',
      'estado': 'PENDIENTE',
      'creadaEn': '2026-12-01T10:30:00.000Z',
    };

    test('la lee del alumno; sin ella queda nula', () {
      expect(
        IncidenciaModel.fromJson({
          ...base,
          'reportadaPor': {'id': 9, 'fullName': 'Ana', 'matricula': 'A0001'},
        }).toEntity().alumnoMatricula,
        'A0001',
      );
      expect(
        IncidenciaModel.fromJson({
          ...base,
          'reportadaPor': {'id': 9, 'fullName': 'Ana'},
        }).toEntity().alumnoMatricula,
        isNull,
      );
      expect(IncidenciaModel.fromJson(base).toEntity().alumnoMatricula, isNull);
    });
  });

  group('HttpIncidenciasDataSource — supervisión', () {
    late http.Request peticion;

    SupervisionRepositoryImpl repo(Object? cuerpo, {int status = 200}) =>
        SupervisionRepositoryImpl(
          HttpIncidenciasDataSource(
            baseUrl: 'http://localhost:3000/api/v1',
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

    test('sin filtros ni orden: solo la página', () async {
      await repo(vacia).consultar(const FiltroSupervision());
      expect(peticion.method, 'GET');
      expect(peticion.url.path, '/api/v1/incidencias/supervision');
      expect(peticion.headers['Authorization'], 'Bearer jwt-admin');
      expect(peticion.url.queryParameters, {'pagina': '1', 'tamano': '20'});
    });

    test('envía cada filtro, el orden y la página', () async {
      final filtro = const FiltroSupervision()
          .conEstado(EstadoIncidencia.enAtencion)
          .conLaboratorio('Lab A')
          .conTecnico(4)
          .conAtrasadas(true)
          .conFechas(DateTime(2026, 3, 1), DateTime(2026, 3, 31))
          .ordenarPor(ColumnaIncidencia.antiguedad)
          .ordenarPor(ColumnaIncidencia.antiguedad)
          .enPagina(2);
      await repo(vacia).consultar(filtro);
      expect(peticion.url.queryParameters, {
        'estado': 'EN_ATENCION',
        'laboratorio': 'Lab A',
        'tecnicoId': '4',
        'atrasadas': 'true',
        'desde': DateTime(2026, 3).toUtc().toIso8601String(),
        'hasta': DateTime(2026, 4).toUtc().toIso8601String(),
        'orden': 'antiguedad',
        'dir': 'asc',
        'pagina': '2',
        'tamano': '20',
      });
    });

    test('sin asignar', () async {
      await repo(vacia).consultar(const FiltroSupervision().soloSinAsignar());
      expect(peticion.url.queryParameters['sinAsignar'], 'true');
      expect(peticion.url.queryParameters.containsKey('tecnicoId'), isFalse);
    });

    test('lee las incidencias y el total', () async {
      final pagina = await repo({
        'items': [
          {
            'id': 5,
            'folio': 'INC-2026-0005',
            'tipo': 'RED',
            'equipoId': 12,
            'reportadaPorId': 9,
            'atendidaPorId': 2,
            'descripcion': 'Sin red',
            'estado': 'RESUELTA',
            'creadaEn': '2026-03-10T15:00:00.000Z',
            'resueltaEn': '2026-03-10T18:00:00.000Z',
            'equipo': {'codigo': 'PC-01', 'laboratorio': 'Lab A'},
            'reportadaPor': {'id': 9, 'fullName': 'Ana', 'matricula': 'A1'},
            'atendidaPor': {'id': 2, 'fullName': 'Zoe'},
          },
        ],
        'total': 41,
        'pagina': 2,
        'tamano': 20,
      }).consultar(const FiltroSupervision().enPagina(2));
      expect((pagina.total, pagina.pagina, pagina.totalPaginas), (41, 2, 3));
      final i = pagina.incidencias.single;
      expect(i.laboratorio, 'Lab A');
      expect(i.alumnoMatricula, 'A1');
      expect(i.tecnicoNombre, 'Zoe');
      expect(antiguedadDe(i, DateTime.now()), const Duration(hours: 3));
    });

    test('400 y 403 conservan el motivo del servidor', () async {
      await expectLater(
        repo({
          'message': 'Elige un técnico o sin asignar, no ambos',
        }, status: 400).consultar(const FiltroSupervision()),
        throwsA(
          isA<ValidationException>().having(
            (e) => e.message,
            'mensaje',
            contains('no ambos'),
          ),
        ),
      );
      await expectLater(
        repo({
          'message': 'Solo administradores',
        }, status: 403).consultar(const FiltroSupervision()),
        throwsA(
          isA<ForbiddenException>().having(
            (e) => e.message,
            'mensaje',
            'Solo administradores',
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
          repo({}, status: status).consultar(const FiltroSupervision()),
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
          repo(cuerpo).consultar(const FiltroSupervision()),
          throwsA(isA<ServerException>()),
        );
      });
    }
  });

  group('SupervisionProvider', () {
    SupervisionProvider provider(
      _Supervision repo, {
      FakeIncidenciasRepository? incidencias,
      _Usuarios? usuarios,
    }) => SupervisionProvider(
      consultar: SupervisarIncidenciasUseCase(repo),
      listarLaboratorios: ListarLaboratoriosUseCase(
        incidencias ??
            (FakeIncidenciasRepository()..laboratorios = ['Lab B', 'Lab A']),
      ),
      listarTecnicos: ListarTecnicosUseCase(usuarios ?? _Usuarios()),
    );

    test('técnicos por nombre, también los dados de baja', () async {
      final p = provider(_Supervision());
      await p.cargar();
      expect(p.tecnicos.map((t) => t.nombreCompleto), [
        'Beto Soporte',
        'Zoe Soporte',
      ]);
      expect(p.laboratorios, ['Lab B', 'Lab A']);
    });

    test('el laboratorio elegido sigue en la lista', () async {
      final p = provider(_Supervision());
      await p.cargar();
      await p.filtrar(p.filtro.conLaboratorio('Lab Z'));
      expect(p.laboratorios, ['Lab B', 'Lab A', 'Lab Z']);
    });

    test('las opciones se piden una vez; si fallan, en la siguiente', () async {
      final usuarios = _Usuarios()..error = const NetworkException();
      final incidencias = FakeIncidenciasRepository()..laboratorios = ['Lab A'];
      final p = provider(
        _Supervision(),
        usuarios: usuarios,
        incidencias: incidencias,
      );
      await p.cargar();
      expect(p.tecnicos, isEmpty);
      expect(p.laboratorios, ['Lab A']);
      expect(p.status.name, 'listo');
      usuarios.error = null;
      await p.irAPagina(1);
      await p.irAPagina(1);
      expect(p.tecnicos, hasLength(2));
      expect(usuarios.consultas, 2);
    });

    test('si la página ya no existe, muestra la última', () async {
      final repo = _Supervision([for (var i = 1; i <= 45; i++) _incidencia(i)]);
      final p = provider(repo);
      await p.cargar();
      await p.irAPagina(3);
      expect(p.datos!.incidencias, hasLength(5));
      repo.incidencias = repo.incidencias.take(25).toList();
      await p.cargar();
      expect(p.filtro.pagina, 2);
      expect(p.datos!.incidencias, hasLength(5));
    });

    test('sin incidencias no busca otra página', () async {
      final repo = _Supervision();
      await provider(repo).cargar();
      expect(repo.filtros, hasLength(1));
    });

    test('limpiar quita los filtros y conserva el orden', () async {
      final repo = _Supervision();
      final p = provider(repo);
      await p.cargar();
      await p.ordenarPor(ColumnaIncidencia.estado);
      await p.filtrar(p.filtro.conAtrasadas(true));
      await p.limpiarFiltros();
      expect(repo.filtros.last.vacio, isTrue);
      expect(repo.filtros.last.orden, ColumnaIncidencia.estado);
    });
  });

  Future<AuthProvider> montar(
    WidgetTester tester,
    _Supervision repo,
    Widget home, {
    Rol rol = Rol.administrador,
    FakeIncidenciasRepository? incidencias,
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
          Provider<SupervisionRepository>.value(value: repo),
          Provider<IncidenciasRepository>.value(
            value:
                incidencias ??
                (FakeIncidenciasRepository()
                  ..laboratorios = ['Lab A', 'Lab B']),
          ),
          Provider<UsuariosRepository>.value(value: _Usuarios()),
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
      find.byKey(ValueKey('supervision_columna_$titulo'));

  Widget pantalla({SelectorRango? selectorRango}) =>
      SupervisionIncidenciasScreen(
        reloj: () => _ahora,
        selectorRango: selectorRango ?? (_, _) async => null,
      );

  group('Pantalla', () {
    testWidgets('el administrador la abre desde su menú', (tester) async {
      final repo = _Supervision([_incidencia(1)]);
      await montar(tester, repo, const HomeScreen());
      await tocar(tester, find.text('Supervisar incidencias'));
      expect(find.text('Supervisar incidencias'), findsWidgets);
      expect(repo.filtros, hasLength(1));
      expect(find.byKey(const ValueKey('supervision_fila_1')), findsOneWidget);
    });

    testWidgets('soporte no puede entrar', (tester) async {
      final repo = _Supervision([_incidencia(1)]);
      await montar(
        tester,
        repo,
        Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                Navigator.of(context).push(SupervisionIncidenciasScreen.ruta()),
            child: const Text('abrir'),
          ),
        ),
        rol: Rol.soporteTecnico,
      );
      await tocar(tester, find.text('abrir'));
      expect(repo.filtros, isEmpty);
      expect(find.byKey(const Key('supervision_tabla')), findsNothing);
    });

    testWidgets('la tabla muestra cada columna y la antigüedad', (
      tester,
    ) async {
      final repo = _Supervision([
        _incidencia(1, hace: const Duration(hours: 80)),
        _incidencia(
          2,
          estado: EstadoIncidencia.enAtencion,
          hace: const Duration(hours: 30),
          tecnicoId: 7,
        ),
        _incidencia(3, hace: const Duration(minutes: 45)),
        _incidencia(
          4,
          estado: EstadoIncidencia.resuelta,
          hace: const Duration(days: 9),
          tardo: const Duration(hours: 52),
          tecnicoId: 7,
        ),
      ]);
      await montar(tester, repo, pantalla());

      for (final titulo in [
        'Folio',
        'Equipo',
        'Laboratorio',
        'Alumno',
        'Técnico',
        'Estado',
        'Reportada',
        'Antigüedad',
      ]) {
        expect(columna(titulo), findsOneWidget, reason: titulo);
      }
      expect(find.text('INC-2026-0001'), findsOneWidget);
      expect(find.text('PC-1'), findsOneWidget);
      expect(find.text('Lab A'), findsNWidgets(4));
      expect(find.text('Ana Núñez'), findsNWidgets(4));
      expect(find.text('A0001'), findsNWidgets(4));
      expect(find.text('Sin asignar'), findsNWidgets(2));
      expect(find.text('Técnico 7'), findsNWidgets(2));
      expect(find.text('Pendiente'), findsNWidgets(2));
      expect(find.text('07/03/2026 04:00'), findsOneWidget);

      Finder antiguedad(int id, String texto) => find.descendant(
        of: find.byKey(ValueKey('supervision_antiguedad_$id')),
        matching: find.text(texto),
      );
      expect(antiguedad(1, '3 d 8 h · Crítica'), findsOneWidget);
      expect(antiguedad(2, '1 d 6 h · Atrasada'), findsOneWidget);
      expect(antiguedad(3, '45 min'), findsOneWidget);
      expect(antiguedad(4, 'Resuelta en 2 d 4 h'), findsOneWidget);
      expect(find.byIcon(Icons.error), findsOneWidget);
      expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
      expect(find.text('Página 1 de 1 · 4 incidencias'), findsOneWidget);

      // Las filas atrasadas se tiñen; las demás no.
      final filas = tester.widget<DataTable>(find.byType(DataTable)).rows;
      Color? fondo(int i) => filas[i].color?.resolve({});
      expect(fondo(0), Colors.red.withValues(alpha: 0.08));
      expect(fondo(1), Colors.deepOrange.withValues(alpha: 0.08));
      expect(fondo(2), isNull);
      expect(fondo(3), isNull);
    });

    testWidgets('tocar un encabezado ordena; otra vez invierte', (
      tester,
    ) async {
      final repo = _Supervision([_incidencia(1)]);
      await montar(tester, repo, pantalla());
      DataTable tabla() => tester.widget<DataTable>(find.byType(DataTable));
      // Sin orden elegido no se marca ninguna columna.
      expect(tabla().sortColumnIndex, isNull);

      await tocar(tester, columna('Antigüedad'));
      expect(repo.filtros.last.orden, ColumnaIncidencia.antiguedad);
      expect(repo.filtros.last.descendente, isTrue);
      expect(tabla().sortColumnIndex, 7);
      expect(tabla().sortAscending, isFalse);

      await tocar(tester, columna('Antigüedad'));
      expect(repo.filtros.last.descendente, isFalse);
      expect(tabla().sortAscending, isTrue);

      final esperadas = {
        'Folio': ColumnaIncidencia.folio,
        'Equipo': ColumnaIncidencia.equipo,
        'Laboratorio': ColumnaIncidencia.laboratorio,
        'Alumno': ColumnaIncidencia.alumno,
        'Técnico': ColumnaIncidencia.tecnico,
        'Estado': ColumnaIncidencia.estado,
        'Reportada': ColumnaIncidencia.reporte,
      };
      for (final MapEntry(key: titulo, value: orden) in esperadas.entries) {
        await tocar(tester, columna(titulo));
        expect(repo.filtros.last.orden, orden, reason: titulo);
      }
      expect(tabla().sortColumnIndex, 6);
    });

    testWidgets('las páginas avanzan y regresan', (tester) async {
      final repo = _Supervision([for (var i = 1; i <= 45; i++) _incidencia(i)]);
      await montar(tester, repo, pantalla());
      IconButton boton(String key) =>
          tester.widget<IconButton>(find.byKey(Key(key)));
      expect(find.text('Página 1 de 3 · 45 incidencias'), findsOneWidget);
      expect(boton('supervision_anterior').onPressed, isNull);

      await tocar(tester, find.byKey(const Key('supervision_siguiente')));
      await tocar(tester, find.byKey(const Key('supervision_siguiente')));
      expect(repo.filtros.last.pagina, 3);
      expect(boton('supervision_siguiente').onPressed, isNull);
      expect(find.byKey(const ValueKey('supervision_fila_41')), findsOneWidget);

      await tocar(tester, find.byKey(const Key('supervision_anterior')));
      expect(repo.filtros.last.pagina, 2);
      await tocar(tester, columna('Folio'));
      expect(repo.filtros.last.pagina, 1);
    });

    testWidgets('una sola incidencia en singular', (tester) async {
      await montar(tester, _Supervision([_incidencia(1)]), pantalla());
      expect(find.text('Página 1 de 1 · 1 incidencia'), findsOneWidget);
    });

    testWidgets('filtros: estado, laboratorio, técnico y sin asignar', (
      tester,
    ) async {
      final repo = _Supervision([_incidencia(1)]);
      await montar(tester, repo, pantalla());
      Future<void> elegir(String filtro, String opcion) async {
        await tocar(tester, find.byKey(Key('supervision_filtro_$filtro')));
        await tocar(tester, find.text(opcion).last);
      }

      await elegir('estado', 'En atención');
      expect(repo.filtros.last.estado, EstadoIncidencia.enAtencion);
      await elegir('laboratorio', 'Lab B');
      expect(repo.filtros.last.laboratorio, 'Lab B');

      await tocar(tester, find.byKey(const Key('supervision_filtro_tecnico')));
      // Por nombre; el dado de baja se indica.
      expect(find.text('Beto Soporte (baja)'), findsOneWidget);
      await tocar(tester, find.text('Zoe Soporte').last);
      expect(repo.filtros.last.tecnicoId, 2);
      expect(repo.filtros.last.sinAsignar, isFalse);

      await elegir('tecnico', 'Sin asignar');
      expect(repo.filtros.last.tecnicoId, isNull);
      expect(repo.filtros.last.sinAsignar, isTrue);

      await elegir('tecnico', 'Todos');
      expect(repo.filtros.last.sinAsignar, isFalse);
      expect(repo.filtros.last.estado, EstadoIncidencia.enAtencion);
      expect(repo.filtros.last.laboratorio, 'Lab B');
    });

    testWidgets('solo atrasadas', (tester) async {
      final repo = _Supervision([_incidencia(1)]);
      await montar(tester, repo, pantalla());
      await tocar(
        tester,
        find.byKey(const Key('supervision_filtro_atrasadas')),
      );
      expect(repo.filtros.last.atrasadas, isTrue);
      await tocar(
        tester,
        find.byKey(const Key('supervision_filtro_atrasadas')),
      );
      expect(repo.filtros.last.atrasadas, isFalse);
    });

    testWidgets('rango de fechas: elegir, cancelar y quitar', (tester) async {
      final repo = _Supervision([_incidencia(1)]);
      DateTimeRange? respuesta = DateTimeRange(
        start: DateTime(2026, 3, 1),
        end: DateTime(2026, 3, 31),
      );
      DateTimeRange? recibido;
      await montar(
        tester,
        repo,
        pantalla(
          selectorRango: (context, actual) async {
            recibido = actual;
            return respuesta;
          },
        ),
      );
      expect(find.text('Reportadas: todas las fechas'), findsOneWidget);
      await tocar(tester, find.byKey(const Key('supervision_filtro_fechas')));
      expect(recibido, isNull);
      expect(repo.filtros.last.desde, DateTime(2026, 3, 1));
      expect(find.text('Reportadas: 01/03/2026 – 31/03/2026'), findsOneWidget);

      final antes = repo.filtros.length;
      respuesta = null;
      await tocar(tester, find.byKey(const Key('supervision_filtro_fechas')));
      expect(recibido!.end, DateTime(2026, 3, 31));
      expect(repo.filtros, hasLength(antes));

      await tocar(tester, find.byKey(const Key('supervision_quitar_fechas')));
      expect(repo.filtros.last.desde, isNull);
      expect(find.text('Reportadas: todas las fechas'), findsOneWidget);
    });

    testWidgets('un solo día se muestra una vez', (tester) async {
      await montar(
        tester,
        _Supervision([_incidencia(1)]),
        pantalla(
          selectorRango: (_, _) async => DateTimeRange(
            start: DateTime(2026, 3, 10),
            end: DateTime(2026, 3, 10),
          ),
        ),
      );
      await tocar(tester, find.byKey(const Key('supervision_filtro_fechas')));
      expect(find.text('Reportadas: 10/03/2026'), findsOneWidget);
    });

    testWidgets('tocar una fila abre su detalle y al volver se actualiza', (
      tester,
    ) async {
      final detalle = _incidencia(
        4,
        estado: EstadoIncidencia.resuelta,
        tardo: const Duration(hours: 1),
        tecnicoId: 7,
      );
      final incidencias = FakeIncidenciasRepository()
        ..laboratorios = ['Lab A']
        ..detalle = detalle;
      final repo = _Supervision([detalle]);
      await montar(tester, repo, pantalla(), incidencias: incidencias);
      await tocar(tester, find.byKey(const ValueKey('supervision_fila_4')));
      expect(incidencias.detallesPedidos, [4]);
      expect(find.byKey(const Key('detalle_reporte_solucion')), findsOneWidget);
      // El administrador solo consulta: sin acciones de soporte.
      expect(find.byKey(const Key('tomar_boton')), findsNothing);
      expect(find.byKey(const Key('resolver_boton')), findsNothing);

      final antes = repo.filtros.length;
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(repo.filtros.length, antes + 1);
      expect(repo.filtros.last.pagina, 1);
    });

    testWidgets('sin incidencias y sin resultados son avisos distintos', (
      tester,
    ) async {
      final repo = _Supervision();
      await montar(tester, repo, pantalla());
      expect(find.byKey(const Key('supervision_vacio')), findsOneWidget);
      expect(find.byKey(const Key('supervision_limpiar')), findsNothing);

      await tocar(
        tester,
        find.byKey(const Key('supervision_filtro_atrasadas')),
      );
      expect(
        find.byKey(const Key('supervision_sin_resultados')),
        findsOneWidget,
      );
      repo.incidencias = [_incidencia(1)];
      await tocar(tester, find.text('Limpiar filtros').last);
      expect(repo.filtros.last.vacio, isTrue);
      expect(find.byKey(const ValueKey('supervision_fila_1')), findsOneWidget);
    });

    testWidgets('error: reintentar; al actualizar conserva la tabla', (
      tester,
    ) async {
      final repo = _Supervision([_incidencia(1)])
        ..error = const NetworkException();
      await montar(tester, repo, pantalla());
      expect(find.byKey(const Key('supervision_error')), findsOneWidget);

      repo.error = null;
      await tocar(tester, find.byKey(const Key('supervision_reintentar')));
      expect(find.byKey(const ValueKey('supervision_fila_1')), findsOneWidget);

      repo.error = const NetworkException();
      await tester.fling(find.byType(DataTable), const Offset(0, 800), 1500);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('supervision_fila_1')), findsOneWidget);
      expect(find.byKey(const Key('supervision_error_banner')), findsOneWidget);
    });
  });

  group('Exportar (HU-AD-11)', () {
    testWidgets('exporta con el filtro y el orden de la tabla', (tester) async {
      final exportacion = FakeExportacion();
      final compartir = FakeCompartir();
      final repo = _Supervision([_incidencia(1), _incidencia(2)]);
      await montar(
        tester,
        repo,
        pantalla(),
        exportacion: exportacion,
        compartir: compartir,
      );
      await tocar(tester, columna('Antigüedad'));
      await tocar(tester, find.byKey(const ValueKey('supervision_exportar')));
      await tocar(
        tester,
        find.byKey(const ValueKey('supervision_exportar_pdf')),
      );
      final (filtro, formato, _) = exportacion.pedidos.single;
      expect(filtro, same(repo.filtros.last));
      expect((filtro as FiltroSupervision).orden, ColumnaIncidencia.antiguedad);
      expect(formato, FormatoExportacion.pdf);
      expect(compartir.archivos.single.nombre, 'incidencias.pdf');
    });

    testWidgets('sin incidencias no se puede exportar', (tester) async {
      await montar(tester, _Supervision(), pantalla());
      final boton = tester.widget<IconButton>(
        find.byKey(const ValueKey('supervision_exportar')),
      );
      expect(boton.onPressed, isNull);
    });
  });
}
